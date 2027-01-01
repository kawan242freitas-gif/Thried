import SwiftUI
import UIKit

/// Measure the containing window rather than UIScreen.main, so split-screen,
/// rotation and presentation geometry stay accurate. UIKit window bounds do
/// not shrink when the SwiftUI keyboard safe area changes.
@MainActor struct PixelStatusViewportProbe:UIViewRepresentable{
    var onChange:(PixelStatusViewportGeometry)->Void
    func makeUIView(context:Context)->Probe{
        let view=Probe()
        view.onChange=onChange
        view.isUserInteractionEnabled=false
        view.accessibilityElementsHidden=true
        view.backgroundColor = .clear
        return view
    }
    func updateUIView(_ view:Probe,context:Context){
        view.onChange=onChange
        view.report()
    }
    final class Probe:UIView{
        var onChange:((PixelStatusViewportGeometry)->Void)?
        private var latest:PixelStatusViewportGeometry?
        override func didMoveToWindow(){super.didMoveToWindow();report()}
        override func layoutSubviews(){super.layoutSubviews();report()}
        override func safeAreaInsetsDidChange(){super.safeAreaInsetsDidChange();report()}
        func report(){
            guard let window,bounds.width>0,bounds.height>0 else{return}
            let origin=convert(CGPoint.zero,to:window)
            let value=PixelStatusViewportGeometry(windowSize:window.bounds.size,
                contentOrigin:CGPoint(x:origin.x-window.bounds.minX,y:origin.y-window.bounds.minY))
            guard latest != value else{return}
            latest=value
            DispatchQueue.main.async{[weak self] in
                guard let self,self.window != nil,self.latest==value else{return}
                self.onChange?(value)
            }
        }
    }
}
