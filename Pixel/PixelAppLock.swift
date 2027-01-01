import SwiftUI
import UIKit
import LocalAuthentication

// The app lock protects the interface on this device. It does not encrypt the
// local database, replace iOS data protection, or secure a remote account.
enum PixelAppLockDelay:String,CaseIterable{
    case immediate="Imediatamente"
    case minute="Após 1 minuto"
    case quarterHour="Após 15 minutos"
    case hour="Após 1 hora"
    var seconds:TimeInterval{
        switch self{
        case .immediate:return 0
        case .minute:return 60
        case .quarterHour:return 900
        case .hour:return 3600
        }
    }
    func elapsed(since start:TimeInterval,now:TimeInterval)->Bool{
        now<start || now-start>=seconds
    }
}

@MainActor final class PixelAppLockController:ObservableObject{
    // The earlier demo switch is deliberately NOT migrated into an enabled
    // real lock. Enabling requires a fresh, successful device authentication.
    private static let enabledKey="pixel.privacy.appLockEnabled.v1"
    private static let delayKey="pixel.privacy.faceIDDelay"
    @Published private(set) var enabled:Bool
    @Published private(set) var delay:PixelAppLockDelay
    @Published private(set) var locked:Bool
    @Published private(set) var authenticating=false
    @Published private(set) var errorMessage:String?
    private var backgroundAt:TimeInterval?
    private var attemptedAutomatically=false
    private var autoTask:Task<Void,Never>?
    private var context:LAContext?
    private var operation:UUID?
    private var windows:[String:ShieldWindow]=[:]
    private struct ShieldWindow{
        let window:UIWindow
        weak var previousKey:UIWindow?
        var interactive:Bool
    }

    init(){
        let defaults=UserDefaults.standard
        let enabled=defaults.bool(forKey:Self.enabledKey)
        self.enabled=enabled
        self.locked=enabled // Every cold launch is locked regardless of delay.
        self.delay=PixelAppLockDelay(rawValue:defaults.string(forKey:Self.delayKey) ?? "") ?? .immediate
    }

    var biometricName:String{
        let probe=LAContext()
        var error:NSError?
        _=probe.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics,error:&error)
        return probe.biometryType == .touchID ? "Touch ID":"Face ID"
    }

    func chooseDelay(_ value:PixelAppLockDelay){
        guard enabled,!locked,!authenticating else{return}
        delay=value
        UserDefaults.standard.set(value.rawValue,forKey:Self.delayKey)
    }

    func changeEnabled(_ value:Bool){
        guard value != enabled,!locked,!authenticating else{return}
        errorMessage=nil
        if value{
            let probe=LAContext()
            var error:NSError?
            guard probe.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics,error:&error) else{
                errorMessage="Configure o \(biometricName) e o código do iPhone nos Ajustes antes de ativar o bloqueio."
                return
            }
        }
        authenticate(reason:value ? "Ativar o bloqueio do Pixel":"Desativar o bloqueio do Pixel"){[weak self] in
            guard let self else{return}
            self.enabled=value
            self.locked=false
            self.backgroundAt=nil
            self.attemptedAutomatically=false
            UserDefaults.standard.set(value,forKey:Self.enabledKey)
            self.refreshWindows()
        }
    }

    func clearError(){errorMessage=nil}

    func unlock(){
        guard enabled,locked,!authenticating,
              UIApplication.shared.connectedScenes.contains(where:{$0.activationState == .foregroundActive}) else{return}
        autoTask?.cancel();autoTask=nil
        attemptedAutomatically=true
        errorMessage=nil
        authenticate(reason:"Desbloquear o Pixel"){[weak self] in
            guard let self else{return}
            self.locked=false
            self.backgroundAt=nil
            self.refreshWindows()
        }
    }

    private func authenticate(reason:String,onSuccess:@escaping @MainActor ()->Void){
        let auth=LAContext()
        auth.localizedCancelTitle="Cancelar"
        // The system owns the biometric/passcode UI; no PIN or biometric data
        // is collected by Pixel. A fresh context is used for every attempt.
        var failure:NSError?
        guard auth.canEvaluatePolicy(.deviceOwnerAuthentication,error:&failure) else{
            errorMessage="Não foi possível usar a autenticação do iPhone. Confira o código e o \(biometricName) nos Ajustes."
            return
        }
        let identifier=UUID()
        operation=identifier
        context=auth
        authenticating=true
        Task{[weak self] in
            do{
                let success=try await auth.evaluatePolicy(.deviceOwnerAuthentication,localizedReason:reason)
                guard let self,self.operation==identifier else{return}
                self.operation=nil;self.context=nil;self.authenticating=false
                if success{onSuccess()}
                else{self.errorMessage="Não foi possível autenticar. Tente novamente."}
            }catch{
                guard let self,self.operation==identifier else{return}
                self.operation=nil;self.context=nil;self.authenticating=false
                // Cancellation never changes the preference or grants access.
                let code=(error as NSError).code
                if code != LAError.Code.userCancel.rawValue && code != LAError.Code.systemCancel.rawValue && code != LAError.Code.appCancel.rawValue{
                    self.errorMessage="A autenticação não foi concluída. Tente novamente ou use o código do dispositivo quando oferecido pelo iPhone."
                }
            }
        }
    }

    private func cancelAuthentication(){
        operation=nil
        context?.invalidate()
        context=nil
        authenticating=false
    }

    // Inactive covers protect the app-switcher snapshot immediately. A
    // transient inactive state (Face ID, system alerts, Control Center) does
    // not itself start the configured background interval.
    func willDeactivate(_ scene:UIWindowScene){
        if enabled{showShield(in:scene,interactive:false)}
    }
    func didEnterBackground(_ scene:UIWindowScene){
        if authenticating{cancelAuthentication()}
        guard enabled else{return}
        if backgroundAt==nil{backgroundAt=ProcessInfo.processInfo.systemUptime}
        autoTask?.cancel();autoTask=nil
        attemptedAutomatically=false
        if delay == .immediate{locked=true}
        showShield(in:scene,interactive:false)
    }
    func willEnterForeground(_ scene:UIWindowScene){
        guard enabled else{return}
        checkElapsed()
        showShield(in:scene,interactive:false)
    }
    func didActivate(_ scene:UIWindowScene){
        guard enabled else{hideShield(in:scene);return}
        checkElapsed()
        backgroundAt=nil
        if locked{showShield(in:scene,interactive:true);attemptAutomaticUnlock()}
        else{hideShield(in:scene)}
    }
    func didDisconnect(_ scene:UIWindowScene){
        hideShield(in:scene)
    }
    private func checkElapsed(){
        if let start=backgroundAt,delay.elapsed(since:start,now:ProcessInfo.processInfo.systemUptime){locked=true}
    }
    func refreshWindows(){
        let scenes=UIApplication.shared.connectedScenes.compactMap{$0 as? UIWindowScene}
        for scene in scenes{
            if !enabled{hideShield(in:scene)}
            else if scene.activationState == .foregroundActive{
                if locked{showShield(in:scene,interactive:true);attemptAutomaticUnlock()}
                else{hideShield(in:scene)}
            }else if scene.activationState != .unattached{showShield(in:scene,interactive:false)}
        }
    }
    private func attemptAutomaticUnlock(){
        guard !attemptedAutomatically,locked,!authenticating else{return}
        attemptedAutomatically=true
        autoTask=Task{[weak self] in
            do{try await Task.sleep(nanoseconds:300_000_000)}catch{return}
            guard !Task.isCancelled else{return}
            self?.unlock()
        }
    }

    // A distinct scene-owned window is necessary: an overlay on RootView
    // alone would sit behind a presented sheet, fullScreenCover or camera.
    // Only the shield becomes key when interactive; restore the prior key
    // window after unlocking, preserving the actual navigation/modal state.
    private func showShield(in scene:UIWindowScene,interactive:Bool){
        let key=scene.session.persistentIdentifier
        if var entry=windows[key]{
            if entry.interactive != interactive{
                entry.interactive=interactive
                (entry.window.rootViewController as? UIHostingController<PixelAppLockScreen>)?.rootView=PixelAppLockScreen(controller:self,interactive:interactive)
                windows[key]=entry
            }
            if interactive,!entry.window.isKeyWindow{entry.previousKey?.endEditing(true);entry.window.makeKey()}
            return
        }
        let prior=scene.windows.first(where:{$0.isKeyWindow})
        let shield=UIWindow(windowScene:scene)
        shield.windowLevel=UIWindow.Level.alert+1
        shield.backgroundColor = .black
        let host=UIHostingController(rootView:PixelAppLockScreen(controller:self,interactive:interactive))
        host.view.backgroundColor = .black
        host.view.accessibilityViewIsModal=true
        shield.rootViewController=host
        windows[key]=ShieldWindow(window:shield,previousKey:prior,interactive:interactive)
        shield.isHidden=false
        if interactive{prior?.endEditing(true);shield.makeKey()}
    }
    private func hideShield(in scene:UIWindowScene){
        guard let entry=windows.removeValue(forKey:scene.session.persistentIdentifier) else{return}
        let wasKey=entry.window.isKeyWindow
        entry.window.isHidden=true
        if wasKey{
            if let old=entry.previousKey,!old.isHidden{old.makeKey()}
            else{scene.windows.first(where:{$0 !== entry.window && !$0.isHidden && $0.windowLevel == .normal})?.makeKey()}
        }
        entry.window.rootViewController=nil
    }
}

struct PixelAppLockScreen:View{
    @ObservedObject var controller:PixelAppLockController
    let interactive:Bool
    var body:some View{
        ZStack{
            Color.black.ignoresSafeArea()
            VStack(spacing:20){
                Image(systemName:interactive ? "faceid":"lock.shield.fill")
                    .font(.system(size:62,weight:.light)).foregroundStyle(.white)
                    .accessibilityHidden(true)
                Text(interactive ? "Pixel bloqueado":"Pixel").font(.title2.bold()).foregroundStyle(.white)
                if interactive{
                    Text("Use o \(controller.biometricName) ou o código do iPhone para continuar.")
                        .font(.body).foregroundStyle(.gray).multilineTextAlignment(.center)
                    if let error=controller.errorMessage{
                        Text(error).font(.footnote).foregroundStyle(.gray).multilineTextAlignment(.center)
                    }
                    Button{controller.unlock()}label:{
                        Group{
                            if controller.authenticating{ProgressView().tint(.black)}
                            else{Text("Desbloquear").font(.headline)}
                        }.frame(maxWidth:.infinity).frame(height:50)
                            .foregroundStyle(.black).background(Color(red:0.12,green:0.76,blue:0.35),in:Capsule())
                    }.buttonStyle(.plain).disabled(controller.authenticating)
                        .accessibilityLabel("Desbloquear Pixel")
                }
            }.padding(36).frame(maxWidth:440)
        }.preferredColorScheme(.dark)
    }
}

// Listen to UIKit scene notifications as well as making an initial refresh.
// They arrive early enough to shield the snapshot, even with a sheet open.
struct PixelAppLockHost<Content:View>:View{
    @EnvironmentObject private var appLock:PixelAppLockController
    let content:Content
    init(@ViewBuilder content:()->Content){self.content=content()}
    var body:some View{
        ZStack{
            content.opacity(appLock.locked ? 0:1)
                .disabled(appLock.locked).accessibilityHidden(appLock.locked)
            if appLock.locked{PixelAppLockScreen(controller:appLock,interactive:true)}
        }
        .onAppear{appLock.refreshWindows()}
        .onReceive(NotificationCenter.default.publisher(for:UIScene.willDeactivateNotification)){if let scene=$0.object as? UIWindowScene{appLock.willDeactivate(scene)}}
        .onReceive(NotificationCenter.default.publisher(for:UIScene.didEnterBackgroundNotification)){if let scene=$0.object as? UIWindowScene{appLock.didEnterBackground(scene)}}
        .onReceive(NotificationCenter.default.publisher(for:UIScene.willEnterForegroundNotification)){if let scene=$0.object as? UIWindowScene{appLock.willEnterForeground(scene)}}
        .onReceive(NotificationCenter.default.publisher(for:UIScene.didActivateNotification)){if let scene=$0.object as? UIWindowScene{appLock.didActivate(scene)}}
        .onReceive(NotificationCenter.default.publisher(for:UIScene.didDisconnectNotification)){if let scene=$0.object as? UIWindowScene{appLock.didDisconnect(scene)}}
    }
}
