import SwiftUI
import Foundation
import AVFoundation
import UIKit
import PhotosUI
import Vision
import CoreImage
import CoreImage.CIFilterBuiltins

// Native local contact code, deliberately not a web link, auth credential or
// verified identity. The UUID is stable for the local profile installation.
struct PixelQRContact:Codable,Equatable {
    let id:UUID
    let name:String
    let handle:String
    private static let prefix="pixel-contact:v1:"
    private static let idKey="pixel.profile.qrID"

    static var localID:UUID {
        if let raw=UserDefaults.standard.string(forKey:idKey),let id=UUID(uuidString:raw){return id}
        let id=UUID()
        UserDefaults.standard.set(id.uuidString,forKey:idKey)
        return id
    }
    private static func cleanName(_ text:String)->String {
        String(text.unicodeScalars.filter{
            !CharacterSet.controlCharacters.contains($0) &&
            !([0x202A,0x202B,0x202C,0x202D,0x202E,0x2066,0x2067,0x2068,0x2069].contains(Int($0.value)))
        }.map(String.init).joined().trimmingCharacters(in:.whitespacesAndNewlines).prefix(80))
    }
    private static func cleanHandle(_ text:String)->String {
        String(text.unicodeScalars.filter{CharacterSet.alphanumerics.contains($0) || "._-".unicodeScalars.contains($0)}.map(String.init).joined().prefix(40))
    }
    static func local(profile:PixelProfile)->PixelQRContact {
        let name=cleanName(profile.name)
        return PixelQRContact(id:localID,name:name.isEmpty ? "Meu perfil":name,handle:cleanHandle(profile.handle))
    }
    var encoded:String?{
        guard let data=try? JSONEncoder().encode(self) else{return nil}
        let safe=data.base64EncodedString().replacingOccurrences(of:"+",with:"-").replacingOccurrences(of:"/",with:"_").replacingOccurrences(of:"=",with:"")
        return Self.prefix+safe
    }
    static func decode(_ raw:String)->PixelQRContact? {
        guard raw.utf8.count<=2048,raw.hasPrefix(prefix) else{return nil}
        var encoded=String(raw.dropFirst(prefix.count))
        guard !encoded.isEmpty,encoded.utf8.allSatisfy({
            ($0>=65 && $0<=90) || ($0>=97 && $0<=122) || ($0>=48 && $0<=57) || $0==45 || $0==95
        }) else{return nil}
        encoded=encoded.replacingOccurrences(of:"-",with:"+").replacingOccurrences(of:"_",with:"/")
        let remainder=encoded.utf8.count%4
        if remainder != 0{encoded+=String(repeating:"=",count:4-remainder)}
        guard let data=Data(base64Encoded:encoded),
              let decoded=try? JSONDecoder().decode(PixelQRContact.self,from:data),
              !decoded.name.isEmpty,decoded.name==cleanName(decoded.name),
              decoded.handle==cleanHandle(decoded.handle) else{return nil}
        return decoded
    }
}

// All capture session configuration/start/stop/torch operations stay on a
// dedicated serial queue. Published state and metadata callbacks stay on main.
private final class PixelQRCamera:NSObject,ObservableObject,AVCaptureMetadataOutputObjectsDelegate {
    enum State:Equatable {case checking,requesting,starting,ready,denied,restricted,unavailable,interrupted,failed}
    let session=AVCaptureSession()
    @Published private(set) var state:State = .checking
    @Published private(set) var torchAvailable=false
    @Published private(set) var torchOn=false
    var onCode:((String)->Void)?
    private let queue=DispatchQueue(label:"com.pixel.messenger.qr-camera",qos:.userInitiated)
    private let activeLock=NSLock()
    private var activeValue=false
    private var active:Bool{
        get{activeLock.lock();defer{activeLock.unlock()};return activeValue}
        set{activeLock.lock();activeValue=newValue;activeLock.unlock()}
    }
    private var requestInFlight=false
    private var consumed=false
    // Owned exclusively by camera queue:
    private var configured=false
    private var device:AVCaptureDevice?
    private var observers:[NSObjectProtocol]=[]

    override init(){
        super.init()
        let center=NotificationCenter.default
        observers.append(center.addObserver(forName:AVCaptureSession.wasInterruptedNotification,object:session,queue:.main){[weak self] _ in
            guard let self,self.active else{return}
            self.state = .interrupted
            self.torchOn=false
        })
        observers.append(center.addObserver(forName:AVCaptureSession.interruptionEndedNotification,object:session,queue:.main){[weak self] _ in
            guard let self,self.active else{return};self.startAuthorized()
        })
        observers.append(center.addObserver(forName:AVCaptureSession.runtimeErrorNotification,object:session,queue:.main){[weak self] _ in
            guard let self,self.active else{return}
            self.active=false
            self.state = .failed
            self.queue.async{[weak self] in self?.stopSession()}
        })
    }
    deinit {
        observers.forEach{NotificationCenter.default.removeObserver($0)}
        // The explicit stop command retains the camera until the queue drains.
    }
    func setActive(_ value:Bool){
        if !value {
            active=false;consumed=false
            torchOn=false
            queue.async { [self] in stopSession() }
            return
        }
        let alreadyActive=active
        active=true
        switch AVCaptureDevice.authorizationStatus(for:.video){
        case .authorized:
            if !alreadyActive || state != .ready {startAuthorized()}
        case .notDetermined:
            state = .requesting
            guard !requestInFlight else{return};requestInFlight=true
            AVCaptureDevice.requestAccess(for:.video){[weak self] granted in
                DispatchQueue.main.async{
                    guard let self else{return}
                    self.requestInFlight=false
                    if granted {
                        if self.active{self.startAuthorized()}
                    }else{
                        self.state = .denied
                    }
                }
            }
        case .denied:state = .denied
        case .restricted:state = .restricted
        @unknown default:state = .unavailable
        }
    }
    private func startAuthorized(){
        guard active else{return}
        state = .starting
        queue.async{[self] in
            guard active else{return}
            guard configured || configureSession() else{
                DispatchQueue.main.async{[weak self] in if self?.active==true{self?.state = .unavailable}}
                return
            }
            guard active else{return}
            if !session.isRunning {session.startRunning()}
            let running=session.isRunning
            let hasTorch=device.map{$0.hasTorch && $0.isTorchAvailable} ?? false
            DispatchQueue.main.async{[weak self] in
                guard let self,self.active else{return}
                self.torchAvailable=hasTorch
                self.state=running ? .ready:.failed
            }
        }
    }
    private func configureSession()->Bool{
        guard let camera=AVCaptureDevice.default(.builtInWideAngleCamera,for:.video,position:.back) ?? AVCaptureDevice.default(for:.video),
              let input=try? AVCaptureDeviceInput(device:camera) else{return false}
        let output=AVCaptureMetadataOutput()
        session.beginConfiguration()
        defer{session.commitConfiguration()}
        session.inputs.forEach{session.removeInput($0)}
        session.outputs.forEach{session.removeOutput($0)}
        if session.canSetSessionPreset(.high){session.sessionPreset = .high}
        guard session.canAddInput(input) else{return false};session.addInput(input)
        guard session.canAddOutput(output) else{return false};session.addOutput(output)
        guard output.availableMetadataObjectTypes.contains(.qr) else{return false}
        output.setMetadataObjectsDelegate(self,queue:.main)
        output.metadataObjectTypes=[.qr]
        device=camera;configured=true
        return true
    }
    private func stopSession(){
        if let device,device.hasTorch {
            do{
                try device.lockForConfiguration()
                if device.isTorchModeSupported(.off){device.torchMode = .off}
                device.unlockForConfiguration()
            }catch{}
        }
        if session.isRunning{session.stopRunning()}
    }
    func toggleTorch(){
        guard active,state == .ready,torchAvailable else{return}
        let enable = !torchOn
        queue.async{[weak self] in
            guard let self,let device=self.device,device.hasTorch,device.isTorchAvailable else{return}
            do{
                try device.lockForConfiguration()
                defer{device.unlockForConfiguration()}
                if enable && device.isTorchModeSupported(.on){try device.setTorchModeOn(level:min(1,AVCaptureDevice.maxAvailableTorchLevel))}
                else if device.isTorchModeSupported(.off){device.torchMode = .off}
                let lit=device.torchMode == .on
                DispatchQueue.main.async{[weak self] in if self?.active==true{self?.torchOn=lit}}
            }catch{
                DispatchQueue.main.async{[weak self] in self?.torchOn=false}
            }
        }
    }
    func metadataOutput(_ output:AVCaptureMetadataOutput,didOutput metadataObjects:[AVMetadataObject],from connection:AVCaptureConnection){
        // Never follow the metadata as a URL or dispatch any external action.
        guard active,state == .ready,!consumed,
              let code=metadataObjects.compactMap({($0 as? AVMetadataMachineReadableCodeObject)?.stringValue}).first(where:{!$0.isEmpty}) else{return}
        consumed=true
        onCode?(String(code.prefix(4096)))
    }
}

private final class PixelQRPreviewLayerView:UIView {
    override class var layerClass:AnyClass {AVCaptureVideoPreviewLayer.self}
    var cameraLayer:AVCaptureVideoPreviewLayer {layer as! AVCaptureVideoPreviewLayer}
    override func layoutSubviews(){
        super.layoutSubviews()
        guard let connection=cameraLayer.connection else{return}
        let orientation=window?.windowScene?.interfaceOrientation ?? .portrait
        let angle:CGFloat
        switch orientation{
        case .portrait:angle=90
        case .portraitUpsideDown:angle=270
        case .landscapeLeft:angle=180
        case .landscapeRight:angle=0
        default:angle=90
        }
        if connection.isVideoRotationAngleSupported(angle){connection.videoRotationAngle=angle}
    }
}
private struct PixelQRCameraSurface:UIViewRepresentable{
    let session:AVCaptureSession
    func makeUIView(context:Context)->PixelQRPreviewLayerView{
        let view=PixelQRPreviewLayerView()
        view.backgroundColor = .black
        view.cameraLayer.videoGravity = .resizeAspectFill
        view.cameraLayer.session=session
        view.isAccessibilityElement=false
        return view
    }
    func updateUIView(_ view:PixelQRPreviewLayerView,context:Context){
        if view.cameraLayer.session !== session{view.cameraLayer.session=session}
        view.setNeedsLayout()
    }
}

struct PixelQRScanner:View{
    @EnvironmentObject private var model:PixelStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.pixelAccent) private var pixelGreen
    @StateObject private var camera=PixelQRCamera()
    @AppStorage("pixel.contacts.qrOnboarded") private var onboarded=false
    @State private var visible=false
    @State private var photoPicker=false
    @State private var pickedPhoto:PhotosPickerItem?
    @State private var reading=false
    @State private var readTask:Task<Void,Never>?
    @State private var myCode=false
    @State private var notice:String?
    @State private var pending:PixelQRContact?
    @State private var confirm=false
    var onContact:((PixelQRContact)->Void)?
    init(onContact:((PixelQRContact)->Void)?=nil){self.onContact=onContact}

    var body:some View{
        ZStack{
            Color.black.ignoresSafeArea()
            VStack(spacing:0){
                HStack{
                    PixelRoundButton(icon:"xmark",glyph:24,label:"Fechar"){camera.setActive(false);dismiss()}
                    Spacer()
                    PixelRoundButton(icon:camera.torchOn ? "bolt.fill":"bolt.slash",glyph:23,label:camera.torchOn ? "Desligar flash":"Ligar flash"){camera.toggleTorch()}
                        .opacity(camera.torchAvailable && camera.state == .ready ? 1:0.45)
                        .disabled(!camera.torchAvailable || camera.state != .ready)
                }.padding(.horizontal,16).padding(.vertical,12)
                GeometryReader{geo in
                    ZStack{
                        PixelQRCameraSurface(session:camera.session)
                            .opacity(camera.state == .ready ? 1:0)
                            .accessibilityHidden(true)
                        if camera.state == .ready {
                            let width=max(0,min(geo.size.width*0.72,geo.size.height*0.68))
                            VStack(spacing:13){
                                PixelQRFrame().stroke(pixelGreen,style:StrokeStyle(lineWidth:5,lineCap:.round,lineJoin:.round))
                                    .frame(width:width,height:width)
                                Text("Aponte a câmera para um código QR")
                                    .font(.caption.weight(.medium)).foregroundStyle(.white)
                                    .padding(.horizontal,12).padding(.vertical,7)
                                    .background(.black.opacity(0.64),in:Capsule())
                            }
                        }else{cameraStatus}
                    }.frame(maxWidth:.infinity,maxHeight:.infinity).clipped()
                }
                ZStack{
                    AccountPill(text:"Meu código"){myCode=true}
                    HStack{
                        PixelRoundButton(icon:"photo.on.rectangle",glyph:21,label:"Escolher QR de uma foto"){photoPicker=true}
                        Spacer()
                    }
                }.padding(.horizontal,16).padding(.vertical,14)
                Text("Leia códigos Pixel pela câmera ou escolha uma foto.")
                    .font(.caption).foregroundStyle(pixelMuted)
                    .multilineTextAlignment(.center).padding(.horizontal,20).padding(.bottom,8)
            }.accessibilityHidden(!onboarded)
            if !onboarded{guide}
            if reading{
                Color.black.opacity(0.55).ignoresSafeArea()
                VStack(spacing:12){ProgressView().tint(.white);Text("Lendo código da foto…").font(.subheadline)}.padding(22).background(.regularMaterial,in:RoundedRectangle(cornerRadius:20))
            }
        }.preferredColorScheme(.dark)
        .onAppear{
            visible=true
            camera.onCode={raw in
                guard onboarded else {
                    // Resume detection after the first-use explanation closes.
                    return
                }
                receive(raw)
            }
            refreshCamera()
        }
        .onDisappear{
            visible=false;readTask?.cancel();readTask=nil;camera.onCode=nil;camera.setActive(false)
        }
        .onChange(of:scenePhase){_,_ in refreshCamera()}
        .onChange(of:photoPicker){_,_ in refreshCamera()}
        .onChange(of:pickedPhoto){_,item in if let item{readPhoto(item)}}
        .onChange(of:myCode){_,_ in refreshCamera()}
        .onChange(of:confirm){_,_ in refreshCamera()}
        .onChange(of:notice){_,_ in refreshCamera()}
        .onChange(of:reading){_,_ in refreshCamera()}
        .photosPicker(isPresented:$photoPicker,selection:$pickedPhoto,matching:.images)
        .sheet(isPresented:$myCode){PixelProfileQRCodeView(allowsScan:false)}
        .alert("Contato do Pixel",isPresented:$confirm,presenting:pending){contact in
            Button(onContact == nil ? "Adicionar contato":"Usar dados do contato"){accept(contact)}
            Button("Cancelar",role:.cancel){pending=nil;refreshCamera()}
        }message:{contact in
            Text("\(contact.name)"+(contact.handle.isEmpty ? "":" • @"+contact.handle)+"\nEste perfil não foi verificado. "+(onContact == nil ? "Deseja salvar o contato apenas neste dispositivo?":"Deseja preencher os dados do formulário?"))
        }
        .alert("Código QR",isPresented:Binding(get:{notice != nil},set:{if !$0{notice=nil;refreshCamera()}})){
            Button("OK",role:.cancel){notice=nil;refreshCamera()}
        }message:{Text(notice ?? "")}
    }
    private func refreshCamera(){
        camera.setActive(visible && scenePhase == .active && !photoPicker && !myCode && !reading && !confirm && notice==nil && pending==nil)
    }
    @ViewBuilder private var cameraStatus:some View{
        VStack(spacing:13){
            switch camera.state{
            case .checking,.requesting,.starting:
                ProgressView().tint(.white)
                Text("Preparando câmera…").font(.subheadline)
            case .denied:
                AccountGlyph(icon:.lock,color:pixelMuted,size:40)
                Text("Permita o acesso à câmera").font(.headline)
                Text("Abra os Ajustes do iPhone para permitir que o Pixel escaneie códigos QR.").font(.subheadline).foregroundStyle(pixelMuted).multilineTextAlignment(.center)
                AccountPrimaryButton(title:"Abrir Ajustes"){
                    if let url=URL(string:UIApplication.openSettingsURLString){UIApplication.shared.open(url)}
                }.frame(maxWidth:220)
            case .restricted:
                AccountGlyph(icon:.lock,color:pixelMuted,size:40)
                Text("Acesso à câmera restrito").font(.headline)
                Text("As restrições deste dispositivo não permitem usar a câmera. Você ainda pode escolher uma foto.").font(.subheadline).foregroundStyle(pixelMuted).multilineTextAlignment(.center)
            case .unavailable,.failed,.interrupted:
                Image(systemName:"camera.fill").font(.largeTitle).foregroundStyle(pixelMuted)
                Text(camera.state == .interrupted ? "Câmera interrompida":"Câmera indisponível").font(.headline)
                Text("Tente novamente ou selecione um código QR em Fotos.").font(.subheadline).foregroundStyle(pixelMuted).multilineTextAlignment(.center)
                AccountPill(text:"Tentar novamente"){camera.setActive(false);refreshCamera()}
            case .ready:EmptyView()
            }
        }.padding(25).frame(maxWidth:.infinity)
    }
    private var guide:some View{
        ZStack{
            Color.black.opacity(0.55).ignoresSafeArea()
            VStack(spacing:18){
                ZStack{
                    Circle().fill(Color(red:0.86,green:0.98,blue:0.88)).frame(width:103,height:103)
                    RoundedRectangle(cornerRadius:12).stroke(Color(white:0.20),lineWidth:3)
                        .frame(width:69,height:112).background(.white,in:RoundedRectangle(cornerRadius:12))
                    Image(systemName:"qrcode").font(.system(size:43,weight:.medium)).foregroundStyle(Color(white:0.17))
                }.frame(height:125).accessibilityHidden(true)
                Text("Escaneie o QR code do Pixel").font(.title3.bold()).foregroundStyle(.black).multilineTextAlignment(.center)
                Text("Use a câmera para ler um código de contato. A leitura é feita neste dispositivo e não abre links automaticamente.")
                    .font(.subheadline).foregroundStyle(Color(white:0.32)).multilineTextAlignment(.center)
                Button{onboarded=true;camera.setActive(false);refreshCamera()}label:{
                    Text("OK").font(.body.weight(.semibold)).foregroundStyle(.black)
                        .frame(maxWidth:.infinity,minHeight:44).background(pixelGreen,in:Capsule())
                }.buttonStyle(.plain)
            }.padding(23).frame(maxWidth:290).background(.white,in:RoundedRectangle(cornerRadius:24)).padding(24)
        }
    }
    private func receive(_ raw:String){
        guard visible,!confirm,!reading,notice==nil,pending==nil else{return}
        guard let contact=PixelQRContact.decode(raw) else {
            // External URLs, device-pairing codes and unsupported formats are never opened.
            notice="Este código não é um contato do Pixel. Nenhum link foi aberto."
            refreshCamera();return
        }
        guard contact.id != PixelQRContact.localID else{
            notice="Este é o seu próprio código de perfil.";refreshCamera();return
        }
        guard !model.conversations.contains(where:{$0.qrProfileID==contact.id}) else{
            notice="Este contato já está salvo neste dispositivo.";refreshCamera();return
        }
        pending=contact;confirm=true;refreshCamera()
    }
    private func accept(_ contact:PixelQRContact){
        pending=nil
        if let onContact {
            camera.setActive(false);dismiss();onContact(contact)
        }else{
            // Only this explicit confirmation can create a local contact.
            guard !model.conversations.contains(where:{$0.qrProfileID==contact.id}),
                  let id=model.createConversation(contact.name) else{
                notice="Não foi possível adicionar o contato.";refreshCamera();return
            }
            model.updateContact(id,name:contact.name,phone:nil,username:contact.handle.isEmpty ? nil:contact.handle,birthday:nil)
            model.setQRProfileID(id,contact.id)
            camera.setActive(false);dismiss()
        }
    }
    private func readPhoto(_ item:PhotosPickerItem){
        readTask?.cancel();reading=true;refreshCamera()
        readTask=Task{
            let data=try? await item.loadTransferable(type:Data.self)
            guard !Task.isCancelled else{return}
            let codes:[String]
            if let data,data.count<=40*1024*1024 {
                codes=await Task.detached(priority:.userInitiated){
                    let request=VNDetectBarcodesRequest()
                    request.symbologies=[.qr]
                    let handler=VNImageRequestHandler(data:data,options:[:])
                    do{try handler.perform([request])}catch{return [String]()}
                    return Array(Set((request.results ?? []).compactMap{$0.payloadStringValue}))
                }.value
            }else{codes=[]}
            guard !Task.isCancelled,visible else{return}
            reading=false;pickedPhoto=nil
            if data==nil || (data?.count ?? 0)>40*1024*1024{
                notice="Não foi possível ler essa imagem. Escolha outra foto."
            }else if codes.count>1{
                notice="A foto possui mais de um código QR. Escolha uma foto que mostre apenas um código."
            }else if let code=codes.first{
                receive(code)
            }else{
                notice="Nenhum código QR encontrado na foto selecionada."
            }
            refreshCamera()
        }
    }
}

private struct PixelQRFrame:Shape{
    func path(in rect:CGRect)->Path{
        let r=min(rect.width,rect.height)*0.07,a=min(rect.width,rect.height)*0.19
        var p=Path()
        p.move(to:CGPoint(x:rect.minX,y:rect.minY+a))
        p.addLine(to:CGPoint(x:rect.minX,y:rect.minY+r))
        p.addQuadCurve(to:CGPoint(x:rect.minX+r,y:rect.minY),control:CGPoint(x:rect.minX,y:rect.minY))
        p.addLine(to:CGPoint(x:rect.minX+a,y:rect.minY))
        p.move(to:CGPoint(x:rect.maxX-a,y:rect.minY))
        p.addLine(to:CGPoint(x:rect.maxX-r,y:rect.minY))
        p.addQuadCurve(to:CGPoint(x:rect.maxX,y:rect.minY+r),control:CGPoint(x:rect.maxX,y:rect.minY))
        p.addLine(to:CGPoint(x:rect.maxX,y:rect.minY+a))
        p.move(to:CGPoint(x:rect.maxX,y:rect.maxY-a))
        p.addLine(to:CGPoint(x:rect.maxX,y:rect.maxY-r))
        p.addQuadCurve(to:CGPoint(x:rect.maxX-r,y:rect.maxY),control:CGPoint(x:rect.maxX,y:rect.maxY))
        p.addLine(to:CGPoint(x:rect.maxX-a,y:rect.maxY))
        p.move(to:CGPoint(x:rect.minX+a,y:rect.maxY))
        p.addLine(to:CGPoint(x:rect.minX+r,y:rect.maxY))
        p.addQuadCurve(to:CGPoint(x:rect.minX,y:rect.maxY-r),control:CGPoint(x:rect.minX,y:rect.maxY))
        p.addLine(to:CGPoint(x:rect.minX,y:rect.maxY-a))
        return p
    }
}

struct PixelProfileQRCodeView:View{
    @EnvironmentObject private var model:PixelStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.pixelAccent) private var pixelGreen
    @AppStorage("pixel.demo.avatar") private var avatarIndex=0
    @State private var scan=false
    var allowsScan=true
    private var contact:PixelQRContact {PixelQRContact.local(profile:model.profile)}
    var body:some View{
        VStack(spacing:0){
            AccountHeader(title:"Meu QR code",left:.close,leftLabel:"Fechar",action:{dismiss()}){EmptyView()}.padding(.top,15)
            ScrollView{
                VStack(spacing:20){
                    VStack(spacing:9){
                        Avatar(initials:pixelProfileInitials(model.profile.name),color:avatarIndex%5,size:70,photoJPEG:model.profile.photoJPEG)
                        Text(model.profile.name).font(.headline).foregroundStyle(.black).multilineTextAlignment(.center)
                        if let payload=contact.encoded,let image=Self.qrImage(payload){
                            Image(uiImage:image).interpolation(.none).resizable().scaledToFit()
                                .frame(maxWidth:210,maxHeight:210).padding(12).background(.white)
                                .accessibilityLabel("Código QR do perfil Pixel")
                        }else{
                            Text("Não foi possível gerar o código.").font(.subheadline).foregroundStyle(.black)
                        }
                    }.padding(24).frame(maxWidth:300).background(.white,in:RoundedRectangle(cornerRadius:24))
                    Text("Quem escanear este código poderá adicionar seu nome e nome de usuário como contato local. Nenhuma conta é verificada e nenhum dispositivo é vinculado.")
                        .font(.subheadline).foregroundStyle(pixelMuted).multilineTextAlignment(.center).padding(.horizontal,14)
                    if allowsScan {
                        AccountPrimaryButton(title:"Escanear código",icon:.qr){scan=true}
                    }
                }.padding(16).padding(.top,20)
            }.scrollIndicators(.hidden)
        }.background(accountSheetBackground.ignoresSafeArea())
            .presentationDetents([.large]).presentationDragIndicator(.hidden).presentationCornerRadius(38)
            .fullScreenCover(isPresented:$scan){PixelQRScanner()}
    }
    private static func qrImage(_ payload:String)->UIImage?{
        let filter=CIFilter.qrCodeGenerator()
        filter.message=Data(payload.utf8)
        filter.correctionLevel="M"
        guard let output=filter.outputImage else{return nil}
        let scale=CGAffineTransform(scaleX:8,y:8)
        let scaled=output.transformed(by:scale)
        guard let cg=CIContext(options:[.useSoftwareRenderer:false]).createCGImage(scaled,from:scaled.extent) else{return nil}
        return UIImage(cgImage:cg)
    }
}
