import SwiftUI
import UIKit
import AVFoundation
import UniformTypeIdentifiers
import ImageIO
import Photos

// Presented only through an explicit camera action. AVFoundation delivers
// the capture directly to Pixel's existing final share/composer screen.
struct PixelCameraCapture: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    var dismissOnCapture = true
    let onPhoto: (Data)->Void
    var onVideo:((PixelVideoMedia)->Void)?=nil
    var startVideo=false
    var onGalleryAsset:((PHAsset)->Void)?
    var onGalleryBatch:(([PHAsset])->Void)?
    var galleryHighQuality=false
    var onGalleryQuality:((Bool)->Void)?
    var onOpenGallery:(()->Void)?
    var onVideoNote:((PixelVideoMedia)->Void)?

    @State private var phase: Phase = .loading
    @State private var requesting = false
    private enum Phase: Equatable { case loading, ready, denied, micDenied, restricted, unavailable, failed }

    init(dismissOnCapture:Bool=true,startVideo:Bool=false,onVideo:((PixelVideoMedia)->Void)?=nil,onGalleryAsset:((PHAsset)->Void)?=nil,onGalleryBatch:(([PHAsset])->Void)?=nil,galleryHighQuality:Bool=false,onGalleryQuality:((Bool)->Void)?=nil,onOpenGallery:(()->Void)?=nil,onVideoNote:((PixelVideoMedia)->Void)?=nil,onPhoto:@escaping(Data)->Void) {
        self.dismissOnCapture=dismissOnCapture;self.onPhoto=onPhoto;self.onVideo=onVideo;self.startVideo=startVideo;self.onGalleryAsset=onGalleryAsset;self.onGalleryBatch=onGalleryBatch;self.galleryHighQuality=galleryHighQuality;self.onGalleryQuality=onGalleryQuality;self.onOpenGallery=onOpenGallery;self.onVideoNote=onVideoNote
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            switch phase {
            case .ready:
                PixelDirectCamera(onPhoto:{data in
                    onPhoto(data)
                    if dismissOnCapture { dismiss() }
                },onVideo:onVideo == nil ? nil:{media in
                    onVideo?(media)
                    if dismissOnCapture{dismiss()}
                },startVideo:startVideo,onCancel:{dismiss()},onFailure:{
                        // Background/Control Center interruptions are not capture errors.
                        if scenePhase == .active && UIApplication.shared.applicationState == .active{phase = .failed}
                    },
                    onGalleryAsset:onGalleryAsset.map{callback in {asset in callback(asset);dismiss()}},
                    onGalleryBatch:onGalleryBatch.map{callback in {assets in callback(assets);dismiss()}},
                    galleryHighQuality:galleryHighQuality,onGalleryQuality:onGalleryQuality,
                    onOpenGallery:onOpenGallery.map{callback in {callback();dismiss()}},
                    onVideoNote:onVideoNote.map{callback in {media in callback(media);if dismissOnCapture{dismiss()}}})
            case .loading:
                VStack(spacing:16) {
                    cameraHeader
                    Spacer()
                    ProgressView("Preparando a câmera…").tint(.white).foregroundStyle(.white)
                    Spacer()
                }
            case .denied:
                errorPage("Permita o acesso à câmera",subtitle:"Nos Ajustes, autorize o Pixel a usar a câmera. A câmera não será usada fora desta tela.",settings:true)
            case .micDenied:
                errorPage("Permita o acesso ao microfone",subtitle:"Autorize o microfone nos Ajustes para gravar vídeo com áudio.",settings:true)
            case .restricted:
                errorPage("Acesso à câmera restrito",subtitle:"As restrições deste dispositivo não permitem usar a câmera.")
            case .unavailable:
                errorPage("Câmera indisponível",subtitle:"Este dispositivo ou ambiente de teste não possui uma câmera disponível.")
            case .failed:
                errorPage("Não foi possível concluir a captura",subtitle:"Tente abrir a câmera novamente.",retry:true)
            }
        }
        .preferredColorScheme(.dark)
        .task { await refresh() }
        .onChange(of:scenePhase){_,active in
            // Re-check after the person comes back from iOS Settings.
            if active == .active && phase != .failed { Task { await refresh() } }
        }
    }
    private var cameraHeader: some View {
        HStack {
            PixelRoundButton(icon:"xmark",label:"Fechar"){dismiss()}
            Spacer()
            Text("Câmera").font(.headline)
            Spacer()
            Color.clear.frame(width:44,height:44).accessibilityHidden(true)
        }.padding(.horizontal,16).padding(.top,8)
    }
    private func errorPage(_ title:String,subtitle:String,settings:Bool=false,retry:Bool=false)->some View {
        VStack(spacing:18) {
            cameraHeader
            Spacer()
            Image(systemName:"camera.fill").font(.system(size:52)).foregroundStyle(.secondary)
            Text(title).font(.title2.bold()).multilineTextAlignment(.center)
            Text(subtitle).font(.body).foregroundStyle(.secondary).multilineTextAlignment(.center)
                .padding(.horizontal,24)
            if settings {
                Button {
                    if let url=URL(string:UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                } label: {
                    Text("Abrir Ajustes").font(.body.weight(.semibold))
                        .padding(.horizontal,22).frame(minHeight:44)
                        .pixelGlass(Capsule(),interactive:true)
                }.buttonStyle(.plain)
            }
            if retry {
                Button("Tentar novamente"){Task{await refresh()}}
                    .font(.body.weight(.semibold)).padding(.horizontal,22).frame(minHeight:44)
                    .pixelGlass(Capsule(),interactive:true)
            }
            Spacer()
        }.foregroundStyle(.white).padding(.bottom,20)
    }
    @MainActor private func refresh() async {
        guard !requesting else { return }
        guard AVCaptureDevice.default(for:.video) != nil else {
            phase = .unavailable
            return
        }
        switch AVCaptureDevice.authorizationStatus(for:.video) {
        case .authorized: await prepareVideoPermission()
        case .denied: phase = .denied
        case .restricted: phase = .restricted
        case .notDetermined:
            requesting=true
            phase = .loading
            let allowed=await AVCaptureDevice.requestAccess(for:.video)
            requesting=false
            guard !Task.isCancelled else{return}
            if allowed{await prepareVideoPermission()}else{phase = .denied}
        @unknown default: phase = .unavailable
        }
    }
    @MainActor private func prepareVideoPermission() async{
        guard startVideo,onVideo != nil else{phase = .ready;return}
        switch AVCaptureDevice.authorizationStatus(for:.audio){
        case .authorized:phase = .ready
        case .notDetermined:
            requesting=true;phase = .loading
            let allowed=await AVCaptureDevice.requestAccess(for:.audio)
            requesting=false
            phase=allowed ? .ready:.micDenied
        default:phase = .micDenied
        }
    }
}

// Selected/captured images are decoded and downsampled with normalized
// orientation; no EXIF/location metadata or original image file is copied.
enum PixelPhotoJPEG {
    static func normalize(_ image:UIImage,maxDimension:CGFloat=1600)->Data? {
        guard image.size.width>0,image.size.height>0,maxDimension>0 else{return nil}
        let source=CGSize(width:image.size.width*image.scale,height:image.size.height*image.scale)
        let ratio=min(1,maxDimension/max(source.width,source.height))
        let size=CGSize(width:max(1,(source.width*ratio).rounded(.down)),
                        height:max(1,(source.height*ratio).rounded(.down)))
        let format=UIGraphicsImageRendererFormat()
        format.scale=1
        format.opaque=true
        let normalized=UIGraphicsImageRenderer(size:size,format:format).image{context in
            context.cgContext.setFillColor(UIColor.black.cgColor)
            context.cgContext.fill(CGRect(origin:.zero,size:size))
            image.draw(in:CGRect(origin:.zero,size:size))
        }
        return normalized.jpegData(compressionQuality:0.78)
    }
    static func fitAttachment(_ data:Data)->Data? {
        if data.count<=1_500_000{return data}
        guard let image=UIImage(data:data) else{return nil}
        for quality:CGFloat in [0.68,0.54,0.42,0.30] {
            if let compressed=image.jpegData(compressionQuality:quality),compressed.count<=1_500_000{return compressed}
        }
        return normalize(image,maxDimension:1400).flatMap{$0.count<=1_500_000 ? $0:nil}
    }
    static func decode(_ bytes:Data,maxDimension:Int=1600)->Data? {
        guard let source=CGImageSourceCreateWithData(bytes as CFData,nil),maxDimension>0 else{return nil}
        let options:[CFString:Any]=[
            kCGImageSourceCreateThumbnailFromImageAlways:true,
            kCGImageSourceCreateThumbnailWithTransform:true,
            kCGImageSourceThumbnailMaxPixelSize:maxDimension,
            kCGImageSourceShouldCacheImmediately:true
        ]
        guard let image=CGImageSourceCreateThumbnailAtIndex(source,0,options as CFDictionary) else{return nil}
        return UIImage(cgImage:image).jpegData(compressionQuality:0.78)
    }
}
