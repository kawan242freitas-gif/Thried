import Foundation
import CoreGraphics

/// Circle geometry is independent of both scroll position and media playback.
struct PixelStatusFloatingGeometry:Equatable {
    let window:CGSize
    let safeRect:CGRect
    let diameter:CGFloat
    init(window:CGSize,safeRect:CGRect){
        self.window=window
        self.safeRect=safeRect
        diameter=max(1,min(window.width*0.54,safeRect.width,safeRect.height,280))
    }
    func point(for normalized:CGPoint)->CGPoint{
        let proposed=CGPoint(x:safeRect.minX+safeRect.width*normalized.x,
                            y:safeRect.minY+safeRect.height*normalized.y)
        return clamped(proposed)
    }
    func normalized(_ point:CGPoint)->CGPoint{
        let p=clamped(point)
        return CGPoint(x:(p.x-safeRect.minX)/max(1,safeRect.width),
                       y:(p.y-safeRect.minY)/max(1,safeRect.height))
    }
    func clamped(_ point:CGPoint)->CGPoint{
        let radius=diameter/2
        let minX=safeRect.minX+radius,maxX=max(minX,safeRect.maxX-radius)
        let minY=safeRect.minY+radius,maxY=max(minY,safeRect.maxY-radius)
        return CGPoint(x:min(maxX,max(minX,point.x)),y:min(maxY,max(minY,point.y)))
    }
    func target(_ point:CGPoint,morph:CGFloat,targetDiameter:CGFloat?=nil)->CGRect{
        let t=min(1,max(0,morph)),d=max(1,targetDiameter ?? diameter)
        let w=window.width+(d-window.width)*t,h=window.height+(d-window.height)*t
        let x=window.width/2+(point.x-window.width/2)*t
        let y=window.height/2+(point.y-window.height/2)*t
        return CGRect(x:x-w/2,y:y-h/2,width:w,height:h)
    }
}
