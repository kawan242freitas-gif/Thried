import SwiftUI
import PhotosUI
import Photos
import UniformTypeIdentifiers
import AVFoundation
import UIKit

/// The selected media are owned by the single local album message. No
/// external identifiers, Photos library IDs, or delivery receipts are stored.
struct PixelAlbumMedia:Codable,Equatable,Identifiable {
    var id=UUID()
    var photoJPEG:Data?=nil
    var videoMedia:PixelVideoMedia?=nil
    var highQuality:Bool=false
    var livePhotoMotion:PixelVideoMedia?=nil
    var allVideoMedia:[PixelVideoMedia]{(videoMedia.map{[$0]} ?? [])+(livePhotoMotion.map{[$0]} ?? [])}
    var thumbnail:Data?{videoMedia?.thumbnail ?? photoJPEG}
    var isVideo:Bool{videoMedia != nil}
    var valid:Bool{
        if let videoMedia{
            return photoJPEG==nil && livePhotoMotion==nil && videoMedia.url != nil && videoMedia.bytes>0 && videoMedia.bytes<=100_000_000
        }
        return (photoJPEG.map{!$0.isEmpty && $0.count<=1_500_000} ?? false) && (livePhotoMotion.map{$0.url != nil && $0.bytes>0 && $0.bytes<=100_000_000} ?? true)
    }
    static let limit=20
    static func validBatch(_ items:[Self])->Bool{
        !items.isEmpty && items.count<=limit &&
        Set(items.map(\.id)).count==items.count && items.allSatisfy(\.valid) &&
        items.reduce(0){$0+($1.photoJPEG?.count ?? 0)}<=20_000_000 &&
        items.flatMap(\.allVideoMedia).reduce(0){$0+$1.bytes}<=250_000_000
    }
    static func discard(_ items:[Self]){
        for movie in items.flatMap(\.allVideoMedia){PixelVideoFiles.removeDraft(movie)}
    }
    func message(parent:Message)->Message{
        Message(id:id,text:"",mine:parent.mine,date:parent.date,kind:isVideo ? "video":"photo",
                duration:videoMedia?.duration,photoJPEG:thumbnail,videoMedia:videoMedia,livePhotoMotion:livePhotoMotion)
    }
}

@MainActor enum PixelAlbumImporter{
    static func prepare(_ picks:[PhotosPickerItem],highQuality:Bool,onProgress:(Int)->Void) async throws -> [PixelAlbumMedia]{
        guard !picks.isEmpty,picks.count<=PixelAlbumMedia.limit else{throw PixelVideoFiles.ImportError.tooLarge}
        var result:[PixelAlbumMedia]=[]
        do{
            for pick in picks{
                try Task.checkCancellation()
                if pick.supportedContentTypes.contains(where:{$0.conforms(to:.movie)}){
                    guard let source=try await pick.loadTransferable(type:PixelPickedMovie.self) else{throw PixelVideoFiles.ImportError.unavailable}
                    defer{try? FileManager.default.removeItem(at:source.url)}
                    let movie=try await PixelVideoFiles.importAsset(AVURLAsset(url:source.url),highQuality:highQuality)
                    result.append(.init(videoMedia:movie,highQuality:highQuality))
                }else{
                    guard let raw=try await pick.loadTransferable(type:Data.self),
                          let decoded=PixelPhotoJPEG.decode(raw,maxDimension:highQuality ? 2400:1400),
                          let bounded=PixelPhotoJPEG.fitAttachment(decoded) else{throw PixelVideoFiles.ImportError.unavailable}
                    var motion:PixelVideoMedia?
                    if let asset=PixelLivePhotoImporter.authorizedAsset(pick){
                        motion=try await PixelLivePhotoImporter.motion(for:asset,highQuality:highQuality)
                    }
                    result.append(.init(photoJPEG:bounded,highQuality:highQuality,livePhotoMotion:motion))
                }
                try Task.checkCancellation()
                guard PixelAlbumMedia.validBatch(result) else{throw PixelVideoFiles.ImportError.tooLarge}
                onProgress(result.count)
            }
            return result
        }catch{
            PixelAlbumMedia.discard(result)
            throw error
        }
    }
    // Direct PhotoKit selections from the camera's authorized gallery.
    // Keep selection order; all material remains in the same local draft.
    static func prepareAssets(_ assets:[PHAsset],highQuality:Bool,onProgress:(Int)->Void) async throws -> [PixelAlbumMedia]{
        guard !assets.isEmpty,assets.count<=PixelAlbumMedia.limit,
              Set(assets.map(\.localIdentifier)).count==assets.count else{throw PixelVideoFiles.ImportError.tooLarge}
        var result:[PixelAlbumMedia]=[]
        do{
            for original in assets{
                try Task.checkCancellation()
                let status=PHPhotoLibrary.authorizationStatus(for:.readWrite)
                guard status == .authorized || status == .limited,
                      let asset=PHAsset.fetchAssets(withLocalIdentifiers:[original.localIdentifier],options:nil).firstObject else{throw PixelVideoFiles.ImportError.unavailable}
                if asset.mediaType == .video{
                    let source:AVAsset=try await withCheckedThrowingContinuation{continuation in
                        let options=PHVideoRequestOptions();options.deliveryMode = .highQualityFormat;options.isNetworkAccessAllowed=true
                        PHImageManager.default().requestAVAsset(forVideo:asset,options:options){video,_,_ in
                            if let video{continuation.resume(returning:video)}
                            else{continuation.resume(throwing:PixelVideoFiles.ImportError.unavailable)}
                        }
                    }
                    try Task.checkCancellation()
                    let movie=try await PixelVideoFiles.importAsset(source,highQuality:highQuality)
                    result.append(.init(videoMedia:movie,highQuality:highQuality))
                }else if asset.mediaType == .image{
                    let dimension:CGFloat=highQuality ? 2400:1400
                    let source:UIImage=try await withCheckedThrowingContinuation{continuation in
                        let options=PHImageRequestOptions();options.deliveryMode = .highQualityFormat;options.resizeMode = .exact;options.isNetworkAccessAllowed=true
                        PHImageManager.default().requestImage(for:asset,targetSize:CGSize(width:dimension,height:dimension),contentMode:.aspectFit,options:options){image,info in
                            if info?[PHImageResultIsDegradedKey] as? Bool == true{return}
                            if let image{continuation.resume(returning:image)}
                            else{continuation.resume(throwing:PixelVideoFiles.ImportError.unavailable)}
                        }
                    }
                    try Task.checkCancellation()
                    guard let normalized=PixelPhotoJPEG.normalize(source,maxDimension:dimension),let bounded=PixelPhotoJPEG.fitAttachment(normalized) else{throw PixelVideoFiles.ImportError.unavailable}
                    var motion:PixelVideoMedia?
                    if asset.mediaSubtypes.contains(.photoLive){motion=try await PixelLivePhotoImporter.motion(for:asset,highQuality:highQuality)}
                    result.append(.init(photoJPEG:bounded,highQuality:highQuality,livePhotoMotion:motion))
                }else{throw PixelVideoFiles.ImportError.unavailable}
                try Task.checkCancellation()
                guard PixelAlbumMedia.validBatch(result) else{throw PixelVideoFiles.ImportError.tooLarge}
                onProgress(result.count)
            }
            return result
        }catch{PixelAlbumMedia.discard(result);throw error}
    }

}

/// Uses real thumbnails without inventing an image when a file is missing.
/// All dimensions are tile-relative, including the play glyph and badges.
struct PixelAlbumTile:View{
    let item:PixelAlbumMedia
    var width:CGFloat
    var height:CGFloat
    var overflow:Int=0
    var body:some View{
        ZStack(alignment:.bottomLeading){
            ZStack{
                Color(white:0.16)
                if let data=item.thumbnail,let image=PixelImageCache.image(data){
                    Image(uiImage:image).resizable().scaledToFill().frame(width:width,height:height).clipped()
                }else{
                    Image(systemName:item.isVideo ? "video.slash":"photo").font(.title2).foregroundStyle(.white.opacity(0.7))
                }
            }.frame(width:width,height:height).clipped()
                .blur(radius:overflow>0 ? 5:0)
            if overflow>0{
                Color.black.opacity(0.48)
                Text("+\(overflow)").font(.system(size:max(16,min(38,width*0.24)),weight:.regular))
                    .foregroundStyle(.white).frame(maxWidth:.infinity,maxHeight:.infinity)
            }else if item.isVideo{
                Image(systemName:"play.fill").font(.system(size:max(12,min(26,width*0.16)),weight:.semibold))
                    .foregroundStyle(.black.opacity(0.65))
                    .frame(width:min(52,width*0.36),height:min(52,width*0.36))
                    .background(.white.opacity(0.91),in:Circle())
                    .frame(maxWidth:.infinity,maxHeight:.infinity)
            }
            if item.livePhotoMotion != nil{
                DemoLivePhotoBadge().frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.topLeading).padding(6)
            }
            if item.highQuality || item.isVideo{
                HStack(spacing:5){
                    if item.highQuality{
                        Text("HD").font(.system(size:8,weight:.heavy)).foregroundStyle(.black)
                            .padding(.horizontal,3).padding(.vertical,1).background(.white,in:RoundedRectangle(cornerRadius:3))
                    }
                    if item.isVideo && overflow==0{Text(chatDuration(item.videoMedia?.duration)).font(.system(size:12)).foregroundStyle(.white)}
                }.padding(6)
                    .opacity(overflow>0 ? 0.55:1)
            }
        }.frame(width:width,height:height).clipped().accessibilityHidden(true)
    }
}

/// Two side-by-side squares for two; a tall left cell and two right cells
/// for three; a square 2×2 grid for four and up. The last cell counts every
/// item not fully shown (N−3), including that obscured fourth thumbnail.
struct PixelAlbumGrid:View{
    let items:[PixelAlbumMedia]
    let width:CGFloat
    var onOpen:((Int?)->Void)?=nil
    var transitionNamespace:Namespace.ID?=nil
    private let gap:CGFloat=1
    private var side:CGFloat{max(1,(width-gap)/2)}
    var body:some View{
        Group{
            if items.count==3{
                HStack(spacing:gap){
                    tile(0,height:2*side+gap)
                    VStack(spacing:gap){tile(1,height:side);tile(2,height:side)}
                }
            }else if items.count>=4{
                VStack(spacing:gap){
                    HStack(spacing:gap){tile(0,height:side);tile(1,height:side)}
                    HStack(spacing:gap){tile(2,height:side);tile(3,height:side,overflow:items.count>4 ? items.count-3:0)}
                }
            }else if items.count==2{
                HStack(spacing:gap){tile(0,height:side);tile(1,height:side)}
            }else if let item=items.first{
                PixelAlbumTile(item:item,width:width,height:width)
            }
        }.frame(width:width,alignment:.leading)
    }
    @ViewBuilder private func tile(_ index:Int,height:CGFloat,overflow:Int=0)->some View{
        if let onOpen{
            Button{onOpen(overflow>0 ? nil:index)}label:{
                PixelAlbumTile(item:items[index],width:side,height:height,overflow:overflow)
                    .modifier(PixelPhotoZoomSource(id:items[index].id,namespace:overflow==0 ? transitionNamespace:nil,cornerRadius:0))
            }.buttonStyle(.plain).accessibilityLabel(overflow>0 ? "Ver mais \(overflow) mídias":items[index].isVideo ? "Abrir vídeo \(index+1)":"Abrir foto \(index+1)")
        }else{
            PixelAlbumTile(item:items[index],width:side,height:height,overflow:overflow)
        }
    }
}

struct PixelAlbumViewRequest:Identifiable{
    let id=UUID()
    let message:Message
    var initialIndex:Int?=nil
}

struct PixelAlbumViewer:View{
    @Environment(\.dismiss) private var dismiss
    let message:Message
    var onPick:((Int)->Void)?
    @State private var selected:Int?
    @State private var livePlaying=false
    private var items:[PixelAlbumMedia]{message.albumMedia ?? []}
    init(message:Message,initialIndex:Int?=nil,onPick:((Int)->Void)?=nil){self.message=message;self.onPick=onPick;_selected=State(initialValue:initialIndex)}
    var body:some View{
        VStack(spacing:12){
            AccountHeader(title:selected.map{"\($0+1) de \(items.count)"} ?? "\(items.count) mídias",left:selected==nil ? .close:.back,leftLabel:selected==nil ? "Fechar":"Ver álbum",action:{if selected==nil{dismiss()}else{selected=nil}}){
                if selected != nil{PixelRoundButton(icon:"xmark",label:"Fechar"){dismiss()}}
            }.padding(.top,12)
            if let selected,items.indices.contains(selected){
                let item=items[selected]
                if let motion=item.livePhotoMotion,livePlaying{PixelMoviePlayer(media:motion,autoplay:true).id(item.id)}
                else if let movie=item.videoMedia{PixelMoviePlayer(media:movie,autoplay:true).id(item.id)}
                else if let data=item.photoJPEG,let image=UIImage(data:data){Image(uiImage:image).resizable().scaledToFit().frame(maxWidth:.infinity,maxHeight:.infinity)}
                else{ContentUnavailableView("Mídia indisponível",systemImage:"photo")}
                HStack{
                    Button{self.selected=max(0,selected-1)}label:{Image(systemName:"chevron.left").frame(width:44,height:44)}.disabled(selected==0)
                    Spacer()
                    if item.livePhotoMotion != nil{Button(livePlaying ? "Parar Live":"Live"){livePlaying.toggle()}}
                    Button("Ver álbum"){self.selected=nil}
                    Spacer()
                    Button{self.selected=min(items.count-1,selected+1)}label:{Image(systemName:"chevron.right").frame(width:44,height:44)}.disabled(selected+1>=items.count)
                }.padding(.horizontal,16)
            }else{
                GeometryReader{geo in
                    let side=max(1,(geo.size.width-34)/2)
                    ScrollView{
                        LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:2),count:2),spacing:2){
                            ForEach(Array(items.enumerated()),id:\.element.id){index,item in
                                Button{if let onPick{onPick(index)}else{selected=index}}label:{PixelAlbumTile(item:item,width:side,height:side)}
                                    .buttonStyle(.plain).accessibilityLabel(item.isVideo ? "Vídeo \(index+1)":"Foto \(index+1)")
                            }
                        }.padding(.horizontal,16)
                        if !message.text.isEmpty{Text(message.text).padding(16)}
                    }.scrollIndicators(.hidden)
                }
            }
        }.background(pixelBackground.ignoresSafeArea()).presentationDetents([.large]).presentationDragIndicator(.hidden)
            .onChange(of:selected){_,_ in livePlaying=false}
    }
}

struct PixelAlbumDraftView:View{
    @Environment(\.dismiss) private var dismiss
    @Environment(\.pixelAccent) private var accent
    let items:[PixelAlbumMedia]
    @State private var caption=""
    @State private var failed=false
    let onSend:(String)->Bool
    var body:some View{
        VStack(spacing:12){
            AccountHeader(title:"\(items.count) mídias",left:.close,leftLabel:"Cancelar",action:{dismiss()}){
                AccountPill(text:"Enviar",color:accent){if !onSend(caption){failed=true}}
            }.padding(.top,12)
            GeometryReader{geo in
                let side=max(1,(geo.size.width-34)/2)
                ScrollView{
                    LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:2),count:2),spacing:2){
                        ForEach(items){item in PixelAlbumTile(item:item,width:side,height:side)}
                    }.padding(.horizontal,16)
                }.scrollIndicators(.hidden)
            }
            TextField("Adicionar legenda",text:$caption,axis:.vertical)
                .lineLimit(1...3).padding(12).background(accountSheetCard,in:RoundedRectangle(cornerRadius:20)).padding(.horizontal,16)
            AccountNote(text:"As mídias serão salvas apenas nesta conversa local.",centered:true)
        }.background(accountSheetBackground).presentationDetents([.large]).presentationDragIndicator(.hidden)
            .alert("Não foi possível salvar o álbum",isPresented:$failed){Button("OK",role:.cancel){}}
    }
}
