import SwiftUI
import UIKit
import AVFoundation
import Photos
import CoreImage

/// The only capture screen. There is no UIImagePickerController review UI:
/// the explicit shutter/stop event returns a private draft to the existing
/// caller, which is responsible for the final caption/share confirmation.
struct PixelDirectCamera:View{
    let onPhoto:(Data)->Void
    let onVideo:((PixelVideoMedia)->Void)?
    let startVideo:Bool
    let onCancel:()->Void
    let onFailure:()->Void
    var onGalleryAsset:((PHAsset)->Void)?=nil
    var onGalleryBatch:(([PHAsset])->Void)?=nil
    var galleryHighQuality=false
    var onGalleryQuality:((Bool)->Void)?=nil
    @State private var selectedHD=false
    var onOpenGallery:(()->Void)?=nil
    var onVideoNote:((PixelVideoMedia)->Void)?=nil
    @StateObject private var gallery=StatusPhotoLibrary()
    @State private var galleryShown=true
    @State private var fullGallery=false
    @State private var galleryPending:[PHAsset]=[]
    @State private var gallerySystemFallback=false
    @State private var selectedMode=1
    @State private var effectsShown=false
    @State private var effect=0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @StateObject private var camera=PixelDirectCameraController()
    @Environment(\.scenePhase) private var scenePhase
    @State private var micDenied=false
    @State private var requestingMic=false
    @State private var angle:CGFloat=90
    @State private var visible=false

    var body:some View{
        Group{
        if onGalleryAsset != nil && onOpenGallery != nil{chatCameraLayout}
        else{GeometryReader{geo in
            let width=geo.size.width
            let previewHeight=min(width*(camera.videoMode ? 16.0/9.0:4.0/3.0),max(120,geo.size.height-218))
            VStack(spacing:0){
                ZStack{
                    if camera.videoMode && camera.recording{
                        TimelineView(.periodic(from:.now,by:1)){context in
                            Text(chatDuration(max(0,Int(context.date.timeIntervalSince(camera.recordedAt ?? context.date)))))
                                .font(.system(size:17,weight:.semibold,design:.monospaced))
                                .foregroundStyle(.red)
                        }
                    }else{
                        Button{camera.cycleFlash()}label:{
                            Image(systemName:camera.flash == .off ? "bolt.slash.fill":camera.flash == .auto ? "bolt.badge.a.fill":"bolt.fill")
                                .font(.system(size:23,weight:.medium))
                                .foregroundStyle(camera.flash == .on ? .yellow:.white)
                                .frame(width:52,height:52)
                        }.buttonStyle(.plain).disabled(!camera.hasFlash || !camera.ready || camera.busy)
                            .opacity(camera.hasFlash ? 1:0.35).accessibilityLabel("Flash")
                            .accessibilityValue(camera.flash == .off ? "Desativado":camera.flash == .on ? "Ativado":"Automático")
                    }
                }.frame(maxWidth:.infinity,maxHeight:.infinity)
                ZStack(alignment:.bottom){
                    PixelDirectCameraPreview(session:camera.session,angle:$angle,onFocus:camera.focus)
                        .frame(width:width,height:previewHeight)
                        .clipped()
                    if camera.ready{
                        HStack(spacing:2){
                            ForEach(camera.zoomChoices,id:\.self){zoom in
                                Button{camera.zoom(to:zoom)}label:{
                                    Text(zoom == 0.5 ? "0,5":zoom == 1 ? (camera.zoomValue==zoom ? "1×":"1"):(camera.zoomValue==zoom ? "2×":"2"))
                                        .font(.system(size:15,weight:.medium))
                                        .foregroundStyle(camera.zoomValue==zoom ? Color.yellow:Color.white)
                                        .frame(width:38,height:38)
                                        .background(camera.zoomValue==zoom ? Color.black.opacity(0.55):.clear,in:Circle())
                                }.buttonStyle(.plain).disabled(camera.busy && !camera.recording)
                                    .accessibilityLabel("Zoom "+String(Double(zoom))+" vezes")
                            }
                        }.padding(.bottom,16)
                    }else{
                        ProgressView().tint(.white).frame(maxWidth:.infinity,maxHeight:.infinity)
                    }
                    if camera.busy && !camera.recording{
                        ProgressView().tint(.white).padding(16).background(.black.opacity(0.65),in:Capsule())
                            .frame(maxWidth:.infinity,maxHeight:.infinity)
                    }
                }
                VStack(spacing:20){
                    Button{
                        if camera.recording{camera.stopMovie()}
                        else if camera.videoMode{camera.startMovie(angle:angle)}
                        else{camera.takePhoto(angle:angle)}
                    }label:{
                        ZStack{
                            Circle().strokeBorder(.white.opacity(0.72),lineWidth:2).frame(width:78,height:78)
                            Circle().fill(.white.opacity(0.10)).frame(width:76,height:76)
                            if camera.recording{
                                RoundedRectangle(cornerRadius:9).fill(.red).frame(width:34,height:34)
                            }else{
                                Circle().fill(camera.videoMode ? Color.red:Color.white).frame(width:66,height:66)
                            }
                        }.frame(width:88,height:88)
                    }.buttonStyle(.plain).disabled(!camera.ready || (camera.busy && !camera.recording))
                        .accessibilityLabel(camera.recording ? "Parar gravação":camera.videoMode ? "Gravar vídeo":"Tirar foto")
                    HStack(spacing:18){
                        Button{camera.deactivate();onCancel()}label:{
                            Image(systemName:"xmark").font(.system(size:22,weight:.medium))
                                .frame(width:48,height:48).background(Color.white.opacity(0.13),in:Circle())
                        }.buttonStyle(.plain).accessibilityLabel("Fechar câmera")
                        Spacer(minLength:0)
                        if onVideo != nil{
                            HStack(spacing:0){
                                modeButton("VÍDEO",video:true)
                                modeButton("FOTO",video:false)
                            }.padding(3).background(Color.white.opacity(0.10),in:Capsule())
                                .disabled(camera.busy || !camera.ready || requestingMic)
                        }
                        Spacer(minLength:0)
                        Button{camera.flip()}label:{
                            Image(systemName:"arrow.triangle.2.circlepath.camera")
                                .font(.system(size:24,weight:.medium))
                                .frame(width:48,height:48).background(Color.white.opacity(0.13),in:Circle())
                        }.buttonStyle(.plain).disabled(camera.busy || !camera.ready || !camera.canFlip)
                            .accessibilityLabel("Alternar câmera")
                    }.padding(.horizontal,30)
                }.padding(.top,12).padding(.bottom,8)
            }.foregroundStyle(.white).frame(maxWidth:.infinity,maxHeight:.infinity)
        }
        }
        }
        .background(Color.black.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .statusBarHidden(true)
        .onAppear{
            visible=true
            camera.onPhoto={data in onPhoto(filteredPhoto(data))}
            camera.onMovie={media in
                if selectedMode==2,let onVideoNote{onVideoNote(media)}
                else{onVideo?(media)}
            };camera.onFailure=onFailure
            selectedMode=startVideo ? 0:1
            selectedHD=galleryHighQuality
            camera.activate(video:startVideo && onVideo != nil)
            if onGalleryAsset != nil{gallery.refresh()}
        }
        .onDisappear{visible=false;camera.deactivate();gallery.stop()}
        .onChange(of:scenePhase){_,phase in
            if phase == .background{camera.deactivate()}
            else if phase == .active,visible{
                if camera.needsActivation && !fullGallery{camera.activate(video:camera.videoMode)}
                if onGalleryAsset != nil{gallery.refresh()}
            }
        }
        .sheet(isPresented:$fullGallery,onDismiss:finishFullGallery){
            PixelCameraPhotoGallery(library:gallery,hd:Binding(get:{selectedHD},set:{selectedHD=$0;onGalleryQuality?($0)}),multipleAllowed:onGalleryBatch != nil,
                onClose:{fullGallery=false},onSelect:{assets in galleryPending=assets;fullGallery=false},
                onSystemPicker:{gallerySystemFallback=true;fullGallery=false})
        }
        .alert("Acesso ao microfone",isPresented:$micDenied){
            Button("Abrir Ajustes"){if let url=URL(string:UIApplication.openSettingsURLString){UIApplication.shared.open(url)}}
            Button("Cancelar",role:.cancel){}
        }message:{Text("Autorize o microfone para gravar vídeos com áudio. Você ainda pode tirar fotos.")}
    }
    // Conversation-only camera. The preview and controls share one surface;
    // the strip is real PhotoKit content, not screenshots or placeholder files.
    private var chatCameraLayout:some View{
        GeometryReader{geo in
            let width=geo.size.width
            let rowHeight:CGFloat=min(113,max(83,width*0.288))
            let cell:CGFloat=min(94,max(65,width*0.217))
            VStack(spacing:0){
                ZStack(alignment:.top){
                    PixelDirectCameraPreview(session:camera.session,angle:$angle,onFocus:camera.focus)
                        .saturation(effect==1 && !camera.videoMode ? 0:1)
                        .brightness(effect==2 && !camera.videoMode ? 0.12:0)
                        .frame(maxWidth:.infinity,maxHeight:.infinity).clipped()
                    if selectedMode==2{
                        Circle().strokeBorder(.white.opacity(0.9),lineWidth:2)
                            .frame(width:min(width*0.83,geo.size.height*0.53),height:min(width*0.83,geo.size.height*0.53))
                            .frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.center)
                            .allowsHitTesting(false).accessibilityHidden(true)
                    }
                    HStack{
                        chatControl("xmark",label:"Fechar câmera"){camera.deactivate();onCancel()}
                        Spacer()
                        if camera.recording{
                            TimelineView(.periodic(from:.now,by:1)){context in
                                Text(chatDuration(max(0,Int(context.date.timeIntervalSince(camera.recordedAt ?? context.date)))))
                                    .font(.system(size:16,weight:.semibold,design:.monospaced)).foregroundStyle(.red)
                            }
                        }
                        Spacer()
                        chatControl(camera.flash == .off ? "bolt.slash.fill":camera.flash == .auto ? "bolt.badge.a.fill":"bolt.fill",label:"Flash"){camera.cycleFlash()}
                            .disabled(!camera.hasFlash || !camera.ready || camera.busy)
                            .opacity(camera.hasFlash ? 1:0.35)
                    }.padding(.horizontal,12).padding(.top,12)
                    VStack(spacing:0){
                        Spacer(minLength:0)
                        if !camera.recording{
                            Capsule().fill(.white).frame(width:36,height:4)
                                .frame(maxWidth:.infinity).frame(height:22).contentShape(Rectangle())
                                .onTapGesture{toggleGallery()}
                                .gesture(DragGesture(minimumDistance:8).onEnded{value in
                                    if value.translation.height>14{setGallery(false)}
                                    else if value.translation.height < -14{if galleryShown{openFullGallery()}else{setGallery(true)}}
                                })
                                .accessibilityLabel(galleryShown ? "Recolher galeria":"Expandir galeria")
                                .accessibilityAddTraits(.isButton).accessibilityAction{toggleGallery()}
                            if galleryShown{
                                galleryStrip(cell:cell)
                            }
                            if effectsShown && !camera.videoMode{
                                HStack(spacing:8){
                                    ForEach(0..<3,id:\.self){index in
                                        Button(["Original","P&B","Claro"][index]){effect=index;effectsShown=false}
                                            .font(.system(size:13,weight:.semibold)).padding(.horizontal,12).frame(height:36)
                                            .background(effect==index ? Color.white.opacity(0.28):Color.black.opacity(0.45),in:Capsule())
                                    }
                                }.padding(6).transition(.opacity)
                            }
                        }
                        HStack(spacing:0){
                            chatControl("photo.fill",label:"Abrir galeria"){
                                openFullGallery()
                            }.disabled(camera.busy || camera.recording)
                            Spacer(minLength:2)
                            chatControl("wand.and.rays",label:"Efeitos da câmera"){
                                withAnimation(reduceMotion ? nil:.easeInOut(duration:0.2)){effectsShown.toggle()}
                            }.disabled(camera.videoMode || camera.busy).opacity(camera.videoMode ? 0.4:1)
                            Spacer(minLength:2)
                            chatShutter
                            Spacer(minLength:2)
                            Button{
                                let choices=camera.zoomChoices
                                guard !choices.isEmpty else{return}
                                let index=choices.firstIndex(of:camera.zoomValue) ?? 0
                                camera.zoom(to:choices[(index+1)%choices.count])
                            }label:{
                                Text(camera.zoomValue==0.5 ? "0,5×":camera.zoomValue==2 ? "2×":"1×")
                                    .font(.system(size:13,weight:.semibold)).foregroundStyle(.yellow)
                                    .frame(width:40,height:40).background(.black.opacity(0.46),in:Circle())
                                    .frame(minWidth:44,minHeight:44)
                            }.buttonStyle(.plain).disabled(!camera.ready || (camera.busy && !camera.recording))
                                .accessibilityLabel("Alterar zoom")
                            Spacer(minLength:2)
                            chatControl("arrow.triangle.2.circlepath",label:"Alternar câmera"){camera.flip()}
                                .disabled(!camera.ready || camera.busy || !camera.canFlip)
                        }.padding(.horizontal,12).frame(height:rowHeight)
                    }
                    if !camera.ready || (camera.busy && !camera.recording){
                        ProgressView().tint(.white).padding(15).background(.black.opacity(0.58),in:Capsule())
                            .frame(maxWidth:.infinity,maxHeight:.infinity).allowsHitTesting(false)
                    }
                }.clipped()
                HStack(spacing:0){
                    chatModeButton("VÍDEO",mode:0).frame(width:82).frame(maxWidth:.infinity,alignment:.trailing)
                    chatModeButton("FOTO",mode:1).frame(width:58)
                    chatModeButton("RECADO DE VÍDEO",mode:2).frame(maxWidth:.infinity)
                }.frame(height:55).padding(.bottom,4).background(Color.black)
                    .disabled(!camera.ready || camera.busy || requestingMic)
            }.foregroundStyle(.white)
        }
    }
    private func galleryStrip(cell:CGFloat)->some View{
        Group{
            if gallery.allowed,let assets=gallery.assets,assets.count>0{
                ScrollView(.horizontal){
                    LazyHStack(spacing:4){
                        ForEach(PixelPhotoAssets(assets,limit:100),id:\.localIdentifier){asset in
                            Button{camera.deactivate();onGalleryAsset?(asset)}label:{
                                StatusPhotoThumbnail(asset:asset,manager:gallery.manager,side:cell,cameraStyle:true)
                            }.buttonStyle(.plain).accessibilityLabel(pixelPhotoAccessibilityLabel(asset))
                        }
                    }
                }.scrollIndicators(.hidden)
            }else{
                Button{
                    if gallery.status == .notDetermined{gallery.open()}
                    else{openFullGallery()}
                }label:{
                    Label(gallery.allowed ? "Abrir galeria":"Permitir acesso às fotos",systemImage:"photo.on.rectangle")
                        .font(.system(size:14,weight:.medium)).frame(maxWidth:.infinity,minHeight:44)
                }.buttonStyle(.plain).background(.black.opacity(0.32))
            }
        }.frame(height:cell)
    }
    private func openFullGallery(){
        guard !fullGallery,!camera.busy,!camera.recording else{return}
        galleryPending=[];gallerySystemFallback=false
        camera.deactivate();gallery.selectAlbum(nil);fullGallery=true
    }
    private func finishFullGallery(){
        let pending=galleryPending
        galleryPending=[]
        gallery.selectAlbum(nil);gallery.refresh()
        if gallerySystemFallback{gallerySystemFallback=false;onOpenGallery?()}
        else if pending.count==1,let asset=pending.first{onGalleryAsset?(asset)}
        else if pending.count>1{onGalleryBatch?(pending)}
        else if visible,scenePhase == .active,camera.needsActivation{
            camera.activate(video:selectedMode != 1)
        }
    }
    private func setGallery(_ expanded:Bool){withAnimation(reduceMotion ? nil:.easeInOut(duration:0.22)){galleryShown=expanded;effectsShown=false}}
    private func toggleGallery(){setGallery(!galleryShown)}
    private func chatControl(_ icon:String,label:String,action:@escaping()->Void)->some View{
        Button(action:action){
            Image(systemName:icon).font(.system(size:22,weight:.medium))
                .foregroundStyle(.white).frame(width:40,height:40)
                .background(.black.opacity(0.46),in:Circle()).frame(minWidth:44,minHeight:44)
        }.buttonStyle(.plain).accessibilityLabel(label)
    }
    private var chatShutter:some View{
        Button{
            if camera.recording{camera.stopMovie()}
            else if camera.videoMode{camera.startMovie(angle:angle,maxDuration:selectedMode==2 ? 59.5:119.5)}
            else{camera.takePhoto(angle:angle)}
        }label:{
            ZStack{
                Circle().strokeBorder(.white,lineWidth:2.5).frame(width:76,height:76)
                if camera.recording{RoundedRectangle(cornerRadius:9).fill(.red).frame(width:32,height:32)}
                else{Circle().fill(camera.videoMode ? Color.red:.white).frame(width:66,height:66)}
            }.frame(width:80,height:80)
        }.buttonStyle(.plain).disabled(!camera.ready || (camera.busy && !camera.recording))
            .accessibilityLabel(camera.recording ? "Parar gravação":selectedMode==2 ? "Gravar recado de vídeo":camera.videoMode ? "Gravar vídeo":"Tirar foto")
    }
    private func chatModeButton(_ title:String,mode:Int)->some View{
        Button{
            guard selectedMode != mode else{return}
            if mode==1{selectedMode=mode;camera.setMode(video:false);return}
            func select(){selectedMode=mode;effect=0;effectsShown=false;if !camera.videoMode{camera.setMode(video:true)}}
            switch AVCaptureDevice.authorizationStatus(for:.audio){
            case .authorized:select()
            case .notDetermined:
                requestingMic=true
                Task{@MainActor in
                    let allowed=await AVCaptureDevice.requestAccess(for:.audio)
                    requestingMic=false
                    guard visible else{return}
                    if allowed{select()}else{micDenied=true}
                }
            default:micDenied=true
            }
        }label:{
            Text(title).font(.system(size:14,weight:.medium)).lineLimit(1).minimumScaleFactor(0.70)
                .foregroundStyle(selectedMode==mode ? .yellow:.white).frame(maxWidth:.infinity,minHeight:44)
        }.buttonStyle(.plain).accessibilityAddTraits(selectedMode==mode ? .isSelected:[])
    }
    private func filteredPhoto(_ data:Data)->Data{
        guard effect != 0,let image=CIImage(data:data),let filter=CIFilter(name:"CIColorControls") else{return data}
        filter.setValue(image,forKey:kCIInputImageKey)
        filter.setValue(effect==1 ? 0.0:1.0,forKey:kCIInputSaturationKey)
        filter.setValue(effect==2 ? 0.12:0.0,forKey:kCIInputBrightnessKey)
        guard let result=filter.outputImage,let cg=CIContext().createCGImage(result,from:result.extent),
              let jpeg=PixelPhotoJPEG.normalize(UIImage(cgImage:cg)),let bounded=PixelPhotoJPEG.fitAttachment(jpeg) else{return data}
        return bounded
    }
    private func modeButton(_ title:String,video:Bool)->some View{
        Button{
            guard camera.videoMode != video else{return}
            if !video{camera.setMode(video:false);return}
            switch AVCaptureDevice.authorizationStatus(for:.audio){
            case .authorized:camera.setMode(video:true)
            case .notDetermined:
                requestingMic=true
                Task{@MainActor in
                    let allowed=await AVCaptureDevice.requestAccess(for:.audio)
                    requestingMic=false
                    guard visible else{return}
                    if allowed{camera.setMode(video:true)}else{micDenied=true}
                }
            default:micDenied=true
            }
        }label:{
            Text(title).font(.system(size:14,weight:.medium))
                .foregroundStyle(camera.videoMode==video ? Color.yellow:.white)
                .padding(.horizontal,18).frame(height:42)
                .background(camera.videoMode==video ? Color.white.opacity(0.14):Color.clear,in:Capsule())
        }.buttonStyle(.plain).accessibilityAddTraits(camera.videoMode==video ? .isSelected:[])
    }
}

private final class PixelDirectCameraLayerView:UIView{
    override class var layerClass:AnyClass{AVCaptureVideoPreviewLayer.self}
    var previewLayer:AVCaptureVideoPreviewLayer{layer as! AVCaptureVideoPreviewLayer}
    var angleChanged:((CGFloat)->Void)?
    var focusHandler:((CGPoint)->Void)?
    override func layoutSubviews(){
        super.layoutSubviews()
        let orientation=window?.windowScene?.interfaceOrientation ?? .portrait
        let angle:CGFloat
        switch orientation{
        case .landscapeLeft:angle=180
        case .landscapeRight:angle=0
        case .portraitUpsideDown:angle=270
        default:angle=90
        }
        if let connection=previewLayer.connection,connection.isVideoRotationAngleSupported(angle){connection.videoRotationAngle=angle}
        angleChanged?(angle)
    }
    @objc func tap(_ recognizer:UITapGestureRecognizer){
        focusHandler?(previewLayer.captureDevicePointConverted(fromLayerPoint:recognizer.location(in:self)))
    }
}
private struct PixelDirectCameraPreview:UIViewRepresentable{
    let session:AVCaptureSession
    @Binding var angle:CGFloat
    let onFocus:(CGPoint)->Void
    func makeUIView(context:Context)->PixelDirectCameraLayerView{
        let view=PixelDirectCameraLayerView()
        view.backgroundColor = .black
        view.previewLayer.videoGravity = .resizeAspectFill
        view.previewLayer.session=session
        view.addGestureRecognizer(UITapGestureRecognizer(target:view,action:#selector(PixelDirectCameraLayerView.tap(_:))))
        view.isAccessibilityElement=false
        return view
    }
    func updateUIView(_ view:PixelDirectCameraLayerView,context:Context){
        view.angleChanged={new in
            if angle != new{DispatchQueue.main.async{angle=new}}
        }
        view.focusHandler=onFocus
        view.setNeedsLayout()
    }
    static func dismantleUIView(_ view:PixelDirectCameraLayerView,coordinator:()){
        view.previewLayer.session=nil;view.angleChanged=nil;view.focusHandler=nil
    }
}

/// UI state is only mutated on main. All session/device changes run on a
/// serial queue; a generation invalidates captures after dismissal/background.
private final class PixelDirectCameraController:NSObject,ObservableObject,AVCapturePhotoCaptureDelegate,AVCaptureFileOutputRecordingDelegate{
    let session=AVCaptureSession()
    private let photoOutput=AVCapturePhotoOutput()
    private let movieOutput=AVCaptureMovieFileOutput()
    private let queue=DispatchQueue(label:"com.pixel.messenger.camera.capture",qos:.userInitiated)
    private let lock=NSLock()
    private var generation:UUID?
    private var token:UUID?{lock.lock();defer{lock.unlock()};return generation}
    private func setToken(_ value:UUID?){lock.lock();generation=value;lock.unlock()}
    var needsActivation:Bool{token==nil}
    // Queue-owned hardware state and pending requests.
    private var videoInput:AVCaptureDeviceInput?
    private var audioInput:AVCaptureDeviceInput?
    private var device:AVCaptureDevice?
    private var baseZoom:CGFloat=1
    private var pendingPhoto:(Int64,UUID)?
    private var pendingMovie:(URL,UUID)?
    private var configured=false
    private var configuredVideo=false
    private var observers:[NSObjectProtocol]=[]
    private var exportTask:Task<Void,Never>?
    @Published private(set) var ready=false
    @Published private(set) var busy=false
    @Published private(set) var recording=false
    @Published private(set) var videoMode=false
    @Published private(set) var recordedAt:Date?
    @Published private(set) var flash:AVCaptureDevice.FlashMode = .auto
    @Published private(set) var hasFlash=false
    @Published private(set) var zoomChoices:[CGFloat]=[1]
    @Published private(set) var zoomValue:CGFloat=1
    @Published private(set) var canFlip=true
    var onPhoto:((Data)->Void)?
    var onMovie:((PixelVideoMedia)->Void)?
    var onFailure:(()->Void)?

    override init(){
        super.init()
        let center=NotificationCenter.default
        observers.append(center.addObserver(forName:AVCaptureSession.wasInterruptedNotification,object:session,queue:.main){[weak self] _ in
            guard let self,self.token != nil else{return}
            // A capture interrupted by the system is not a completed draft.
            // Present the existing retry state rather than retaining a blank preview.
            self.fail()
        })
        observers.append(center.addObserver(forName:AVCaptureSession.runtimeErrorNotification,object:session,queue:.main){[weak self] _ in
            guard let self,self.token != nil else{return};self.fail()
        })
    }
    deinit{observers.forEach{NotificationCenter.default.removeObserver($0)}}

    func activate(video:Bool){
        guard token==nil else{return}
        let id=UUID();setToken(id)
        ready=false;busy=false;recording=false;recordedAt=nil;videoMode=video;flash=video ? .off:.auto
        queue.async{[self] in
            guard token==id else{return}
            if !configured{
                guard configure() else{notifyFailure(id);return}
            }
            guard configureMode(video:video) else{notifyFailure(id);return}
            guard token==id else{return}
            if !session.isRunning{session.startRunning()}
            let running=session.isRunning
            if running,let device{setBaseZoom(device)}
            publishDevice(id:id,video:video,ready:running)
            if !running{notifyFailure(id)}
        }
    }
    func deactivate(){
        setToken(nil);exportTask?.cancel();exportTask=nil
        ready=false;busy=false;recording=false;recordedAt=nil
        queue.async{[self] in
            // Do not retain a recording after the person cancels/leaves.
            if movieOutput.isRecording{movieOutput.stopRecording()}
            setTorch(false)
            if session.isRunning{session.stopRunning()}
        }
    }
    private func fail(){deactivate();onFailure?()}
    private func notifyFailure(_ id:UUID){
        DispatchQueue.main.async{[weak self] in guard let self,self.token==id else{return};self.fail()}
    }
    private func cameraDevice(_ position:AVCaptureDevice.Position)->AVCaptureDevice?{
        if position == .back{
            return AVCaptureDevice.default(.builtInTripleCamera,for:.video,position:position)
                ?? AVCaptureDevice.default(.builtInDualWideCamera,for:.video,position:position)
                ?? AVCaptureDevice.default(.builtInDualCamera,for:.video,position:position)
                ?? AVCaptureDevice.default(.builtInWideAngleCamera,for:.video,position:position)
        }
        return AVCaptureDevice.default(.builtInWideAngleCamera,for:.video,position:position)
    }
    private func configure()->Bool{
        guard let camera=cameraDevice(.back) ?? cameraDevice(.front),let input=try? AVCaptureDeviceInput(device:camera) else{return false}
        session.beginConfiguration()
        defer{session.commitConfiguration()}
        // A partially configured failed attempt must not poison a retry.
        session.inputs.forEach{session.removeInput($0)}
        session.outputs.forEach{session.removeOutput($0)}
        audioInput=nil;videoInput=nil
        guard session.canAddInput(input) else{return false}
        session.addInput(input)
        guard session.canAddOutput(photoOutput) else{return false}
        session.addOutput(photoOutput)
        if session.canSetSessionPreset(.photo){session.sessionPreset = .photo}
        videoInput=input;device=camera
        configured=true;configuredVideo=false
        setBaseZoom(camera)
        return true
    }
    private func configureMode(video:Bool)->Bool{
        guard configured,!movieOutput.isRecording else{return false}
        session.beginConfiguration()
        defer{session.commitConfiguration()}
        if video{
            guard AVCaptureDevice.authorizationStatus(for:.audio) == .authorized,
                  let microphone=AVCaptureDevice.default(for:.audio) else{return false}
            if session.canSetSessionPreset(.hd1280x720){session.sessionPreset = .hd1280x720}
            else if session.canSetSessionPreset(.high){session.sessionPreset = .high}
            if audioInput==nil{
                guard let input=try? AVCaptureDeviceInput(device:microphone),session.canAddInput(input) else{return false}
                session.addInput(input);audioInput=input
            }
            if !session.outputs.contains(where:{$0===movieOutput}){
                guard session.canAddOutput(movieOutput) else{return false}
                session.addOutput(movieOutput)
            }
            movieOutput.maxRecordedDuration=CMTime(seconds:119.5,preferredTimescale:600)
            movieOutput.maxRecordedFileSize=90_000_000
        }else{
            if session.outputs.contains(where:{$0===movieOutput}){session.removeOutput(movieOutput)}
            if let audioInput{session.removeInput(audioInput);self.audioInput=nil}
            if session.canSetSessionPreset(.photo){session.sessionPreset = .photo}
        }
        configuredVideo=video
        return true
    }
    func setMode(video:Bool){
        guard ready,!busy,let id=token,video != videoMode else{return}
        busy=true;flash=video ? .off:.auto
        queue.async{[self] in
            guard token==id else{return}
            setTorch(false)
            guard configureMode(video:video) else{notifyFailure(id);return}
            publishDevice(id:id,video:video,ready:session.isRunning)
        }
    }
    private func setBaseZoom(_ device:AVCaptureDevice){
        let ultra=device.constituentDevices.contains(where:{$0.deviceType == .builtInUltraWideCamera})
        baseZoom=ultra ? CGFloat(device.virtualDeviceSwitchOverVideoZoomFactors.first?.doubleValue ?? 1):1
        do{
            try device.lockForConfiguration()
            defer{device.unlockForConfiguration()}
            device.videoZoomFactor=min(device.maxAvailableVideoZoomFactor,max(device.minAvailableVideoZoomFactor,baseZoom))
        }catch{}
    }
    private func publishDevice(id:UUID,video:Bool,ready:Bool){
        guard let device else{notifyFailure(id);return}
        let ratios:[CGFloat]=[0.5,1,2]
        let choices=ratios.filter{ratio in
            baseZoom * ratio >= device.minAvailableVideoZoomFactor - 0.001 &&
            baseZoom * ratio <= device.maxAvailableVideoZoomFactor + 0.001
        }
        let actual=device.videoZoomFactor/baseZoom
        let flash=video ? device.hasTorch:device.hasFlash
        let flip=cameraDevice(device.position == .front ? .back:.front) != nil
        DispatchQueue.main.async{[weak self] in
            guard let self,self.token==id else{return}
            self.ready=ready;self.busy=false;self.videoMode=video;self.hasFlash=flash;self.canFlip=flip
            self.zoomChoices=choices.isEmpty ? [1]:choices
            self.zoomValue=choices.min(by:{abs($0-actual)<abs($1-actual)}) ?? 1
        }
    }
    func flip(){
        guard ready,!busy,canFlip,let id=token else{return}
        busy=true
        queue.async{[self] in
            guard token==id,let old=videoInput,let device,
                  let next=cameraDevice(device.position == .front ? .back:.front),let input=try? AVCaptureDeviceInput(device:next) else{
                notifyFailure(id);return
            }
            session.beginConfiguration()
            session.removeInput(old)
            if session.canAddInput(input){
                session.addInput(input);videoInput=input;self.device=next
            }else if session.canAddInput(old){session.addInput(old)}
            else{session.commitConfiguration();notifyFailure(id);return}
            session.commitConfiguration()
            if let activeDevice=self.device{setBaseZoom(activeDevice)}
            publishDevice(id:id,video:configuredVideo,ready:session.isRunning)
        }
    }
    func zoom(to value:CGFloat){
        guard ready,zoomChoices.contains(value),let id=token else{return}
        queue.async{[self] in
            guard token==id,let device else{return}
            do{
                try device.lockForConfiguration();defer{device.unlockForConfiguration()}
                device.videoZoomFactor=min(device.maxAvailableVideoZoomFactor,max(device.minAvailableVideoZoomFactor,baseZoom*value))
                DispatchQueue.main.async{[weak self] in if self?.token==id{self?.zoomValue=value}}
            }catch{}
        }
    }
    func focus(_ point:CGPoint){
        guard let id=token,ready else{return}
        queue.async{[self] in
            guard token==id,let device else{return}
            do{
                try device.lockForConfiguration();defer{device.unlockForConfiguration()}
                if device.isFocusPointOfInterestSupported,device.isFocusModeSupported(.autoFocus){device.focusPointOfInterest=point;device.focusMode = .autoFocus}
                if device.isExposurePointOfInterestSupported,device.isExposureModeSupported(.continuousAutoExposure){device.exposurePointOfInterest=point;device.exposureMode = .continuousAutoExposure}
            }catch{}
        }
    }
    func cycleFlash(){
        guard hasFlash,!busy else{return}
        flash=videoMode ? (flash == .on ? .off:.on):(flash == .auto ? .on:flash == .on ? .off:.auto)
    }
    private func setTorch(_ enabled:Bool){
        guard let device,device.hasTorch else{return}
        do{
            try device.lockForConfiguration();defer{device.unlockForConfiguration()}
            if enabled,device.isTorchAvailable,device.isTorchModeSupported(.on){try device.setTorchModeOn(level:min(1,AVCaptureDevice.maxAvailableTorchLevel))}
            else if device.isTorchModeSupported(.off){device.torchMode = .off}
        }catch{}
    }
    func takePhoto(angle:CGFloat){
        guard ready,!busy,let id=token else{return}
        busy=true
        let selectedFlash=flash
        queue.async{[self] in
            guard token==id,session.isRunning,let connection=photoOutput.connection(with:.video) else{notifyFailure(id);return}
            if connection.isVideoRotationAngleSupported(angle){connection.videoRotationAngle=angle}
            let settings=AVCapturePhotoSettings()
            if device?.hasFlash==true,photoOutput.supportedFlashModes.contains(selectedFlash){settings.flashMode=selectedFlash}
            pendingPhoto=(settings.uniqueID,id)
            photoOutput.capturePhoto(with:settings,delegate:self)
        }
    }
    func photoOutput(_ output:AVCapturePhotoOutput,didFinishProcessingPhoto photo:AVCapturePhoto,error:Error?){
        let unique=photo.resolvedSettings.uniqueID
        let bytes=error==nil ? photo.fileDataRepresentation():nil
        queue.async{[self] in
            guard let pending=pendingPhoto,pending.0==unique else{return}
            pendingPhoto=nil
            guard token==pending.1 else{return}
            guard let bytes,let jpeg=PixelPhotoJPEG.decode(bytes),let fitted=PixelPhotoJPEG.fitAttachment(jpeg) else{notifyFailure(pending.1);return}
            DispatchQueue.main.async{[weak self] in
                guard let self,self.token==pending.1 else{return}
                self.deactivate()
                self.onPhoto?(fitted)
            }
        }
    }
    func startMovie(angle:CGFloat,maxDuration:Double=119.5){
        guard ready,videoMode,!busy,let id=token else{return}
        busy=true
        let torch=flash == .on
        queue.async{[self] in
            guard token==id,session.isRunning,let connection=movieOutput.connection(with:.video),!movieOutput.isRecording else{notifyFailure(id);return}
            if connection.isVideoRotationAngleSupported(angle){connection.videoRotationAngle=angle}
            let url=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathExtension("mov")
            pendingMovie=(url,id)
            movieOutput.maxRecordedDuration=CMTime(seconds:maxDuration,preferredTimescale:600)
            setTorch(torch)
            movieOutput.startRecording(to:url,recordingDelegate:self)
        }
    }
    func stopMovie(){
        guard recording,let id=token else{return}
        recording=false;recordedAt=nil
        queue.async{[self] in if token==id,movieOutput.isRecording{movieOutput.stopRecording();setTorch(false)}}
    }
    func fileOutput(_ output:AVCaptureFileOutput,didStartRecordingTo fileURL:URL,from connections:[AVCaptureConnection]){
        queue.async{[self] in
            guard let pending=pendingMovie,pending.0==fileURL,token==pending.1 else{if movieOutput.isRecording{movieOutput.stopRecording()};return}
            DispatchQueue.main.async{[weak self] in
                guard let self,self.token==pending.1 else{return}
                self.recording=true;self.recordedAt=Date()
            }
        }
    }
    func fileOutput(_ output:AVCaptureFileOutput,didFinishRecordingTo outputFileURL:URL,from connections:[AVCaptureConnection],error:Error?){
        let successful=error==nil || ((error as NSError?)?.userInfo[AVErrorRecordingSuccessfullyFinishedKey] as? NSNumber)?.boolValue==true
        queue.async{[self] in
            guard let pending=pendingMovie,pending.0==outputFileURL else{try? FileManager.default.removeItem(at:outputFileURL);return}
            pendingMovie=nil
            setTorch(false)
            guard token==pending.1 else{try? FileManager.default.removeItem(at:outputFileURL);return}
            guard successful else{try? FileManager.default.removeItem(at:outputFileURL);notifyFailure(pending.1);return}
            // The capture session no longer needs to keep the camera/mic on.
            if session.isRunning{session.stopRunning()}
            DispatchQueue.main.async{[weak self] in
                guard let self,self.token==pending.1 else{try? FileManager.default.removeItem(at:outputFileURL);return}
                self.recording=false;self.recordedAt=nil;self.ready=false
                self.exportTask=Task{@MainActor [weak self] in
                    defer{try? FileManager.default.removeItem(at:outputFileURL)}
                    do{
                        let draft=try await PixelVideoFiles.importMovie(outputFileURL)
                        guard let self,self.token==pending.1,!Task.isCancelled else{PixelVideoFiles.removeDraft(draft);return}
                        self.exportTask=nil
                        self.deactivate();self.onMovie?(draft)
                    }catch{
                        if let self,self.token==pending.1,!Task.isCancelled{self.fail()}
                    }
                }
            }
        }
    }
}
