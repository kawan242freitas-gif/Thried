import SwiftUI
import Photos
import UIKit

// The Photos permission is requested only when the person opens this picker.
// Thumbnails stay transient; only the selected, resized avatar is persisted.
struct GroupPhotoLibrary:View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    let title:String
    var stickerMode=false
    var onText:(()->Void)?=nil
    var preserveAspect=false
    let onPick:(Data)->Void
    @State private var status=PHPhotoLibrary.authorizationStatus(for:.readWrite)
    @State private var showAlbums=false
    @State private var album:PHAssetCollection?
    @State private var manager=PHCachingImageManager()
    @State private var assets:PHFetchResult<PHAsset>?
    @State private var albums:[PhotoAlbum]=[]
    @State private var selectionRequest:PHImageRequestID?
    @State private var selectionToken:UUID?
    @State private var loading=false
    @State private var error=false
    @State private var camera=false
    @State private var pendingCameraPhoto:Data?

    private struct PhotoAlbum:Identifiable {
        let collection:PHAssetCollection
        let count:Int
        let cover:PHAsset
        var id:String{collection.localIdentifier}
    }
    private var allowed:Bool{status == .authorized || status == .limited}
    private var options:PHFetchOptions{
        let options=PHFetchOptions()
        options.sortDescriptors=[NSSortDescriptor(key:"creationDate",ascending:false)]
        options.predicate=NSPredicate(format:"mediaType == %d",PHAssetMediaType.image.rawValue)
        return options
    }
    var body:some View{
        VStack(spacing:0){
            if stickerMode{
                ZStack{
                    if let album{Text(album.localizedTitle ?? "Álbum").font(.headline)}
                    else{Picker("Galeria",selection:$showAlbums){Text("Fotos").tag(false);Text("Álbuns").tag(true)}.pickerStyle(.segmented).frame(width:152)}
                    HStack{PixelRoundButton(icon:album==nil ? "xmark":"chevron.left",glyph:22,label:album==nil ? "Fechar":"Voltar"){if album != nil{album=nil;showAlbums=true;reload()}else{dismiss()}};Spacer()}
                }.padding(.horizontal,16).padding(.top,12).padding(.bottom,10)
                HStack(spacing:32){
                    Button{camera=true}label:{VStack(spacing:3){Image(systemName:"camera.fill").font(.system(size:22)).frame(width:48,height:48).background(.white.opacity(0.10),in:Circle());Text("Câmera").font(.footnote)}}.buttonStyle(.plain)
                    Button{onText?();dismiss()}label:{VStack(spacing:3){Text("Aa").font(.system(size:21,weight:.medium)).frame(width:48,height:48).background(.white.opacity(0.10),in:Circle());Text("Texto").font(.footnote)}}.buttonStyle(.plain)
                }.padding(.bottom,10)
            }else{
                AccountHeader(title:album?.localizedTitle ?? title,left:album == nil ? .close:.back,leftLabel:album == nil ? "Fechar":"Voltar",action:{
                    if album != nil{album=nil;showAlbums=true;reload()}else{dismiss()}
                }){PixelRoundButton(icon:"camera",glyph:21,label:"Tirar foto"){camera=true}}.padding(.top,15).padding(.bottom,16)
            }
            if allowed{
                if album == nil && !stickerMode{
                    Picker("Galeria",selection:$showAlbums){
                        Text("Fotos").tag(false);Text("Álbuns").tag(true)
                    }.pickerStyle(.segmented).frame(width:160).padding(.bottom,9)
                }
                if status == .limited{
                    Button{openSettings()}label:{
                        HStack(spacing:8){Text("Acesso limitado às fotos").font(.footnote);Spacer();Text("Gerenciar").font(.footnote.weight(.semibold))}
                            .foregroundStyle(pixelInk).padding(.horizontal,16).padding(.vertical,10)
                    }.buttonStyle(.plain).background(accountSheetCard)
                }
                if showAlbums && album == nil{albumGrid}
                else if let assets,assets.count>0{photoGrid(assets)}
                else{empty("Nenhuma foto disponível",subtitle:"As fotos autorizadas aparecerão aqui.")}
            }else if status == .notDetermined{
                Spacer();ProgressView();Spacer()
            }else{
                empty("Permita o acesso às fotos",subtitle:status == .restricted ? "O acesso às fotos está restrito neste dispositivo.":"Abra os Ajustes do iPhone para escolher quais fotos o Pixel pode acessar.")
                if status != .restricted{
                    AccountPrimaryButton(title:"Abrir Ajustes",action:openSettings).padding(16)
                }
            }
            // No artificial gallery or footer covering the actual grid.
        }.frame(maxWidth:.infinity,maxHeight:.infinity).background(accountSheetBackground)
        .presentationDetents([.large]).presentationCornerRadius(38).presentationDragIndicator(.hidden)
        .overlay{
            if loading {
                ZStack{Color.black.opacity(0.4).ignoresSafeArea();VStack(spacing:12){ProgressView().tint(.white);Text("Carregando foto…").font(.subheadline);Button("Cancelar"){cancelSelection()}}.padding(24).background(.regularMaterial,in:RoundedRectangle(cornerRadius:22))}
            }
        }
        .fullScreenCover(isPresented:$camera,onDismiss:{
            if let data=pendingCameraPhoto{pendingCameraPhoto=nil;onPick(data);dismiss()}
        }){PixelCameraCapture(onPhoto:{pendingCameraPhoto=$0})}
        .task{requestAccess()}
        .onChange(of:scenePhase){_,phase in if phase == .active{refreshAccess()}}
        .onDisappear{cancelSelection();manager.stopCachingImagesForAllAssets()}
        .alert("Não foi possível carregar a foto",isPresented:$error){Button("OK",role:.cancel){}}message:{Text("Tente outra foto ou verifique a conexão se a imagem estiver no iCloud.")}
    }
    private func empty(_ title:String,subtitle:String)->some View{
        VStack(spacing:10){
            Image(systemName:"photo.on.rectangle").font(.system(size:36)).foregroundStyle(pixelMuted)
            Text(title).font(.headline)
            Text(subtitle).font(.subheadline).foregroundStyle(pixelMuted).multilineTextAlignment(.center)
        }.padding(28).frame(maxWidth:.infinity,maxHeight:.infinity)
    }
    private func photoGrid(_ result:PHFetchResult<PHAsset>)->some View{
        GeometryReader{geo in
            let side=max(1,(geo.size.width-4)/3)
            ScrollView{
                LazyVGrid(columns:Array(repeating:GridItem(.fixed(side),spacing:2),count:3),spacing:2){
                    ForEach(PixelPhotoAssets(result),id:\.localIdentifier){asset in
                        Button{pick(asset)}label:{
                            PixelPhotoGridCell(side:side){
                                GroupPhotoThumbnail(asset:asset,manager:manager,side:side)
                            }
                        }.buttonStyle(.plain)
                            .frame(width:side,height:side)
                            .contentShape(.interaction,Rectangle())
                            .accessibilityLabel(pixelPhotoAccessibilityLabel(asset))
                    }
                }
            }.scrollIndicators(.hidden).id(album?.localIdentifier ?? "all-photos")
        }
    }
    private var albumGrid:some View{
        GeometryReader{geo in
            let side=max(1,(geo.size.width-48)/2)
            if albums.isEmpty{empty("Nenhum álbum disponível",subtitle:"Os álbuns com fotos autorizadas aparecerão aqui.")}
            else{
                ScrollView{
                    LazyVGrid(columns:Array(repeating:GridItem(.fixed(side),spacing:16),count:2),alignment:.leading,spacing:20){
                        ForEach(albums){item in
                            Button{
                                album=item.collection;reload()
                            }label:{
                                VStack(alignment:.leading,spacing:4){
                                    GroupPhotoThumbnail(asset:item.cover,manager:manager,side:side).frame(width:side,height:side).clipShape(RoundedRectangle(cornerRadius:10)).allowsHitTesting(false)
                                    Text(item.collection.localizedTitle ?? "Álbum").font(.body.weight(.semibold)).lineLimit(1)
                                    Text("\(item.count)").font(.caption).foregroundStyle(pixelMuted)
                                }.frame(width:side,alignment:.leading).contentShape(.interaction,Rectangle())
                            }.buttonStyle(.plain)
                        }
                    }.padding(16)
                }.scrollIndicators(.hidden)
            }
        }
    }
    private func openSettings(){
        if let url=URL(string:UIApplication.openSettingsURLString){UIApplication.shared.open(url)}
    }
    private func requestAccess(){
        if status == .notDetermined{
            PHPhotoLibrary.requestAuthorization(for:.readWrite){_ in DispatchQueue.main.async{refreshAccess()}}
        }else{refreshAccess()}
    }
    private func refreshAccess(){
        status=PHPhotoLibrary.authorizationStatus(for:.readWrite)
        if allowed{reload()}else{assets=nil;albums=[];album=nil;cancelSelection()}
    }
    private func reload(){
        guard allowed else{return}
        manager.stopCachingImagesForAllAssets()
        if let album{assets=PHAsset.fetchAssets(in:album,options:options)}
        else{assets=PHAsset.fetchAssets(with:.image,options:options)}
        var list:[PhotoAlbum]=[]
        for type in [PHAssetCollectionType.smartAlbum,.album]{
            let collections=PHAssetCollection.fetchAssetCollections(with:type,subtype:.any,options:nil)
            collections.enumerateObjects{collection,_,_ in
                // Do not surface hidden albums in the group photo picker.
                guard collection.assetCollectionSubtype != .smartAlbumAllHidden else{return}
                let images=PHAsset.fetchAssets(in:collection,options:options)
                if let first=images.firstObject{list.append(PhotoAlbum(collection:collection,count:images.count,cover:first))}
            }
        }
        albums=list
    }
    private func cancelSelection(){
        if let selectionRequest{manager.cancelImageRequest(selectionRequest)}
        selectionRequest=nil;selectionToken=nil;loading=false
    }
    private func pick(_ asset:PHAsset){
        guard !loading,allowed else{return}
        loading=true
        let token=UUID();selectionToken=token
        let options=PHImageRequestOptions()
        options.deliveryMode = .highQualityFormat
        options.resizeMode = .exact
        // The chosen image may be in iCloud. Only this explicit selection may
        // request a download; browsing never retrieves original cloud files.
        options.isNetworkAccessAllowed=true
        let dimension:CGFloat=preserveAspect ? 2000:512
        let mode:PHImageContentMode=preserveAspect ? .aspectFit:.aspectFill
        selectionRequest=manager.requestImage(for:asset,targetSize:CGSize(width:dimension,height:dimension),contentMode:mode,options:options){image,info in
            if (info?[PHImageResultIsDegradedKey] as? Bool)==true{return}
            DispatchQueue.main.async{
                guard loading,selectionToken==token else{return}
                selectionRequest=nil;selectionToken=nil;loading=false
                guard (info?[PHImageCancelledKey] as? Bool) != true,allowed else{return}
                guard let image,let data=(preserveAspect ? PixelPhotoJPEG.normalize(image,maxDimension:2000):Self.avatarJPEG(image)) else{error=true;return}
                onPick(data);dismiss()
            }
        }
    }
    private static func avatarJPEG(_ image:UIImage)->Data?{
        let size=CGSize(width:512,height:512)
        let format=UIGraphicsImageRendererFormat();format.scale=1;format.opaque=true
        let rendered=UIGraphicsImageRenderer(size:size,format:format).image{ctx in
            ctx.cgContext.setFillColor(UIColor.black.cgColor);ctx.cgContext.fill(CGRect(origin:.zero,size:size))
            let scale=max(size.width/max(1,image.size.width),size.height/max(1,image.size.height))
            let w=image.size.width*scale,h=image.size.height*scale
            image.draw(in:CGRect(x:(size.width-w)/2,y:(size.height-h)/2,width:w,height:h))
        }
        return rendered.jpegData(compressionQuality:0.75)
    }
}

private struct GroupPhotoThumbnail:View {
    let asset:PHAsset
    let manager:PHCachingImageManager
    let side:CGFloat
    @State private var thumbnail:UIImage?
    @State private var request:PHImageRequestID?
    @State private var requestedID:String?
    @State private var displayedID:String?
    var body:some View{
        ZStack{
            Rectangle().fill(accountSheetCard)
            if displayedID==asset.localIdentifier,let thumbnail{Image(uiImage:thumbnail).resizable().scaledToFill().frame(width:side,height:side).clipped().allowsHitTesting(false)}
            else{Image(systemName:"photo").font(.system(size:24)).foregroundStyle(pixelMuted)}
        }.frame(width:side,height:side).clipped().accessibilityHidden(true)
            .onAppear{load()}
            .onChange(of:asset.localIdentifier){_,_ in stop();thumbnail=nil;displayedID=nil;load()}
            .onDisappear{stop()}
    }
    private func load(){
        let id=asset.localIdentifier
        requestedID=id
        let size=min(512,ceil(side*UIScreen.main.scale))
        let options=PHImageRequestOptions();options.deliveryMode = .opportunistic;options.resizeMode = .fast;options.isNetworkAccessAllowed=false
        request=manager.requestImage(for:asset,targetSize:CGSize(width:size,height:size),contentMode:.aspectFill,options:options){image,_ in
            DispatchQueue.main.async{if requestedID == id,let image{thumbnail=image;displayedID=id}}
        }
    }
    private func stop(){if let request{manager.cancelImageRequest(request)};request=nil;requestedID=nil}
}

// Selected profile photo is already a small, orientation-normalized JPEG;
// the full source image and the other gallery images are never saved by Pixel.
struct GroupChosenPhoto:View{
    let data:Data
    let size:CGFloat
    var body:some View{
        Group{
            if let image=PixelImageCache.image(data,maxPixels:size>100 ? 768:256){Image(uiImage:image).resizable().scaledToFill()}
            else{Image(systemName:"person.2.fill").resizable().scaledToFit().padding(size*0.24).background(accountSheetCard)}
        }.frame(width:size,height:size).clipShape(Circle()).accessibilityHidden(true)
    }
}
