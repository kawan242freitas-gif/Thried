import SwiftUI
import AVFoundation
import PhotosUI
import AVKit
import UIKit
import CoreTransferable
import UniformTypeIdentifiers
import CoreImage

// A video is a private local file, never raw UserDefaults data or an external URL.
struct PixelVideoMedia:Codable,Hashable,Identifiable {
    let fileName:String
    let duration:Int
    let thumbnail:Data?
    let bytes:Int
    var id:String{fileName}
    var url:URL?{
        guard fileName.hasSuffix(".mp4"),
              UUID(uuidString:String(fileName.dropLast(4))) != nil else{return nil}
        let file=PixelVideoFiles.directory.appendingPathComponent(fileName)
        return FileManager.default.fileExists(atPath:file.path) ? file:nil
    }
}
struct PixelPickedMovie:Transferable {
    let url:URL
    static var transferRepresentation:some TransferRepresentation {
        FileRepresentation(contentType:.movie){movie in
            SentTransferredFile(movie.url)
        }importing:{received in
            let ext=received.file.pathExtension.isEmpty ? "mov":received.file.pathExtension
            let target=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathExtension(ext)
            try FileManager.default.copyItem(at:received.file,to:target)
            return PixelPickedMovie(url:target)
        }
    }
}
enum PixelVideoFiles{
    static var directory:URL{
        FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0]
            .appendingPathComponent("PixelVideos",isDirectory:true)
    }
    enum ImportError:Error{case unavailable,tooLong,exportFailed,tooLarge}
    static func importMovie(_ url:URL) async throws -> PixelVideoMedia{
        try await importAsset(AVURLAsset(url:url))
    }
    static func importAsset(_ asset:AVAsset,highQuality:Bool=false,trim:CMTimeRange?=nil,muted:Bool=false,filter:PixelLocalMediaFilter = .none) async throws -> PixelVideoMedia{
        let duration=try await asset.load(.duration)
        let seconds=trim?.duration.seconds ?? duration.seconds
        guard seconds.isFinite,seconds>0,duration.seconds.isFinite else{throw ImportError.unavailable}
        if let trim{guard trim.start.seconds>=0,trim.end.seconds<=duration.seconds+0.02 else{throw ImportError.unavailable}}
        guard seconds<=120 else{throw ImportError.tooLong}
        let manager=FileManager.default
        try manager.createDirectory(at:directory,withIntermediateDirectories:true)
        let name=UUID().uuidString+".mp4",target=directory.appendingPathComponent(name)
        guard let export=AVAssetExportSession(asset:asset,presetName:highQuality ? AVAssetExportPresetHighestQuality:AVAssetExportPresetMediumQuality),
              export.supportedFileTypes.contains(.mp4) else{throw ImportError.unavailable}
        export.outputURL=target;export.outputFileType = .mp4
        export.shouldOptimizeForNetworkUse=false
        // Do not carry photo library metadata such as GPS into the local copy.
        export.metadata=[]
        if let trim{export.timeRange=trim}
        if muted{
            let tracks=try await asset.loadTracks(withMediaType:.audio)
            let mix=AVMutableAudioMix()
            mix.inputParameters=tracks.map{track in
                let input=AVMutableAudioMixInputParameters(track:track);input.setVolume(0,at:.zero);return input
            }
            export.audioMix=mix
        }
        if filter != .none{
            export.videoComposition=AVVideoComposition(asset:asset,applyingCIFiltersWithHandler:{request in
                request.finish(with:filter.apply(request.sourceImage),context:nil)
            })
        }
        do{
            try await withTaskCancellationHandler(operation:{
                try await withCheckedThrowingContinuation{(cont:CheckedContinuation<Void,Error>) in
                    export.exportAsynchronously{
                        if export.status == .completed{cont.resume()}
                        else{cont.resume(throwing:export.error ?? ImportError.exportFailed)}
                    }
                }
            },onCancel:{export.cancelExport()})
            try Task.checkCancellation()
            let bytes=(try manager.attributesOfItem(atPath:target.path)[.size] as? NSNumber)?.intValue ?? 0
            guard bytes>0,bytes<=100_000_000 else{throw ImportError.tooLarge}
            try? manager.setAttributes([.protectionKey:FileProtectionType.completeUntilFirstUserAuthentication],ofItemAtPath:target.path)
            let generator=AVAssetImageGenerator(asset:AVURLAsset(url:target))
            generator.appliesPreferredTrackTransform=true
            generator.maximumSize=CGSize(width:480,height:480)
            let cg=try? generator.copyCGImage(at:.zero,actualTime:nil)
            let preview=cg.flatMap{UIImage(cgImage:$0).jpegData(compressionQuality:0.72)}
            return PixelVideoMedia(fileName:name,duration:max(1,Int(seconds.rounded(.up))),thumbnail:preview,bytes:bytes)
        }catch{try? manager.removeItem(at:target);throw error}
    }
    static func duplicateLocal(_ media:PixelVideoMedia)throws->PixelVideoMedia{
        guard let source=media.url,media.bytes>0,media.bytes<=100_000_000 else{throw ImportError.unavailable}
        let manager=FileManager.default
        try manager.createDirectory(at:directory,withIntermediateDirectories:true)
        let name=UUID().uuidString+".mp4",target=directory.appendingPathComponent(name)
        do{
            try manager.copyItem(at:source,to:target)
            let bytes=(try manager.attributesOfItem(atPath:target.path)[.size] as? NSNumber)?.intValue ?? 0
            guard bytes>0,bytes<=100_000_000 else{throw ImportError.tooLarge}
            try? manager.setAttributes([.protectionKey:FileProtectionType.completeUntilFirstUserAuthentication],ofItemAtPath:target.path)
            return PixelVideoMedia(fileName:name,duration:media.duration,thumbnail:media.thumbnail,bytes:bytes)
        }catch{try? manager.removeItem(at:target);throw error}
    }
    static func removeDraft(_ media:PixelVideoMedia){if let url=media.url{try? FileManager.default.removeItem(at:url)}}
}

struct PixelMoviePlayer:View{
    let media:PixelVideoMedia
    var autoplay=false
    @State private var player:AVPlayer?
    @Environment(\.scenePhase) private var scenePhase
    var body:some View{
        Group{
            if let player{VideoPlayer(player:player)}
            else{ContentUnavailableView("Vídeo indisponível",systemImage:"video.slash",description:Text("O arquivo local não está disponível."))}
        }.frame(maxWidth:.infinity,maxHeight:.infinity)
        .task(id:media.id){if let url=media.url{player=AVPlayer(url:url);if autoplay{player?.play()}}}
        .onDisappear{player?.pause();player=nil}
        .onChange(of:scenePhase){_,p in if p != .active{player?.pause()}}
    }
}

enum PixelCapturedMedia:Identifiable {
    case photo(Data),video(PixelVideoMedia)
    var id:String{
        switch self{case .photo:return "photo";case .video(let media):return media.id}
    }
    var title:String{if case .video=self{return "Vídeo"};return "Foto"}
    var movie:PixelVideoMedia?{if case .video(let m)=self{return m};return nil}
}

struct PixelMovieViewer:View{
    let media:PixelVideoMedia
    var canShare=true
    @Environment(\.dismiss) private var dismiss
    var body:some View{
        VStack(spacing:8){
            AccountHeader(title:"Vídeo",left:.close,action:{dismiss()}){
                if canShare,let url=media.url{ShareLink(item:url){Image(systemName:"square.and.arrow.up").frame(width:44,height:44).pixelGlass(Circle())}}
            }.padding(.top,10)
            PixelMoviePlayer(media:media,autoplay:true)
            Text("Vídeo armazenado localmente").font(.caption).foregroundStyle(pixelMuted).padding(.bottom,12)
        }.background(Color.black.ignoresSafeArea())
    }
}

// Playback without system transport chrome, for the timed status viewer.
struct PixelStatusMovieSurface:UIViewRepresentable{
    let media:PixelVideoMedia
    let paused:Bool
    final class PlayerView:UIView{
        override class var layerClass:AnyClass{AVPlayerLayer.self}
        var videoLayer:AVPlayerLayer{layer as! AVPlayerLayer}
    }
    func makeUIView(context:Context)->PlayerView{
        let view=PlayerView();view.backgroundColor = .black
        view.videoLayer.videoGravity = .resizeAspectFill
        view.clipsToBounds=true
        if let url=media.url{view.videoLayer.player=AVPlayer(url:url)}
        return view
    }
    func updateUIView(_ view:PlayerView,context:Context){
        if paused{view.videoLayer.player?.pause()}else{view.videoLayer.player?.play()}
    }
    static func dismantleUIView(_ view:PlayerView,coordinator:()){
        view.videoLayer.player?.pause();view.videoLayer.player=nil
    }
}

struct PixelPhotoViewer:View{
    let data:Data
    @Environment(\.dismiss) private var dismiss
    var body:some View{
        VStack{
            AccountHeader(title:"Foto",left:.close,action:{dismiss()}){EmptyView()}.padding(.top,10)
            if let image=UIImage(data:data){Image(uiImage:image).resizable().scaledToFit().frame(maxWidth:.infinity,maxHeight:.infinity)}
            Text("Foto armazenada localmente").font(.caption).foregroundStyle(pixelMuted)
        }.background(Color.black.ignoresSafeArea()).toolbar(.hidden,for:.navigationBar)
    }
}

struct PixelPhotoSourceMenu:View{
    let title:String
    let onPhoto:(Data)->Void
    var onSymbol:((String)->Void)?=nil
    @Environment(\.dismiss) private var dismiss
    @State private var camera=false
    @State private var pending:Data?
    @State private var picker:PhotosPickerItem?
    @State private var symbols=false
    @State private var loading=false
    @State private var failed=false
    var body:some View{
        VStack(spacing:12){
            AccountHeader(title:title,left:nil,action:{}){AccountCircleButton(icon:.close,label:"Fechar"){dismiss()}}
            AccountCard(sheet:true){
                Button{camera=true}label:{row("Tirar foto","camera")}.buttonStyle(.plain)
                AccountDivider()
                PhotosPicker(selection:$picker,matching:.images){row("Escolher foto","photo")}
                    .buttonStyle(.plain)
                if onSymbol != nil{
                    AccountDivider()
                    Button{symbols.toggle()}label:{row("Emoji e figurinha","face.smiling")}.buttonStyle(.plain)
                }
            }
            if symbols,let onSymbol{
                LazyVGrid(columns:Array(repeating:GridItem(.flexible()),count:4),spacing:12){
                    ForEach(["heart.fill","star.fill","sparkles","leaf.fill","sun.max.fill","face.smiling.fill","paintpalette.fill","bubble.left.and.bubble.right.fill"],id:\.self){symbol in
                        Button{onSymbol(symbol);dismiss()}label:{Image(systemName:symbol).font(.title2).frame(width:52,height:52).background(pixelCard,in:Circle())}.buttonStyle(.plain)
                    }
                }
            }
            if loading{ProgressView("Carregando foto…")}
            Spacer()
        }.padding(16).background(accountSheetBackground).presentationDetents([.height(335),.large]).pixelBottomSheetLayout([.height(335),.large]).presentationCornerRadius(38)
        .fullScreenCover(isPresented:$camera,onDismiss:{if let data=pending{pending=nil;onPhoto(data);dismiss()}}){PixelCameraCapture(onPhoto:{pending=$0})}
        .onChange(of:picker){_,item in
            guard let item else{return}
            loading=true
            Task{@MainActor in
                defer{loading=false;picker=nil}
                guard let raw=try? await item.loadTransferable(type:Data.self),let data=PixelPhotoJPEG.decode(raw,maxDimension:1000) else{failed=true;return}
                onPhoto(data);dismiss()
            }
        }.alert("Não foi possível carregar a foto",isPresented:$failed){Button("OK",role:.cancel){}}
    }
    private func row(_ title:String,_ icon:String)->some View{
        HStack(spacing:12){Text(title);Spacer();Image(systemName:icon).font(.system(size:22))}
            .foregroundStyle(.white).padding(.horizontal,20).frame(minHeight:51).contentShape(Rectangle())
    }
}
