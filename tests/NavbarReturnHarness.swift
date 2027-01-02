// UIKit stand-ins for exercising the production return owner on a Swift host.
// The test runner appends the real probes from the app, without SwiftUI imports.
import Foundation

#if !canImport(ObjectiveC)
final class NSMapTable<K: AnyObject,V: AnyObject> {
    private var items = [ObjectIdentifier: V]()
    static func weakToStrongObjects() -> NSMapTable { NSMapTable() }
    func object(forKey key: K) -> V? { items[ObjectIdentifier(key)] }
    func setObject(_ value: V, forKey key: K) { items[ObjectIdentifier(key)] = value }
    func removeObject(forKey key: K) { items[ObjectIdentifier(key)] = nil }
}
#endif

protocol ObservableObject {}
protocol UIViewControllerRepresentable { typealias Context = Void }
@propertyWrapper final class Binding<T> {
    var wrappedValue: T
    var projectedValue: Binding<T> { self }
    init(wrappedValue: T) { self.wrappedValue = wrappedValue }
    static func constant(_ value: T) -> Binding { Binding(wrappedValue:value) }
}
struct Transaction { var animation: Int?; var disablesAnimations = false }
func withTransaction(_ transaction: Transaction, _ action: () -> Void) { action() }
@MainActor final class PixelStore {
    var chatScreenVisible = true, chatTabReturnTransition = false
    var mediaTabBarHidden = false, archiveSelectionVisible = false
    var activeChatID: UUID? = UUID()
}
@MainActor class UIView {
    enum Color { case clear }
    var backgroundColor = Color.clear
    var isUserInteractionEnabled = true, accessibilityElementsHidden = false
    var alpha: Double = 1
    var layer: UIView { self }
    func removeAnimation(forKey key: String) {}
    func layoutIfNeeded() {}
    static func performWithoutAnimation(_ action: () -> Void) { action() }
}
typealias UITabBar = UIView
@MainActor class UIViewController: NSObject {
    var view = UIView()
    weak var navigationController: UINavigationController?
    weak var tabBarController: UITabBarController?
    weak var parent: UIViewController?
    func loadView() {}
    func viewWillAppear(_ animated: Bool) {}
    func viewWillDisappear(_ animated: Bool) {}
    func viewDidAppear(_ animated: Bool) {}
    func viewDidDisappear(_ animated: Bool) {}
}
@MainActor final class UINavigationController: UIViewController {
    var viewControllers = [UIViewController]()
    var topViewController: UIViewController? { viewControllers.last }
    var transitionCoordinator: UIViewControllerTransitionCoordinator?
}
@MainActor final class UITabBarController: UIViewController {
    var selectedViewController: UIViewController?
    let tabBar = UITabBar()
    var isTabBarHidden = true
    var writes = [Bool]()
    func setTabBarHidden(_ hidden: Bool, animated: Bool) {
        precondition(!animated)
        writes.append(hidden)
        isTabBarHidden = hidden
    }
}
@MainActor final class UIViewControllerTransitionCoordinator {
    enum Key { case from, to }
    typealias Callback = @MainActor (UIViewControllerTransitionCoordinator) -> Void
    let source = UIViewController()
    var target = UIViewController()
    var isCancelled = false, accept = true
    var animation: Callback?
    var completions = [Callback]()
    var container: UIView?
    func viewController(forKey key: Key) -> UIViewController? { key == .from ? source : target }
    func animateAlongsideTransition(in view: UIView, animation: Callback?, completion: @escaping Callback) -> Bool {
        container = view
        self.animation = animation
        completions.append(completion)
        return accept
    }
    func animate(alongsideTransition: Callback?, completion: @escaping Callback) -> Bool {
        completions.append(completion)
        return accept
    }
    func finish() { completions.forEach { $0(self) } }
}
@main @MainActor struct NavbarReturnTests {
    static func drain() async {
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }
    }
    static func main() async {
        for mode in ["pop","cancel","switch","blocked","fallback","fallbackCancel","nested","lateRoute",
                     "nonChat","disabled","nonChatCancel","blockedAtStart","inactive","stale"] {
            let nav = UINavigationController(), tab = UITabBarController()
            let c = UIViewControllerTransitionCoordinator(), root = UIViewController()
            let model = PixelStore(), chatID = model.activeChatID
            let chat = PixelNavbarTransition.Probe(), other = PixelAccountTabBarAnchor.Probe()
            let depth = PixelRootDepthProbe.Probe()
            let isOther = mode.hasPrefix("nonChat")
            let cancel = ["cancel","nonChatCancel","fallbackCancel"].contains(mode)
            let probe: UIViewController = isOther ? other : chat
            let pushed = Binding.constant(true), returning = Binding.constant(false)
            depth.depth = pushed
            other.returnState = returning
            chat.model = model
            chat.eligible = true
            chat.routeActive = true
            c.target = mode == "nested" ? UIViewController() : root
            c.accept = !mode.hasPrefix("fallback")
            if mode == "blockedAtStart" { model.archiveSelectionVisible = true }
            tab.selectedViewController = mode == "inactive" ? UIViewController() : nav
            tab.tabBar.isUserInteractionEnabled = mode != "disabled"
            nav.viewControllers = [root,c.source]
            nav.transitionCoordinator = c
            for node in [probe,depth] {
                node.navigationController = nav
                node.tabBarController = tab
                node.parent = root
                node.viewWillAppear(true)
            }
            await drain()
            if mode == "blockedAtStart" || mode == "inactive" {
                precondition(tab.writes.isEmpty && !model.chatTabReturnTransition)
                c.finish()
                print("PASS navbar:",mode)
                continue
            }
            if mode == "nested" {
                precondition(tab.writes.isEmpty && pushed.wrappedValue && !model.chatTabReturnTransition)
                print("PASS navbar:",mode)
                continue
            }
            precondition(c.container === tab.view && tab.writes == [false])
            precondition(tab.tabBar.alpha == 0 && !tab.tabBar.isUserInteractionEnabled)
            precondition(tab.tabBar.accessibilityElementsHidden && !pushed.wrappedValue)
            precondition(isOther ? returning.wrappedValue : model.chatTabReturnTransition)
            if c.accept { c.animation?(c); precondition(tab.tabBar.alpha == 1) }
            // A concurrent root refresh must never reset an in-flight fade.
            tab.tabBar.alpha = 0.45
            PixelTabBarIntent.setHidden(false,tab:tab)
            PixelTabBarIntent.setHidden(true,tab:tab)
            precondition(tab.tabBar.alpha == 0.45 && tab.writes == [false])
            if cancel {
                c.isCancelled = true
                model.activeChatID = nil
                model.chatScreenVisible = false
                probe.viewWillDisappear(true)
                precondition(!tab.isTabBarHidden && !pushed.wrappedValue)
            } else {
                nav.viewControllers = [root]
                chat.routeActive = mode == "lateRoute"
            }
            if mode == "switch" { tab.selectedViewController = UIViewController() }
            if mode == "blocked" { model.mediaTabBarHidden = true }
            if mode == "stale" {
                tab.selectedViewController = UIViewController()
                PixelTabBarIntent.setHidden(false,tab:tab)
                precondition(!PixelTabBarReturn.ownsBar(in:tab))
                tab.selectedViewController = nav
                let next = UIViewControllerTransitionCoordinator()
                next.target = root
                PixelTabBarReturn.begin(id:UUID(),nav:nav,tab:tab,coordinator:next,
                    eligible:{ true },didEnd:{ _ in })
                c.isCancelled = true
                c.finish()
                precondition(PixelTabBarReturn.ownsBar(in:tab) && tab.tabBar.alpha == 0)
                next.finish()
                precondition(!tab.isTabBarHidden && tab.tabBar.isUserInteractionEnabled)
                print("PASS navbar:",mode)
                continue
            }
            if !c.accept {
                if cancel { probe.viewDidDisappear(true); depth.viewDidDisappear(true) }
                else { probe.viewDidAppear(true); depth.viewDidAppear(true) }
                precondition(tab.isTabBarHidden == cancel && pushed.wrappedValue == cancel,
                             "Terminal lifecycle must work without any coordinator completion")
            }
            c.finish()
            await drain()
            let writes = tab.writes
            c.finish()
            precondition(tab.writes == writes && !PixelTabBarReturn.ownsBar(in:tab))
            precondition(!tab.tabBar.accessibilityElementsHidden && tab.tabBar.alpha == 1)
            precondition(tab.tabBar.isUserInteractionEnabled == (mode != "disabled"))
            precondition(tab.isTabBarHidden == (cancel || mode == "blocked"))
            precondition(pushed.wrappedValue == cancel)
            if cancel && !isOther { precondition(model.activeChatID == chatID && model.chatScreenVisible) }
            if mode == "switch" { precondition(tab.writes == [false]) }
            if mode == "lateRoute" {
                precondition(model.chatTabReturnTransition)
                chat.routeActive = false
                chat.clearCompletedReturn()
                await drain()
            }
            precondition(!model.chatTabReturnTransition && !returning.wrappedValue)
            print("PASS navbar:",mode)
        }
    }
}

