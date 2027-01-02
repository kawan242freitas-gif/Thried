import SwiftUI
import UIKit

// UIKit maps tilt to the photo layer natively. Foreground bubbles, controls,
// live video wallpaper and miniature theme cards remain stationary.
struct PixelWallpaperParallaxImage:UIViewRepresentable{
    let image:UIImage
    var enabled:Bool=true
    var motionViewport:CGSize?=nil
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    func makeUIView(context:Context)->PixelWallpaperMotionHost{
        let view=PixelWallpaperMotionHost(frame:.zero)
        view.configure(image:image,enabled:enabled && !reduceMotion && scenePhase == .active,viewport:motionViewport)
        return view
    }
    func updateUIView(_ uiView:PixelWallpaperMotionHost,context:Context){
        uiView.configure(image:image,enabled:enabled && !reduceMotion && scenePhase == .active,viewport:motionViewport)
    }
    static func dismantleUIView(_ uiView:PixelWallpaperMotionHost,coordinator:()){
        uiView.removeEffect()
    }
}

final class PixelWallpaperMotionHost:UIView{
    private let imageView=UIImageView()
    private var group:UIMotionEffectGroup?
    private var installedRange:PixelWallpaperMotionGeometry?
    private var motionAllowed=false
    private var motionViewport:CGSize?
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
    func configure(image:UIImage,enabled:Bool,viewport:CGSize?){
        if imageView.image !== image{imageView.image=image}
        if motionAllowed != enabled || motionViewport != viewport{
            motionAllowed=enabled;motionViewport=viewport
            if !enabled{removeEffect()}
            setNeedsLayout()
        }
    }
    override func layoutSubviews(){
        super.layoutSubviews()
        let range=PixelWallpaperMotionGeometry(viewport:motionViewport ?? bounds.size,enabled:motionAllowed)
        // The photo has a guaranteed edge reserve for both extreme tilts.
        // Adjust the model position, not the effect's presentation values.
        let frame=range.imageFrame(in:bounds)
        imageView.bounds=CGRect(origin:.zero,size:frame.size)
        imageView.center=CGPoint(x:frame.midX,y:frame.midY)
        updateEffect(range)
    }
    override func didMoveToWindow(){
        super.didMoveToWindow()
        if window == nil{removeEffect()}else{setNeedsLayout()}
    }
    func removeEffect(){
        if let group{imageView.removeMotionEffect(group)}
        group=nil;installedRange=nil
    }
    private func updateEffect(_ range:PixelWallpaperMotionGeometry){
        guard motionAllowed,window != nil,bounds.width>0,bounds.height>0,range.moves else{removeEffect();return}
        // A quantized screen-point range keeps the native interpolation alive
        // across repeated updates, and recalibrates only when size changes.
        guard installedRange != range || group==nil else{return}
        removeEffect()
        let horizontal=UIInterpolatingMotionEffect(keyPath:"center.x",type:.tiltAlongHorizontalAxis)
        horizontal.minimumRelativeValue = -range.horizontal
        horizontal.maximumRelativeValue = range.horizontal
        let vertical=UIInterpolatingMotionEffect(keyPath:"center.y",type:.tiltAlongVerticalAxis)
        vertical.minimumRelativeValue = -range.vertical
        vertical.maximumRelativeValue = range.vertical
        let motion=UIMotionEffectGroup();motion.motionEffects=[horizontal,vertical]
        imageView.addMotionEffect(motion)
        group=motion;installedRange=range
    }
}
