import Foundation
import CoreGraphics

/// Measured proportions from the approved portrait reference. For a compact
/// or rotated viewport, shrink the circle before the fixed controls overlap.
struct PixelVideoNoteCameraGeometry:Equatable{
    let size:CGSize
    var width:CGFloat{max(1,size.width)}
    var height:CGFloat{max(1,size.height)}
    var headerY:CGFloat{min(height*0.21,max(38,height*0.107))}
    var shutterY:CGFloat{height*0.824}
    var modeY:CGFloat{height*0.923}
    var diameter:CGFloat{max(1,min(width*0.90,max(1,shutterY-headerY-96)))}
    var previewY:CGFloat{
        let minimum=headerY+44+diameter/2
        let maximum=max(minimum,shutterY-50-diameter/2)
        return min(maximum,max(minimum,height*0.474))
    }
    var previewCenter:CGPoint{CGPoint(x:width/2,y:previewY)}
    var modeHeight:CGFloat{min(60,max(44,height*0.066))}
    var effectX:CGFloat{width*0.28}
    var zoomX:CGFloat{width*0.72}
    var flipX:CGFloat{min(width-25,width*0.898)}
    static let flipBlurIn:Double=0.34
    static let flipBlurOut:Double=0.40
}
