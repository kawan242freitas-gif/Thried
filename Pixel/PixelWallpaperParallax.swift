import SwiftUI
import UIKit

// UIKit maps device tilt to the motion layer natively. This effect is used
// only for actual full-size photo wallpapers, never the foreground bubbles,
// the header controls, or miniature theme cards.
struct PixelWallpaperParallaxImage:UIViewRepresentable{
    let image:UIImage
    var enabled:Bool=true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    func makeUIView(context:Context)->PixelWallpaperMotionHost{
        let view=PixelWallpaperMotionHost(frame:.zero)
        view.configure(image:image,enabled:enabled && !reduceMotion && scenePhase == .active)
        return view
    }
    func updateUIView(_ uiView:PixelWallpaperMotionHost,context:Context){
        uiView.configure(image:image,enabled:enabled && !reduceMotion && scenePhase == .active)
    }
    static func dismantleUIView(_ uiView:PixelWallpaperMotionHost,coordinator:()){
        uiView.removeEffect()
    }
}

final class PixelWallpaperMotionHost:UIView{
    private let imageView=UIImageView()
    private let amplitude:CGFloat=10
    private var group:UIMotionEffectGroup?
    private var motionAllowed=false
    override init(frame:CGRect){
        super.init(frame:frame)
        isUserInteractionEnabled=false;accessibilityElementsHidden=true
        clipsToBounds=true
        imageView.contentMode = .scaleAspectFill
        imageView.clipsToBounds=true
        imageView.isUserInteractionEnabled=false
        addSubview(imageView)
    }
    required init?(coder:NSCoder){fatalError("init(coder:) has not been implemented")}
    func configure(image:UIImage,enabled:Bool){
        if imageView.image !== image{imageView.image=image}
        if motionAllowed != enabled{
            motionAllowed=enabled
            setNeedsLayout()
        }
        updateEffect()
    }
    override func layoutSubviews(){
        super.layoutSubviews()
        // Extend the photo by the maximum translation on every side, so
        // leaning the device cannot expose an empty strip around the edges.
        let bleed:CGFloat=motionAllowed ? amplitude+1:0
        imageView.frame=bounds.insetBy(dx:-bleed,dy:-bleed)
    }
    override func didMoveToWindow(){
        super.didMoveToWindow()
        updateEffect()
    }
    func removeEffect(){
        if let group{imageView.removeMotionEffect(group)}
        group=nil
    }
    private func updateEffect(){
        guard motionAllowed,window != nil else{removeEffect();return}
        guard group==nil else{return}
        let horizontal=UIInterpolatingMotionEffect(keyPath:"center.x",type:.tiltAlongHorizontalAxis)
        horizontal.minimumRelativeValue = -amplitude
        horizontal.maximumRelativeValue = amplitude
        let vertical=UIInterpolatingMotionEffect(keyPath:"center.y",type:.tiltAlongVerticalAxis)
        vertical.minimumRelativeValue = -amplitude
        vertical.maximumRelativeValue = amplitude
        let motion=UIMotionEffectGroup();motion.motionEffects=[horizontal,vertical]
        imageView.addMotionEffect(motion)
        group=motion
    }
}
