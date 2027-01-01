import SwiftUI
import UIKit
import ObjectiveC

/// Install the actual UIKit interactive pop recognizer on the navigation
/// controller that SwiftUI owns. Custom glass back buttons hide the standard
/// navigation bar, which can otherwise disable its native edge gesture.
@MainActor struct PixelNavigationStack<Content:View>:View {
    private let content:Content
    init(@ViewBuilder content:()->Content){self.content=content()}
    var body:some View {
        NavigationStack{
            content.background(PixelNativeBackGestureBridge().frame(width:0,height:0))
        }
    }
}

@MainActor struct PixelNativeBackGestureBridge:UIViewControllerRepresentable {
    func makeUIViewController(context:Context)->Probe{Probe()}
    func updateUIViewController(_ controller:Probe,context:Context){controller.installAfterLayout()}

    @MainActor final class Probe:UIViewController {
        override func loadView(){
            let passive=UIView()
            passive.backgroundColor = .clear
            passive.isUserInteractionEnabled=false
            passive.accessibilityElementsHidden=true
            view=passive
        }
        override func viewDidAppear(_ animated:Bool){
            super.viewDidAppear(animated)
            install()
            installAfterLayout()
        }
        override func viewDidDisappear(_ animated:Bool){
            super.viewDidDisappear(animated)
            // UIKit/SwiftUI may update gesture availability during a push.
            // Reinstall its delegate after the transition, not during it.
            installAfterLayout()
        }
        override func didMove(toParent parent:UIViewController?){
            super.didMove(toParent:parent)
            installAfterLayout()
        }
        func installAfterLayout(){
            DispatchQueue.main.async{[weak self] in self?.install()}
        }
        private func install(){
            guard let nav=navigationController,nav.transitionCoordinator==nil,
                  let gesture=nav.interactivePopGestureRecognizer,
                  gesture.state == .possible else{return}
            PixelNativePopDelegate.install(on:nav,gesture:gesture)
        }
    }
}

@MainActor private final class PixelNativePopDelegate:NSObject,UIGestureRecognizerDelegate {
    private static var associationKey:UInt8=0
    private weak var navigation:UINavigationController?
    private weak var original:UIGestureRecognizerDelegate?

    private init(navigation:UINavigationController,original:UIGestureRecognizerDelegate?){
        self.navigation=navigation
        self.original=original
        super.init()
    }

    static func install(on navigation:UINavigationController,gesture:UIGestureRecognizer){
        let proxy:PixelNativePopDelegate
        if let stored=objc_getAssociatedObject(navigation,&associationKey) as? PixelNativePopDelegate{
            proxy=stored
            // Preserve a new system delegate if UIKit replaced it after a
            // transition. Never install a proxy pointing back to itself.
            if gesture.delegate !== proxy{proxy.original=gesture.delegate}
        }else{
            proxy=PixelNativePopDelegate(navigation:navigation,original:gesture.delegate)
            objc_setAssociatedObject(navigation,&associationKey,proxy,.OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        }
        if gesture.delegate !== proxy{gesture.delegate=proxy}
        if !gesture.isEnabled{gesture.isEnabled=true}
    }

    func gestureRecognizerShouldBegin(_ gestureRecognizer:UIGestureRecognizer)->Bool {
        guard let nav=navigation,gestureRecognizer===nav.interactivePopGestureRecognizer,
              nav.viewControllers.count>1,nav.topViewController != nil,
              nav.transitionCoordinator==nil,nav.viewIfLoaded?.window != nil,
              nav.presentedViewController==nil,nav.topViewController?.presentedViewController==nil else{return false}
        if let tab=nav.tabBarController,!PixelTabBarIntent.selected(nav:nav,tab:tab){return false}
        // A normal system navigation bar should keep its own permission
        // decision. Only bypass the hidden-bar veto for our custom headers.
        if !nav.isNavigationBarHidden{
            return original?.gestureRecognizerShouldBegin?(gestureRecognizer) ?? true
        }
        return true
    }

    func gestureRecognizer(_ gestureRecognizer:UIGestureRecognizer,shouldRecognizeSimultaneouslyWith otherGestureRecognizer:UIGestureRecognizer)->Bool {
        original?.gestureRecognizer?(gestureRecognizer,shouldRecognizeSimultaneouslyWith:otherGestureRecognizer) ?? false
    }
    func gestureRecognizer(_ gestureRecognizer:UIGestureRecognizer,shouldRequireFailureOf otherGestureRecognizer:UIGestureRecognizer)->Bool {
        original?.gestureRecognizer?(gestureRecognizer,shouldRequireFailureOf:otherGestureRecognizer) ?? false
    }
    func gestureRecognizer(_ gestureRecognizer:UIGestureRecognizer,shouldBeRequiredToFailBy otherGestureRecognizer:UIGestureRecognizer)->Bool {
        original?.gestureRecognizer?(gestureRecognizer,shouldBeRequiredToFailBy:otherGestureRecognizer) ?? false
    }
}
