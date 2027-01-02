import SwiftUI
import UIKit

// A button can explicitly request native tab-bar hiding *before* assigning a
// navigation destination. The relay is tied to its selected root controller;
// it never changes the bar for another tab, a modal or a nested stack.
@MainActor final class PixelTabBarIntent:ObservableObject{
    weak var anchor:UIViewController?

    static func contains(_ child:UIViewController,in ancestor:UIViewController)->Bool{
        var current:UIViewController?=child
        while let controller=current{
            if controller === ancestor{return true}
            current=controller.parent
        }
        return false
    }
    static func selected(nav:UINavigationController,tab:UITabBarController)->Bool{
        guard let selected=tab.selectedViewController else{return false}
        return contains(nav,in:selected) || contains(selected,in:nav)
    }
    @available(iOS 18.0,*)
    static func setHidden(_ hidden:Bool,tab:UITabBarController){
        guard !PixelTabBarReturn.ownsBar(in:tab) else{return}
        UIView.performWithoutAnimation{
            tab.tabBar.layer.removeAnimation(forKey:"opacity")
            tab.tabBar.alpha=1
            tab.setTabBarHidden(hidden,animated:false)
        }
    }
    func hideBeforeNavigation(){setAtRoot(hidden:true)}
    func showRoot(){setAtRoot(hidden:false)}
    private func setAtRoot(hidden:Bool){
        guard #available(iOS 18.0,*),let anchor,
              let nav=anchor.navigationController,let root=nav.viewControllers.first,
              nav.topViewController === root,Self.contains(anchor,in:root),
              let tab=anchor.tabBarController,Self.selected(nav:nav,tab:tab) else{return}
        Self.setHidden(hidden,tab:tab)
    }
}

// One owner per native tab controller (including multiple windows). UIKit
// moves the two pages and supplies the list's parallax, timing and reversal.
// Only the existing tab bar changes opacity, outside the moving container.
@available(iOS 18.0,*)
@MainActor final class PixelTabBarReturn {
    private static let active = NSMapTable<UITabBarController,PixelTabBarReturn>.weakToStrongObjects()
    private weak var navigation: UINavigationController?
    private let id: UUID
    private let wasInteractive: Bool
    private let wasAccessibilityHidden: Bool
    private let eligible: () -> Bool
    private let didEnd: (Bool) -> Void
    private var queued = false

    private init(id: UUID, nav: UINavigationController, bar: UITabBar,
                 eligible: @escaping () -> Bool, didEnd: @escaping (Bool) -> Void) {
        self.id = id
        navigation = nav
        wasInteractive = bar.isUserInteractionEnabled
        wasAccessibilityHidden = bar.accessibilityElementsHidden
        self.eligible = eligible
        self.didEnd = didEnd
    }

    private func selected(in tab: UITabBarController) -> Bool {
        guard let navigation else { return false }
        return PixelTabBarIntent.selected(nav:navigation,tab:tab)
    }

    // Account's showRoot and destination/depth probes can run during layout.
    // They must not reset the opacity animation or hide the bar at finger-up.
    static func ownsBar(in tab: UITabBarController) -> Bool {
        guard let owner = active.object(forKey:tab) else { return false }
        if owner.selected(in:tab) { return true }
        owner.finish(tab:tab,cancelled:true)
        return false
    }

    static func begin(id: UUID, nav: UINavigationController, tab: UITabBarController,
                      coordinator: UIViewControllerTransitionCoordinator,
                      eligible: @escaping () -> Bool, didEnd: @escaping (Bool) -> Void) {
        active.object(forKey:tab)?.finish(tab:tab,cancelled:true)
        let bar = tab.tabBar
        let owner = PixelTabBarReturn(id:id,nav:nav,bar:bar,eligible:eligible,didEnd:didEnd)
        active.setObject(owner,forKey:tab)
        UIView.performWithoutAnimation {
            bar.isUserInteractionEnabled = false
            bar.accessibilityElementsHidden = true
            bar.alpha = 0
            tab.setTabBarHidden(false,animated:false)
            tab.view.layoutIfNeeded()
            bar.alpha = 0
        }
        // UIKit scrubs this animation in both directions, including the
        // noninteractive settling phase after the user releases the gesture.
        owner.queued = coordinator.animateAlongsideTransition(in:tab.view,animation:{ [weak tab,weak owner] _ in
            guard let tab,let owner,active.object(forKey:tab) === owner,owner.selected(in:tab) else { return }
            tab.tabBar.alpha = 1
        },completion:{ [weak tab,weak owner] context in
            guard let tab,let owner else { return }
            owner.finish(tab:tab,cancelled:context.isCancelled)
        })
    }

    // A rejected registration can still send completion. The first terminal
    // callback wins. Never settle a queued gesture from a lifecycle callback.
    static func reconcile(id: UUID, tab: UITabBarController, cancelled: Bool) {
        guard let owner = active.object(forKey:tab),owner.id == id,
              !owner.queued || !owner.selected(in:tab) else { return }
        owner.finish(tab:tab,cancelled:cancelled)
    }

    private func finish(tab: UITabBarController, cancelled: Bool) {
        guard Self.active.object(forKey:tab) === self else { return }
        let selected = selected(in:tab)
        let root = navigation?.viewControllers.first
        let atRoot = root != nil && navigation?.topViewController === root
        let reveal = selected && !cancelled && atRoot && eligible()
        let bar = tab.tabBar
        UIView.performWithoutAnimation {
            if selected { tab.setTabBarHidden(!reveal,animated:false) }
            // Restore alpha only after hiding a cancelled return. A switched
            // tab owns its own visibility and must not inherit a stale fade.
            if !selected { bar.layer.removeAnimation(forKey:"opacity") }
            bar.alpha = 1
            bar.isUserInteractionEnabled = wasInteractive
            bar.accessibilityElementsHidden = wasAccessibilityHidden
        }
        Self.active.removeObject(forKey:tab)
        didEnd(cancelled || !selected || !atRoot)
    }
}

// Every selected tab root uses the same native early-return relay as Conta.
// It uses the actual navigation transition (button or interactive pop), not
// route-binding timing. A cancelled pop restores the hidden state.
@MainActor struct PixelAccountTabBarAnchor:UIViewControllerRepresentable{
    let intent:PixelTabBarIntent
    let rootVisible:Bool
    let allowReturn:Bool
    @Binding var returning:Bool
    init(intent:PixelTabBarIntent,rootVisible:Bool,allowReturn:Bool,returning:Binding<Bool> = .constant(false)){
        self.intent=intent;self.rootVisible=rootVisible;self.allowReturn=allowReturn;_returning=returning
    }
    func makeUIViewController(context:Context)->Probe{
        let controller=Probe()
        controller.rootVisible=rootVisible;controller.allowReturn=allowReturn
        controller.returnState=$returning
        intent.anchor=controller
        return controller
    }
    func updateUIViewController(_ controller:Probe,context:Context){
        controller.rootVisible=rootVisible;controller.allowReturn=allowReturn
        controller.returnState=$returning
        intent.anchor=controller
        if rootVisible{controller.clearCompletedReturn()}
    }
    @MainActor final class Probe:UIViewController{
        var rootVisible=true
        var allowReturn=true
        var returnState:Binding<Bool>?
        private var returnID:UUID?
        private var returnGeneration=UUID()

        // Publish state outside UIKit/SwiftUI's current update transaction.
        private func publishReturn(_ value:Bool){
            let generation=UUID()
            returnGeneration=generation
            DispatchQueue.main.async{[weak self] in
                guard let self,self.returnGeneration==generation,
                      let state=self.returnState,state.wrappedValue != value else{return}
                var transaction=Transaction(animation:nil)
                transaction.disablesAnimations=true
                withTransaction(transaction){state.wrappedValue=value}
            }
        }
        func clearCompletedReturn(){
            if returnID==nil,returnState?.wrappedValue==true{publishReturn(false)}
        }
        override func loadView(){
            let passive=UIView()
            passive.backgroundColor = .clear
            passive.isUserInteractionEnabled=false
            passive.accessibilityElementsHidden=true
            view=passive
        }
        override func viewWillDisappear(_ animated:Bool){
            super.viewWillDisappear(animated)
            guard #available(iOS 18.0,*),returnID==nil,let nav=navigationController,
                  let root=nav.viewControllers.first,PixelTabBarIntent.contains(self,in:root),
                  let tab=tabBarController,PixelTabBarIntent.selected(nav:nav,tab:tab),
                  let transition=nav.transitionCoordinator,
                  transition.viewController(forKey:.from) === root,
                  let target=transition.viewController(forKey:.to),
                  target !== root,nav.viewControllers.contains(where:{$0===target}) else{return}
            publishReturn(false)
            PixelTabBarIntent.setHidden(true,tab:tab)
            _=transition.animate(alongsideTransition:nil,completion:{[weak self,weak nav,weak tab,weak root] ctx in
                guard ctx.isCancelled,let self,self.rootVisible,let nav,let tab,let root,
                      nav.topViewController === root,PixelTabBarIntent.selected(nav:nav,tab:tab) else{return}
                PixelTabBarIntent.setHidden(false,tab:tab)
            })
        }
        override func viewWillAppear(_ animated:Bool){
            super.viewWillAppear(animated)
            guard #available(iOS 18.0,*),returnID==nil,allowReturn,
                  let nav=navigationController,let root=nav.viewControllers.first,
                  PixelTabBarIntent.contains(self,in:root),
                  let tab=tabBarController,PixelTabBarIntent.selected(nav:nav,tab:tab),
                  let transition=nav.transitionCoordinator,
                  transition.viewController(forKey:.to) === root,
                  let source=transition.viewController(forKey:.from),source !== root else{return}
            let id=UUID()
            returnID=id
            publishReturn(true)
            PixelTabBarReturn.begin(id:id,nav:nav,tab:tab,coordinator:transition,
                eligible:{[weak self] in self?.allowReturn == true},
                didEnd:{[weak self] cancelled in
                    guard let self,self.returnID==id else{return}
                    self.returnID=nil
                    // The route binding may catch up after UIKit's completion.
                    if cancelled || self.rootVisible || !self.allowReturn{self.publishReturn(false)}
                })
        }
        override func viewDidDisappear(_ animated:Bool){
            super.viewDidDisappear(animated)
            if #available(iOS 18.0,*),let id=returnID,let tab=tabBarController{
                PixelTabBarReturn.reconcile(id:id,tab:tab,cancelled:true)
            }
        }
        override func viewDidAppear(_ animated:Bool){
            super.viewDidAppear(animated)
            if #available(iOS 18.0,*),let id=returnID,let tab=tabBarController{
                PixelTabBarReturn.reconcile(id:id,tab:tab,cancelled:false)
                return
            }
            guard #available(iOS 18.0,*),rootVisible,allowReturn,
                  let nav=navigationController,let root=nav.viewControllers.first,
                  nav.topViewController === root,PixelTabBarIntent.contains(self,in:root),
                  let tab=tabBarController,PixelTabBarIntent.selected(nav:nav,tab:tab) else{return}
            PixelTabBarIntent.setHidden(false,tab:tab)
        }
    }
}

// A nested destination can publish its own native visibility policy, not just
// its SwiftUI toolbar preference. Reconcile after layout only when this exact
// destination belongs to the selected navigation stack. A pop to the chat
// keeps the bar hidden; the existing root return handles showing it.
@MainActor struct PixelDestinationTabBarAnchor:UIViewControllerRepresentable {
    let hidden:Bool
    func makeUIViewController(context:Context)->Probe {
        let controller=Probe()
        controller.hidden=hidden
        return controller
    }
    func updateUIViewController(_ controller:Probe,context:Context) {
        controller.hidden=hidden
        controller.reconcileAfterLayout()
    }
    @MainActor final class Probe:UIViewController {
        var hidden=true
        override func loadView(){
            let passive=UIView()
            passive.backgroundColor = .clear
            passive.isUserInteractionEnabled=false
            passive.accessibilityElementsHidden=true
            view=passive
        }
        override func viewWillAppear(_ animated:Bool){
            super.viewWillAppear(animated)
            reconcile(allowTransitionTarget:true)
        }
        override func viewWillDisappear(_ animated:Bool){
            super.viewWillDisappear(animated)
            if let coordinator=navigationController?.transitionCoordinator {
                _=coordinator.animate(alongsideTransition:nil,completion:{[weak self] context in
                    if context.isCancelled{self?.reconcileAfterLayout()}
                })
            }
        }
        override func viewDidAppear(_ animated:Bool){
            super.viewDidAppear(animated)
            reconcile(allowTransitionTarget:false)
            reconcileAfterLayout()
        }
        func reconcileAfterLayout(){
            DispatchQueue.main.async{[weak self] in
                self?.reconcile(allowTransitionTarget:false)
            }
        }
        private func reconcile(allowTransitionTarget:Bool){
            guard #available(iOS 18.0,*),let nav=navigationController,
                  let tab=tabBarController,PixelTabBarIntent.selected(nav:nav,tab:tab) else{return}
            let topMatches=nav.topViewController.map{PixelTabBarIntent.contains(self,in:$0)} ?? false
            let target=nav.transitionCoordinator?.viewController(forKey:.to)
            let targetMatches=allowTransitionTarget && (target.map{PixelTabBarIntent.contains(self,in:$0)} ?? false)
            guard topMatches || targetMatches else{return}
            // During a pop, topViewController may still point to the old host.
            // Never re-hide a different destination which is taking over.
            if let target=nav.transitionCoordinator?.viewController(forKey:.to),
               !PixelTabBarIntent.contains(self,in:target){return}
            if tab.isTabBarHidden != hidden {
                PixelTabBarIntent.setHidden(hidden,tab:tab)
            }
        }
    }
}


/// The originating chat keeps this lease for the full lifetime of a nested
/// details route (group or location), not just while a pushed page is visible.
@MainActor final class PixelGroupNavigationTabScope:ObservableObject {
    private let owner=UUID()
    private weak var model:PixelStore?
    func setActive(_ active:Bool,model:PixelStore){
        self.model=model
        if model.mediaTabBarOwners.contains(owner) != active {
            model.setMediaScreenVisible(owner,active)
        }
    }
    deinit {
        let owner=owner
        let model=model
        Task{@MainActor [weak model] in
            if let model,model.mediaTabBarOwners.contains(owner){
                model.setMediaScreenVisible(owner,false)
            }
        }
    }
}

/// Each visible destination also asserts native visibility during transitions,
/// including an interactive pop. Parent route ownership bridges lifecycle gaps.
struct PixelGroupTabHidden:ViewModifier {
    func body(content:Content)->some View {
        content.modifier(PixelAccountTabHidden())
            .background(PixelDestinationTabBarAnchor(hidden:true).frame(width:0,height:0))
            .background(PixelNativeBackGestureBridge().frame(width:0,height:0))
    }
}

// Only the five TabView children use this wrapper. A modal NavigationStack
// never acquires the parent tab. Depth survives changes of the top child.
enum PixelTabPolicy {
    static func hideStack(selected:Bool, pushed:Bool, blocked:Bool, returning:Bool)->Bool {
        selected && (blocked || (pushed && !returning))
    }
}

@MainActor struct PixelTabStack<Content:View>:View {
    let selected:Bool
    let blocked:Bool
    let returning:Bool
    private let content:Content
    @State private var pushed=false

    init(selected:Bool,blocked:Bool=false,returning:Bool=false,@ViewBuilder content:()->Content){
        self.selected=selected
        self.blocked=blocked
        self.returning=returning
        self.content=content()
    }
    var body:some View {
        PixelNavigationStack {
            content.background(PixelRootDepthProbe(pushed:$pushed).frame(width:0,height:0))
        }
        .toolbar(PixelTabPolicy.hideStack(selected:selected,pushed:pushed,blocked:blocked,returning:returning)
                 ? .hidden : .automatic,for:.tabBar)
    }
}

@MainActor private struct PixelRootDepthProbe:UIViewControllerRepresentable {
    @Binding var pushed:Bool
    func makeUIViewController(context:Context)->Probe {
        let probe=Probe()
        probe.depth=$pushed
        return probe
    }
    func updateUIViewController(_ probe:Probe,context:Context){probe.depth=$pushed}

    @MainActor final class Probe:UIViewController {
        var depth:Binding<Bool>?
        private var pendingReturn:UUID?
        override func loadView(){
            view=UIView()
            view.isUserInteractionEnabled=false
            view.accessibilityElementsHidden=true
        }
        private func setDepth(_ away:Bool){
            guard let depth,depth.wrappedValue != away else{return}
            var transaction=Transaction(animation:nil)
            transaction.disablesAnimations=true
            withTransaction(transaction){depth.wrappedValue=away}
        }
        private func syncDepth(){
            guard pendingReturn==nil,let nav=navigationController,let root=nav.viewControllers.first,
                  PixelTabBarIntent.contains(self,in:root),let top=nav.topViewController else{return}
            let away=top !== root
            // pendingReturn protects the rollback. A rejected registration
            // can leave .to pointing at the root even after a cancelled pop.
            // At that point the actual stack is authoritative.
            setDepth(away)
            // Inactive stacks may update their own state, never the shared bar.
            if #available(iOS 18.0,*),away,let tab=tabBarController,
               PixelTabBarIntent.selected(nav:nav,tab:tab),!tab.isTabBarHidden,
               nav.transitionCoordinator?.viewController(forKey:.to) !== root {
                PixelTabBarIntent.setHidden(true,tab:tab)
            }
        }
        override func viewWillDisappear(_ animated:Bool){
            super.viewWillDisappear(animated)
            guard let nav=navigationController,let root=nav.viewControllers.first,
                  let transition=nav.transitionCoordinator,
                  transition.viewController(forKey:.from) === root,
                  let target=transition.viewController(forKey:.to),target !== root,
                  nav.viewControllers.contains(where:{$0 === target}) else{return}
            syncDepth()
            _=transition.animate(alongsideTransition:nil,completion:{[weak self] _ in
                self?.syncDepth()
            })
        }
        override func viewWillAppear(_ animated:Bool){
            super.viewWillAppear(animated)
            guard let nav=navigationController,let root=nav.viewControllers.first,
                  PixelTabBarIntent.contains(self,in:root),
                  let transition=nav.transitionCoordinator,
                  transition.viewController(forKey:.to) === root,
                  let source=transition.viewController(forKey:.from),source !== root else{return}
            let id=UUID()
            pendingReturn=id
            setDepth(false)
            // Keep the enclosing toolbar released through the entire rollback.
            let queued=transition.animate(alongsideTransition:nil,completion:{[weak self,weak nav,weak root] ctx in
                guard let self,self.pendingReturn==id else{return}
                self.pendingReturn=nil
                self.setDepth(ctx.isCancelled || nav?.topViewController !== root)
            })
            if !queued{pendingReturn=nil}
        }
        override func viewDidDisappear(_ animated:Bool){
            super.viewDidDisappear(animated)
            syncDepth()
        }
        override func viewDidAppear(_ animated:Bool){
            super.viewDidAppear(animated)
            syncDepth()
        }
    }
}
