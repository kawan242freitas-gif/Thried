import Foundation
import CoreGraphics

@main struct StatusFloatingGeometrySmoke {
    static func main(){
        let size=CGSize(width:393,height:852)
        let safe=CGRect(x:7,y:66,width:379,height:745)
        let geometry=PixelStatusFloatingGeometry(window:size,safeRect:safe)
        precondition(abs(geometry.diameter-212.22)<0.01)
        let point=geometry.point(for:CGPoint(x:0.72,y:0.65))
        let expanded=geometry.target(point,morph:0)
        precondition(expanded==CGRect(origin:.zero,size:size))
        let compact=geometry.target(point,morph:1)
        precondition(abs(compact.width-compact.height)<0.0001)
        precondition(safe.insetBy(dx:-0.001,dy:-0.001).contains(compact))
        precondition(abs(compact.midX-point.x)<0.0001 && abs(compact.midY-point.y)<0.0001)
        let far=geometry.clamped(CGPoint(x:-10000,y:10000))
        precondition(safe.insetBy(dx:-0.001,dy:-0.001).contains(geometry.target(far,morph:1)))
        let roundTrip=geometry.point(for:geometry.normalized(far))
        precondition(abs(roundTrip.x-far.x)<0.0001 && abs(roundTrip.y-far.y)<0.0001)
        let source=geometry.target(CGPoint(x:42,y:160),morph:1,targetDiameter:50)
        precondition(source==CGRect(x:17,y:135,width:50,height:50))
        let landscape=PixelStatusFloatingGeometry(window:CGSize(width:852,height:393),safeRect:CGRect(x:66,y:7,width:745,height:359))
        let land=landscape.target(landscape.point(for:CGPoint(x:1,y:1)),morph:1)
        precondition(abs(land.width-land.height)<0.0001 && landscape.safeRect.insetBy(dx:-0.001,dy:-0.001).contains(land))
        print("PASS: full-window to circular geometry, source-avatar morph, free drag, normalized orientation, and safe edges.")
    }
}
