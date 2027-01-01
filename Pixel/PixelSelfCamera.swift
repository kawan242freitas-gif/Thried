import SwiftUI
import UIKit
import AVFoundation

// A real on-device camera preview for call setup. It never connects or streams
// to a remote contact; only a foreground video capture session is configured.
struct PixelSelfCamera:View {
    var front=true
    @Environment(\.scenePhase) private var scenePhase
    @State private var authorization=AVCaptureDevice.authorizationStatus(for:.video)
    var body:some View{
        ZStack{
            Color.black
            if authorization == .authorized && scenePhase == .active{
                PixelSelfCameraLayer(front:front)
            }else if authorization == .notDetermined{ProgressView().tint(.white)}
            else{
                VStack(spacing:5){
                    Image(systemName:"video.slash").font(.title2)
                    Text("Câmera indisponível").font(.caption2).multilineTextAlignment(.center)
                }.foregroundStyle(.white).padding(6)
            }
        }.task{
            if authorization == .notDetermined {
                _ = await AVCaptureDevice.requestAccess(for:.video)
                authorization=AVCaptureDevice.authorizationStatus(for:.video)
            }
        }.onChange(of:scenePhase){_,active in
            if active == .active{authorization=AVCaptureDevice.authorizationStatus(for:.video)}
        }
    }
}
private struct PixelSelfCameraLayer:UIViewRepresentable{
    var front:Bool
    final class Preview:UIView{
        override class var layerClass:AnyClass{AVCaptureVideoPreviewLayer.self}
        var cameraLayer:AVCaptureVideoPreviewLayer{layer as! AVCaptureVideoPreviewLayer}
    }
    final class Coordinator{
        let session=AVCaptureSession()
        let queue=DispatchQueue(label:"pixel.local.camera.preview")
        var lastFront:Bool?
        func start(front:Bool){
            queue.async{[self] in
                if lastFront==front && session.isRunning{return}
                session.beginConfiguration()
                for input in session.inputs{session.removeInput(input)}
                session.sessionPreset = .medium
                let wanted:AVCaptureDevice.Position=front ? .front:.back
                guard let device=AVCaptureDevice.default(.builtInWideAngleCamera,for:.video,position:wanted),
                      let input=try? AVCaptureDeviceInput(device:device),session.canAddInput(input) else{
                    session.commitConfiguration();return
                }
                session.addInput(input)
                session.commitConfiguration()
                lastFront=front
                if !session.isRunning{session.startRunning()}
            }
        }
        func stop(){queue.async{[self] in if session.isRunning{session.stopRunning()};lastFront=nil}}
    }
    func makeCoordinator()->Coordinator{Coordinator()}
    func makeUIView(context:Context)->Preview{
        let view=Preview();view.backgroundColor = .black
        view.cameraLayer.videoGravity = .resizeAspectFill
        view.cameraLayer.session=context.coordinator.session
        context.coordinator.start(front:front);return view
    }
    func updateUIView(_ view:Preview,context:Context){context.coordinator.start(front:front)}
    static func dismantleUIView(_ view:Preview,coordinator:Coordinator){
        coordinator.stop();view.cameraLayer.session=nil
    }
}
struct PixelCallCameraPreview:View{
    let title:String
    @Environment(\.dismiss) private var dismiss
    @State private var enabled=true
    @State private var front=true
    var body:some View{
        ZStack{
            Color.black.ignoresSafeArea()
            if enabled{PixelSelfCamera(front:front).ignoresSafeArea()}
            VStack(spacing:10){
                AccountHeader(title:"Prévia de videoligação",left:.close,action:{dismiss()}){EmptyView()}
                    .padding(.top,10)
                Text(title).font(.headline).foregroundStyle(.white).padding(10).pixelGlass(Capsule())
                Spacer()
                Text("Câmera local • nenhuma transmissão a outro aparelho").font(.caption)
                    .multilineTextAlignment(.center).padding(10).pixelGlass(Capsule())
                HStack(spacing:24){
                    PixelRoundButton(icon:enabled ? "video.fill":"video.slash",size:52,label:"Ativar ou desativar câmera"){enabled.toggle()}
                    PixelRoundButton(icon:"camera.rotate",size:52,label:"Alternar câmera"){front.toggle()}
                    PixelRoundButton(icon:"phone.down.fill",size:52,tint:.red,label:"Encerrar prévia"){dismiss()}
                }.padding(.bottom,24)
            }.padding(.horizontal,16)
        }
    }
}
