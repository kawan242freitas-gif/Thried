import SwiftUI
import UIKit

// The native floating bar follows the *selected* navigation stack. A tab
// switch must never be mistaken for a conversation push or pop.
@MainActor struct PixelNavbarTransition: UIViewControllerRepresentable {
    let model:PixelStore
    let eligible:Bool
    let routeActive:Bool
    let intent:PixelTabBarIntent

    func makeUIViewController(context:Context)->Probe {
        let controller=Probe()
        controller.model=model
        controller.eligible=eligible
        controller.routeActive=routeActive
        intent.anchor=controller
        return controller
    }
    func updateUIViewController(_ controller:Probe,context:Context){
        controller.model=model
        controller.eligible=eligible
        controller.routeActive=routeActive
        intent.anchor=controller
        controller.clearCompletedReturn()
    }

    @MainActor final class Probe:UIViewController{
        weak var model:PixelStore?
        var eligible=false
        var routeActive=false
        private var operation:UUID?
        private var returning=false
        private var previousChatVisible=false
        private var previousChatID:UUID?

        func clearCompletedReturn(){
            guard !returning,!routeActive,model?.chatTabReturnTransition==true else{return}
            DispatchQueue.main.async{[weak self] in
                guard let self,!self.returning,!self.routeActive,self.model?.chatTabReturnTransition==true else{return}
                var transaction=Transaction(animation:nil)
                transaction.disablesAnimations=true
                withTransaction(transaction){self.model?.chatTabReturnTransition=false}
            }
        }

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
                  let model,
                  !returning,eligible,!model.mediaTabBarHidden,!model.archiveSelectionVisible else{return}
            beginReturn(tab:tab,nav:nav,coordinator:coordinator,model:model)
        }

        override func viewWillDisappear(_ animated:Bool){
            super.viewWillDisappear(animated)
            guard #available(iOS 18.0,*),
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
            if returning,let operation{
                PixelTabBarReturn.reconcile(id:operation,tab:tab,cancelled:false)
                if returning{return}
            }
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
            if returning,let operation{
                PixelTabBarReturn.reconcile(id:operation,tab:tab,cancelled:true)
            }else if !isSelected(nav:nav,tab:tab){
                operation=nil
                model?.chatTabReturnTransition=false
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
            guard !returning,!routeActive,isSelected(nav:nav,tab:tab),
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
            PixelTabBarIntent.setHidden(false,tab:tab)
        }
        @available(iOS 18.0,*)
        private func beginReturn(tab:UITabBarController,nav:UINavigationController,coordinator:UIViewControllerTransitionCoordinator,model:PixelStore){
            let id=UUID();operation=id;returning=true
            previousChatVisible=model.chatScreenVisible
            previousChatID=model.activeChatID
            DispatchQueue.main.async{[weak self,weak model,weak tab,weak nav] in
                guard let self,let tab,let nav,self.operation==id,self.isSelected(nav:nav,tab:tab) else{return}
                var transaction=Transaction(animation:nil)
                transaction.disablesAnimations=true
                withTransaction(transaction){model?.chatTabReturnTransition=true}
            }
            PixelTabBarReturn.begin(id:id,nav:nav,tab:tab,coordinator:coordinator,
                eligible:{[weak self,weak model] in
                    self?.eligible==true && model?.mediaTabBarHidden==false && model?.archiveSelectionVisible==false
                },didEnd:{[weak self,weak nav,weak tab] cancelled in
                    guard let self,self.operation==id else{return}
                    self.operation=nil
                    self.returning=false
                    guard let nav,let tab,self.isSelected(nav:nav,tab:tab) else{
                        self.model?.chatTabReturnTransition=false
                        return
                    }
                    var transaction=Transaction(animation:nil)
                    transaction.disablesAnimations=true
                    let keepReturn = !cancelled && self.routeActive && self.eligible
                        && self.model?.mediaTabBarHidden==false && self.model?.archiveSelectionVisible==false
                    withTransaction(transaction){
                        self.model?.chatScreenVisible=cancelled && self.previousChatVisible
                        self.model?.activeChatID=cancelled ? self.previousChatID:nil
                        // Global search and locked chats can also pop to this root.
                        self.model?.chatTabReturnTransition = keepReturn
                    }
                })
        }

        @available(iOS 18.0,*)
        private func beginDeparture(tab:UITabBarController,nav:UINavigationController,destination:UIViewController,coordinator:UIViewControllerTransitionCoordinator){
            guard eligible,isSelected(nav:nav,tab:tab) else{return}
            let id=UUID();operation=id
            // A second push may race the previous route's deferred reset.
            if model?.chatTabReturnTransition==true{
                var transaction=Transaction(animation:nil)
                transaction.disablesAnimations=true
                withTransaction(transaction){model?.chatTabReturnTransition=false}
            }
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
