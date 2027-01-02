import Foundation
import CoreGraphics

@main struct VideoNoteCameraGeometrySmoke{
    static func main(){
        let phone=PixelVideoNoteCameraGeometry(size:CGSize(width:393,height:852))
        precondition(abs(phone.diameter-353.7)<0.1)
        precondition(abs(phone.previewCenter.x-196.5)<0.1)
        precondition(abs(phone.previewY-403.848)<0.1)
        precondition(abs(phone.shutterY-702.048)<0.1)
        precondition(abs(phone.modeY-786.396)<0.1)
        for size in [CGSize(width:320,height:568),CGSize(width:430,height:932),CGSize(width:852,height:393)]{
            let g=PixelVideoNoteCameraGeometry(size:size)
            precondition(g.diameter<=size.width*0.9+0.001)
            precondition(g.previewY-g.diameter/2>=g.headerY+43.9)
            precondition(g.previewY+g.diameter/2<=g.shutterY-49.9)
            precondition(g.modeY>g.shutterY)
        }
        precondition(PixelVideoNoteCameraGeometry.flipBlurIn>=0.3 && PixelVideoNoteCameraGeometry.flipBlurOut>=0.4)
        print("PASS: measured portrait camera geometry, short and rotated viewport clearances, gradual blur timing.")
    }
}
