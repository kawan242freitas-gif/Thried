import SwiftUI
import UIKit

/// Shared header-only surface. Keep the text/buttons sharp, and let actual
/// content provide color and edges. Neither floating glass controls nor
/// navigation/tab bars use this lighter effect.
struct PixelHeaderBackdropSurface:View {
    var progress:Double=1
    var base:Color?=nil
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    private var amount:Double{min(1,max(0,progress))}
    var body:some View {
        ZStack{
            if let base{base.opacity(1-amount)}
            if reduceTransparency{
                (base ?? pixelBackground).opacity(amount)
            }else{
                PixelHeaderNativeBlur(intensity:amount*0.24,dark:scheme == .dark)
                // The reference retains approximately half of the underlying
                // chroma. A neutral overlay maintains white/black title contrast.
                (scheme == .dark ? Color.black:Color.white)
                    .opacity((scheme == .dark ? 0.49:0.42)*amount)
            }
        }.allowsHitTesting(false).accessibilityHidden(true)
    }
}

// Public UIKit effect animation, held at a fractional completion.
// It samples live behind the header rather than caching a screenshot.
private struct PixelHeaderNativeBlur:UIViewRepresentable {
    let intensity:Double
    let dark:Bool
    func makeUIView(context:Context)->PixelHeaderEffectHost{
        let host=PixelHeaderEffectHost(frame:.zero)
        host.configure(intensity:intensity,dark:dark)
        return host
    }
    func updateUIView(_ uiView:PixelHeaderEffectHost,context:Context){
        uiView.configure(intensity:intensity,dark:dark)
    }
    static func dismantleUIView(_ uiView:PixelHeaderEffectHost,coordinator:()){
        uiView.releaseEffect()
    }
}

private final class PixelHeaderEffectHost:UIView {
    private let blurView=UIVisualEffectView(effect:nil)
    private var animator:UIViewPropertyAnimator?
    private var intensity:CGFloat=0
    private var dark=true
    override init(frame:CGRect){
        super.init(frame:frame)
        backgroundColor = .clear
        isUserInteractionEnabled=false
        blurView.isUserInteractionEnabled=false
        blurView.frame=bounds;blurView.autoresizingMask=[.flexibleWidth,.flexibleHeight]
        addSubview(blurView)
    }
    required init?(coder:NSCoder){fatalError("init(coder:) has not been implemented")}
    func configure(intensity:Double,dark:Bool){
        let newIntensity=CGFloat(min(1,max(0,intensity)))
        let changed=self.dark != dark
        self.dark=dark;self.intensity=newIntensity
        if changed{releaseEffect()}
        updateEffect()
    }
    override func didMoveToWindow(){
        super.didMoveToWindow()
        if window==nil{releaseEffect()}else{updateEffect()}
    }
    func releaseEffect(){
        animator?.stopAnimation(true);animator=nil;blurView.effect=nil
    }
    private func updateEffect(){
        guard window != nil else{return}
        guard intensity>0.001 else{
            blurView.isHidden=true
            if let animator{animator.fractionComplete=0}
            return
        }
        blurView.isHidden=false
        if animator==nil{
            let style:UIBlurEffect.Style=dark ? .systemUltraThinMaterialDark:.systemUltraThinMaterialLight
            let view=blurView
            view.effect=nil
            let animation=UIViewPropertyAnimator(duration:1,curve:.linear){[weak view] in
                view?.effect=UIBlurEffect(style:style)
            }
            animation.startAnimation()
            animation.pauseAnimation()
            animator=animation
        }
        animator?.fractionComplete=intensity
    }
}
