import SwiftUI
import UIKit
import CoreMotion

/// Detects a deliberate series of alternating acceleration peaks. Direction
/// is compared in 3D instead of requiring one exact dominant axis, since the
/// iPhone often rotates a little as it is shaken. No motion history is stored.
struct PixelShakeDetector {
    private var previous:(Double,Double,Double)?
    private var count=0
    private var start:TimeInterval=0
    private var lastPeak:TimeInterval=0
    private var lastTrigger:TimeInterval = -.infinity
    private let threshold=0.72
    private let span:TimeInterval=1.20

    mutating func consume(x:Double,y:Double,z:Double,time:TimeInterval)->Bool {
        guard time.isFinite,x.isFinite,y.isFinite,z.isFinite,time-lastTrigger>=2 else{return false}
        let magnitude=sqrt(x*x+y*y+z*z)
        guard magnitude.isFinite,magnitude>=threshold else{return false}
        let current=(x/magnitude,y/magnitude,z/magnitude)
        if count==0 || time-start>span || time<lastPeak || previous==nil {
            previous=current;count=1;start=time;lastPeak=time
            return false
        }
        guard let previous,time-lastPeak>=0.06 else{return false}
        let dot=current.0*previous.0+current.1*previous.1+current.2*previous.2
        guard dot<=(-0.25) else{return false}
        count+=1;self.previous=current;lastPeak=time
        guard count>=3 else{return false}
        count=0;self.previous=nil;lastTrigger=time
        return true
    }
}

@MainActor final class PixelShakeFeedbackController:ObservableObject {
    private let manager=CMMotionManager()
    private var detector=PixelShakeDetector()
    private var generation=UUID()
    private var onShake:(()->Void)?
    private weak var nativeResponder:PixelNativeShakeView?
    private weak var nativeCandidate:PixelNativeShakeView?
    func registerCandidate(_ responder:PixelNativeShakeView){nativeCandidate=responder}
    func releaseCandidate(_ responder:PixelNativeShakeView){if nativeCandidate === responder{nativeCandidate=nil}}
    var listening:Bool{onShake != nil && !voiceBusy}
    private var nativeActive:Bool{nativeResponder?.isFirstResponder == true}

    func registerNativeResponder(_ responder:PixelNativeShakeView){
        nativeResponder=responder
        // Native UIKit events work without our own continuous motion stream.
        stopSensors()
        sensorProblem=false
    }
    func nativeResponderDidResign(_ responder:PixelNativeShakeView){
        guard nativeResponder === responder else{return}
        nativeResponder=nil
        if listening && UIApplication.shared.applicationState == .active{startSensorsIfNeeded()}
    }
    func receiveNativeShake(from responder:PixelNativeShakeView){
        guard listening,responder.isFirstResponder,responder.window?.isKeyWindow == true else{return}
        registerNativeResponder(responder)
        onShake?()
    }
    private var gravity:(Double,Double,Double)?
    private var receivedSample=false
    private var forms=Set<UUID>()
    private var textEditors=Set<UUID>()
    @Published private(set) var textEditorVisible=false
    func setTextEditorVisible(_ token:UUID,visible:Bool){
        if visible{textEditors.insert(token)}else{textEditors.remove(token)}
        let next = !textEditors.isEmpty
        guard textEditorVisible != next else{return}
        textEditorVisible=next
        // The bridge must not contend for focus when the form is opening.
        // CoreMotion remains available through nativeResponderDidResign.
        if next,let nativeResponder,nativeResponder.isFirstResponder{nativeResponder.resignFirstResponder()}
    }
    private var voiceDrafts=Set<UUID>()
    @Published private(set) var feedbackVisible=false
    @Published private(set) var voiceBusy=false
    @Published private(set) var feedbackSignal=UUID()
    @Published private(set) var sensorProblem=false
    var available:Bool{manager.isDeviceMotionAvailable || manager.isAccelerometerAvailable}

    func setFeedbackVisible(_ token:UUID,visible:Bool){
        if visible{forms.insert(token)}else{forms.remove(token)}
        let next = !forms.isEmpty
        if feedbackVisible != next{feedbackVisible=next}
        // An open form must not disable the very sensor the user is testing.
        // The host signals the existing form instead of opening a second copy.
    }
    func confirmExistingFeedback(){feedbackSignal=UUID()}
    func setVoiceBusy(_ token:UUID,busy:Bool){
        if busy{voiceDrafts.insert(token)}else{voiceDrafts.remove(token)}
        let next = !voiceDrafts.isEmpty
        if voiceBusy != next{voiceBusy=next}
        if next{stop()}
    }

    func start(_ handler:@escaping()->Void){
        guard !voiceBusy else{return}
        onShake=handler
        // The bridge may have been constructed before the host appeared.
        nativeCandidate?.refresh()
        // Prefer UIKit's native event; use CoreMotion only when native focus
        // is unavailable (for example, while a text field owns focus).
        startSensorsIfNeeded()
    }
    private func startSensorsIfNeeded(){
        guard listening,UIApplication.shared.applicationState == .active else{return}
        if nativeActive{stopSensors();return}
        guard available else{return}
        guard !manager.isDeviceMotionActive,!manager.isAccelerometerActive else{return}
        sensorProblem=false
        detector=PixelShakeDetector();gravity=nil;receivedSample=false
        if manager.isDeviceMotionAvailable{
            let token=UUID();generation=token
            manager.deviceMotionUpdateInterval=1.0/25.0
            manager.startDeviceMotionUpdates(to:.main){[weak self] motion,error in
                let sample=motion.map{($0.userAcceleration.x,$0.userAcceleration.y,$0.userAcceleration.z,$0.timestamp)}
                Task{@MainActor [weak self] in
                    guard let self,self.generation==token else{return}
                    if error != nil{self.startAccelerometerFallback();return}
                    guard let sample else{return}
                    self.receivedSample=true
                    self.consume(sample)
                }
            }
            // Some devices may report capability but never deliver samples.
            // An opt-in watchdog advances to the fallback rather than silently
            // leaving an apparently active but unusable motion stream.
            Task{@MainActor [weak self] in
                try? await Task.sleep(for:.seconds(2))
                guard let self,self.generation==token,!self.receivedSample else{return}
                self.startAccelerometerFallback()
            }
        }else{startAccelerometerFallback()}
    }

    private func startAccelerometerFallback(){
        manager.stopDeviceMotionUpdates()
        guard listening,!nativeActive,UIApplication.shared.applicationState == .active else{stopSensors();return}
        guard manager.isAccelerometerAvailable else{
            stopSensors();sensorProblem = !nativeActive;return
        }
        let token=UUID();generation=token
        gravity=nil;detector=PixelShakeDetector();receivedSample=false
        manager.accelerometerUpdateInterval=1.0/25.0
        manager.startAccelerometerUpdates(to:.main){[weak self] reading,error in
            let sample=reading.map{($0.acceleration.x,$0.acceleration.y,$0.acceleration.z,$0.timestamp)}
            Task{@MainActor [weak self] in
                guard let self,self.generation==token else{return}
                if error != nil{self.stopSensors();self.sensorProblem = !self.nativeActive;return}
                guard let sample,sample.0.isFinite,sample.1.isFinite,sample.2.isFinite else{return}
                self.receivedSample=true
                if let old=self.gravity{
                    // Low-pass estimate of gravity, subtract it to recover
                    // the transient shake without counting slow tilting.
                    let filtered=(old.0*0.90+sample.0*0.10,old.1*0.90+sample.1*0.10,old.2*0.90+sample.2*0.10)
                    self.gravity=filtered
                    self.consume((sample.0-filtered.0,sample.1-filtered.1,sample.2-filtered.2,sample.3))
                }else{self.gravity=(sample.0,sample.1,sample.2)}
            }
        }
        Task{@MainActor [weak self] in
            try? await Task.sleep(for:.seconds(2))
            guard let self,self.generation==token,!self.receivedSample else{return}
            self.stopSensors();self.sensorProblem = !self.nativeActive
        }
    }
    private func consume(_ sample:(Double,Double,Double,TimeInterval)){
        // Prefer the system's own shake recognition whenever our bridge owns
        // the responder. Do not run a second, differently tuned detector then.
        guard !nativeActive else{return}
        if detector.consume(x:sample.0,y:sample.1,z:sample.2,time:sample.3){onShake?()}
    }
    func stop(){
        onShake=nil
        if let nativeResponder,nativeResponder.isFirstResponder{nativeResponder.resignFirstResponder()}
        nativeResponder=nil
        stopSensors()
    }
    private func stopSensors(){
        generation=UUID()
        manager.stopDeviceMotionUpdates()
        manager.stopAccelerometerUpdates()
        detector=PixelShakeDetector();gravity=nil;receivedSample=false
    }
}

/// Receives UIKit's actual shake event instead of inventing a sensitivity
/// threshold. Never takes focus from text editing or another first responder.
struct PixelNativeShakeBridge:UIViewRepresentable{
    let controller:PixelShakeFeedbackController
    let enabled:Bool
    func makeUIView(context:Context)->PixelNativeShakeView{
        PixelNativeShakeView(frame:.zero)
    }
    func updateUIView(_ view:PixelNativeShakeView,context:Context){
        view.configure(controller:controller,enabled:enabled)
    }
    static func dismantleUIView(_ view:PixelNativeShakeView,coordinator:()){
        view.configure(controller:nil,enabled:false)
    }
}

@MainActor final class PixelNativeShakeView:UIView{
    private weak var controller:PixelShakeFeedbackController?
    private var enabled=false
    private var retry:Timer?
    override var canBecomeFirstResponder:Bool{enabled && controller?.listening == true}

    func configure(controller:PixelShakeFeedbackController?,enabled:Bool){
        let oldController=self.controller
        if oldController !== controller{
            if isFirstResponder{_ = resignFirstResponder()}
            oldController?.nativeResponderDidResign(self)
            oldController?.releaseCandidate(self)
        }
        self.controller=controller
        self.enabled=enabled
        if enabled{controller?.registerCandidate(self)}
        else{controller?.releaseCandidate(self)}
        refresh()
    }
    override func resignFirstResponder()->Bool{
        let wasFirst=isFirstResponder
        let result=super.resignFirstResponder()
        if wasFirst && !isFirstResponder{
            controller?.nativeResponderDidResign(self)
            scheduleRetryIfNeeded()
        }
        return result
    }
    override func didMoveToWindow(){
        super.didMoveToWindow()
        refresh()
    }
    fileprivate func refresh(){
        guard enabled,window != nil else{
            retry?.invalidate();retry=nil
            if isFirstResponder{resignFirstResponder()}
            controller?.nativeResponderDidResign(self)
            return
        }
        attempt()
        scheduleRetryIfNeeded()
    }
    private func scheduleRetryIfNeeded(){
        // A native first responder needs no polling. Retry only when focus
        // is occupied, and allow the OS to coalesce the remaining wakeups.
        guard enabled,window != nil,controller?.listening == true,!isFirstResponder else{
            retry?.invalidate();retry=nil;return
        }
        if retry==nil{
            let timer=Timer.scheduledTimer(withTimeInterval:0.5,repeats:true){[weak self] _ in
                Task{@MainActor [weak self] in self?.attempt()}
            }
            timer.tolerance=0.15
            retry=timer
        }
    }
    private func attempt(){
        guard enabled,let controller,controller.listening,!controller.textEditorVisible,
              UIApplication.shared.applicationState == .active,let window else{
            if isFirstResponder{resignFirstResponder()}
            retry?.invalidate();retry=nil
            return
        }
        guard window.isKeyWindow,window.windowScene?.activationState == .foregroundActive else{
            if isFirstResponder{resignFirstResponder()}
            return
        }
        if isFirstResponder{retry?.invalidate();retry=nil;return}
        // Checking the full window keeps typing, text selection, native
        // controls and modal responders from losing their focus.
        guard !window.isFirstResponder,
              !hasResponder(in:window),
              window.rootViewController.map({!hasControllerResponder($0)}) ?? false else{return}
        if becomeFirstResponder(){
            controller.registerNativeResponder(self)
            retry?.invalidate();retry=nil
        }
    }
    private func hasResponder(in view:UIView)->Bool{
        view.isFirstResponder || view.subviews.contains{hasResponder(in:$0)}
    }
    private func hasControllerResponder(_ vc:UIViewController)->Bool{
        if vc.isFirstResponder{return true}
        if let presented=vc.presentedViewController,hasControllerResponder(presented){return true}
        return vc.children.contains{hasControllerResponder($0)}
    }
    override func motionEnded(_ motion:UIEvent.EventSubtype,with event:UIEvent?){
        if motion == .motionShake,enabled,controller?.listening == true{
            controller?.receiveNativeShake(from:self)
        }else{super.motionEnded(motion,with:event)}
    }
}

/// User opt-in and foreground/lock constraints apply to both sensors. The
/// existing feedback screen can acknowledge the gesture without being replaced.
struct PixelShakeFeedbackHost<Content:View>:View{
    @EnvironmentObject private var controller:PixelShakeFeedbackController
    @EnvironmentObject private var appLock:PixelAppLockController
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("pixel.feedback.shakePreference") private var enabled=false
    @State private var showFeedback=false
    @State private var lastOpenedAt:TimeInterval = -.infinity
    let content:Content
    init(@ViewBuilder content:()->Content){self.content=content()}

    private var canListen:Bool{
        enabled && scenePhase == .active && !appLock.locked && !appLock.authenticating && !controller.voiceBusy
    }
    var body:some View{
        content
            .background{
                PixelNativeShakeBridge(controller:controller,enabled:canListen && !controller.feedbackVisible && !controller.textEditorVisible)
                    .frame(width:1,height:1)
                    .accessibilityHidden(true)
                    .allowsHitTesting(false)
            }
            .onAppear{refresh()}
            .onChange(of:canListen){_,_ in refresh()}
            .onChange(of:enabled){_,_ in refresh()}
            .onDisappear{controller.stop()}
            .onReceive(NotificationCenter.default.publisher(for:UIApplication.willResignActiveNotification)){_ in controller.stop()}
            .onReceive(NotificationCenter.default.publisher(for:UIApplication.didBecomeActiveNotification)){_ in refresh()}
            .sheet(isPresented:$showFeedback,onDismiss:{refresh()}){
                PixelFeedbackView()
                    .presentationDetents([.large])
                    .presentationDragIndicator(.hidden)
                    .presentationCornerRadius(35)
                    .interactiveDismissDisabled(true)
            }
    }
    private func refresh(){
        if canListen{controller.start{openIfSafe()}}
        else{controller.stop()}
    }
    private func openIfSafe(){
        guard canListen,UIApplication.shared.applicationState == .active,
              ProcessInfo.processInfo.systemUptime-lastOpenedAt>=2 else{return}
        // A form opened from Conta or from a previous shake stays intact.
        // A gentle confirmation proves the sensor worked without send/dismiss.
        if controller.feedbackVisible{
            lastOpenedAt=ProcessInfo.processInfo.systemUptime
            controller.confirmExistingFeedback()
            return
        }
        // Never interrupt a system permission, camera, sheet, Face ID or a
        // navigation transition. No event is queued to open at a later time.
        guard !showFeedback,
              let window=UIApplication.shared.connectedScenes.compactMap({$0 as? UIWindowScene})
                .filter({$0.activationState == .foregroundActive}).flatMap(\.windows)
                .first(where:{$0.isKeyWindow}),
              let root=window.rootViewController,!hasBlockingPresentation(root) else{return}
        lastOpenedAt=ProcessInfo.processInfo.systemUptime
        UIImpactFeedbackGenerator(style:.light).impactOccurred()
        showFeedback=true
    }
    private func hasBlockingPresentation(_ controller:UIViewController)->Bool{
        if controller.presentedViewController != nil || controller.isBeingPresented || controller.isBeingDismissed ||
            controller.transitionCoordinator?.isAnimated == true{return true}
        return controller.children.contains{child in
            child.viewIfLoaded?.window != nil && hasBlockingPresentation(child)
        }
    }
}


// Scoped to text editors that must acquire keyboard focus after presentation.
// It does not disable the user's shake preference or consume editing taps.
struct PixelTextEditorFocusScope:ViewModifier{
    @EnvironmentObject private var controller:PixelShakeFeedbackController
    @State private var token=UUID()
    func body(content:Content)->some View{
        content
            .onAppear{controller.setTextEditorVisible(token,visible:true)}
            .onDisappear{controller.setTextEditorVisible(token,visible:false)}
    }
}
