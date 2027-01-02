import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif

/// Calibrated native movement, expressed in screen points rather than image
/// pixels. A crop editor passes the visible viewport, not its zoomed image.
struct PixelWallpaperMotionGeometry:Equatable{
    let horizontal:CGFloat
    let vertical:CGFloat
    init(viewport:CGSize,enabled:Bool){
        // Full-size walls only. Invalid/zero initial layout must not install
        // an effect or invent a movement range for a miniature.
        guard enabled,viewport.width.isFinite,viewport.height.isFinite,
              viewport.width>=160,viewport.height>=160 else{
            horizontal=0;vertical=0;return
        }
        horizontal=min(40,max(24,(viewport.width*0.075).rounded()))
        vertical=min(42,max(24,(viewport.height*0.042).rounded()))
    }
    var moves:Bool{horizontal>0 && vertical>0}
    var horizontalBleed:CGFloat{moves ? horizontal+2:0}
    var verticalBleed:CGFloat{moves ? vertical+2:0}
    func imageFrame(in bounds:CGRect)->CGRect{
        bounds.insetBy(dx:-horizontalBleed,dy:-verticalBleed)
    }
}
