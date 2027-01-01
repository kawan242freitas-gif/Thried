import SwiftUI
import UIKit

// The native floating bar follows the *selected* navigation stack. A tab
// switch must never be mistaken for a conversation push or pop.
@MainActor struct PixelNavbarTransition: UIViewControllerRepresentable {
    let model:PixelStore
    let eligible:Bool
    let openingChat:Bool
    let intent:PixelTabBarIntent

    func makeUIViewController(context:Context)->Probe {
        let controller=Probe()
        controller.model=model
        controller.eligible=eligible
        controller.openingChat=openingChat
        intent.anchor=controller
        return controller
    }
    func updateUIViewController(_ controller:Probe,context:Context){
        controller.model=model
        controller.eligible=eligible
        controller.openingChat=openingChat
        intent.anchor=controller
    }

    @MainActor final class Probe:UIViewController{
        weak var model:PixelStore?
        var eligible=false
        var openingChat=false
        private var operation:UUID?
        private var returning=false
        private var previousChatVisible=false

        override func loadView(){
            let passive=UIView()
            passive.backgroundColor = .clear
            passive.isUserInteractionEnabled=false
            passive.accessibilityElementsHidden=true
            view=passive
        }

        override func viewWillAppear(_ animated:Bool){
            super.viewWillAppear(animated)
            guard #available(iOS 18.0,*),
                  let nav=navigationController,
                  let root=nav.viewControllers.first,
                  belongs(to:root),
                  let tab=tabBarController, isSelected(nav:nav,tab:tab),
                  let coordinator=nav.transitionCoordinator,
                  coordinator.viewController(forKey:.to) === root,
                  let source=coordinator.viewController(forKey:.from),source !== root,
                  let model,model.chatScreenVisible || openingChat,
                  eligible,!model.mediaTabBarHidden,!model.archiveSelectionVisible else{return}
            beginReturn(tab:tab,nav:nav,coordinator:coordinator,model:model)
        }

        override func viewWillDisappear(_ animated:Bool){
            super.viewWillDisappear(animated)
            guard #available(iOS 18.0,*),
                  openingChat,
                  let nav=navigationController,let root=nav.viewControllers.first,
                  belongs(to:root),let tab=tabBarController,isSelected(nav:nav,tab:tab),
                  let coordinator=nav.transitionCoordinator,
                  coordinator.viewController(forKey:.from) === root,
                  let destination=coordinator.viewController(forKey:.to),
                  destination !== root,nav.viewControllers.count>1,
                  nav.viewControllers.last === destination,
                  !returning else{return}
            beginDeparture(tab:tab,nav:nav,destination:destination,coordinator:coordinator)
        }

        override func viewDidAppear(_ animated:Bool){
            super.viewDidAppear(animated)
            guard #available(iOS 18.0,*),let tab=tabBarController,let nav=navigationController else{return}
            if returning,let operation{endReturn(id:operation,tab:tab,nav:nav,cancelled:false)}
            restoreVisibleRoot(tab:tab,nav:nav)
            // SwiftUI may apply tab toolbar preferences on the next run loop.
            // Reconcile only if the same root is still visible and selected.
            DispatchQueue.main.async{[weak self,weak tab,weak nav] in
                guard let self,let tab,let nav else{return}
                self.restoreVisibleRoot(tab:tab,nav:nav)
            }
        }
        override func viewDidDisappear(_ animated:Bool){
            super.viewDidDisappear(animated)
            guard #available(iOS 18.0,*),let tab=tabBarController,let nav=navigationController else{return}
            if !isSelected(nav:nav,tab:tab){
                // Invalidate old completion callbacks rather than hiding the
                // shared bar that now belongs to a different tab.
                operation=nil;returning=false
                model?.chatTabReturnTransition=false
                UIView.performWithoutAnimation{tab.tabBar.alpha=1}
            }else if returning,let operation{
                endReturn(id:operation,tab:tab,nav:nav,cancelled:true)
            }
        }

        private func ancestor(_ child:UIViewController,includes root:UIViewController)->Bool{
            var node:UIViewController?=child
            while let current=node{
                if current === root{return true}
                node=current.parent
            }
            return false
        }
        private func belongs(to root:UIViewController)->Bool{ancestor(self,includes:root)}
        private func isSelected(nav:UINavigationController,tab:UITabBarController)->Bool{
            guard let selected=tab.selectedViewController else{return false}
            return ancestor(nav,includes:selected) || ancestor(selected,includes:nav)
        }
        @available(iOS 18.0,*)
        private func restoreVisibleRoot(tab:UITabBarController,nav:UINavigationController){
            guard isSelected(nav:nav,tab:tab),
                  let root=nav.viewControllers.first,nav.topViewController === root,
                  belongs(to:root),eligible,
                  let model,!model.mediaTabBarHidden,!model.archiveSelectionVisible else{return}
            operation=nil;returning=false
            var transaction=Transaction(animation:nil);transaction.disablesAnimations=true
            withTransaction(transaction){
                if model.chatScreenVisible{model.chatScreenVisible=false}
                if model.chatTabReturnTransition{model.chatTabReturnTransition=false}
                model.activeChatID=nil
            }
            UIView.performWithoutAnimation{
                tab.tabBar.layer.removeAnimation(forKey:"opacity")
                tab.tabBar.alpha=1
                tab.setTabBarHidden(false,animated:false)
            }
        }
        @available(iOS 18.0,*)
        private func beginReturn(tab:UITabBarController,nav:UINavigationController,coordinator:UIViewControllerTransitionCoordinator,model:PixelStore){
            let id=UUID();operation=id;returning=true
            previousChatVisible=model.chatScreenVisible
            let bar=tab.tabBar
            let reduce=UIAccessibility.isReduceMotionEnabled
            UIView.performWithoutAnimation{
                tab.setTabBarHidden(false,animated:false)
                tab.view.layoutIfNeeded()
                bar.alpha=reduce ? 1:0
            }
            DispatchQueue.main.async{[weak self,weak model,weak tab,weak nav] in
                guard let self,let tab,let nav,self.operation==id,self.isSelected(nav:nav,tab:tab) else{return}
                var transaction=Transaction(animation:nil)
                transaction.disablesAnimations=true
                withTransaction(transaction){model?.chatTabReturnTransition=true}
            }
            if !reduce{
                UIView.animate(withDuration:0.12,delay:0,options:[.curveEaseOut,.beginFromCurrentState,.allowUserInteraction]){bar.alpha=1}
            }
            coordinator.notifyWhenInteractionChanges{[weak self,weak tab,weak nav] context in
                guard context.isCancelled,let self,let tab,let nav,self.operation==id else{return}
                self.endReturn(id:id,tab:tab,nav:nav,cancelled:true)
            }
            _=coordinator.animate(alongsideTransition:nil,completion:{[weak self,weak tab,weak nav] context in
                guard let self,let tab,let nav,self.operation==id else{return}
                self.endReturn(id:id,tab:tab,nav:nav,cancelled:context.isCancelled)
            })
        }

        @available(iOS 18.0,*)
        private func endReturn(id:UUID,tab:UITabBarController,nav:UINavigationController,cancelled:Bool){
            guard operation==id else{return}
            operation=nil;returning=false
            guard isSelected(nav:nav,tab:tab) else{model?.chatTabReturnTransition=false;return}
            var transaction=Transaction(animation:nil)
            transaction.disablesAnimations=true
            withTransaction(transaction){
                if cancelled{model?.chatScreenVisible=previousChatVisible}
                else{model?.chatScreenVisible=false}
                model?.chatTabReturnTransition=false
            }
            let blocked=nav.topViewController !== nav.viewControllers.first || model?.mediaTabBarHidden==true || model?.archiveSelectionVisible==true || !eligible
            UIView.performWithoutAnimation{
                tab.setTabBarHidden(cancelled || blocked,animated:false)
                tab.tabBar.alpha=1
            }
        }

        @available(iOS 18.0,*)
        private func beginDeparture(tab:UITabBarController,nav:UINavigationController,destination:UIViewController,coordinator:UIViewControllerTransitionCoordinator){
            guard eligible,isSelected(nav:nav,tab:tab) else{return}
            let id=UUID();operation=id
            PixelTabBarIntent.setHidden(true,tab:tab)
            _=coordinator.animate(alongsideTransition:nil,completion:{[weak self,weak tab,weak nav] context in
                guard let self,let tab,let nav,self.operation==id else{return}
                self.operation=nil
                guard self.isSelected(nav:nav,tab:tab) else{return}
                PixelTabBarIntent.setHidden(nav.topViewController !== nav.viewControllers.first || !self.eligible,tab:tab)
            })
        }
    }
}
