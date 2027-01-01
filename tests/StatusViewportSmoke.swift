import Foundation
import CoreGraphics
@main struct StatusViewportSmoke {
    static func main(){
        let size=CGSize(width:390,height:844)
        let initial=PixelStatusViewportGeometry(windowSize:size,contentOrigin:CGPoint(x:0,y:59))
        let replying=PixelStatusViewportGeometry(windowSize:size,contentOrigin:CGPoint(x:0,y:59))
        precondition(initial.mediaFrame==replying.mediaFrame)
        precondition(initial.mediaFrame==CGRect(x:0,y:-59,width:390,height:844))
        let shifted=PixelStatusViewportGeometry(windowSize:size,contentOrigin:CGPoint(x:0,y:30))
        precondition(shifted.mediaFrame.minY+30==0 && shifted.mediaFrame.height==844)
        let rotated=PixelStatusViewportGeometry(windowSize:CGSize(width:844,height:390),contentOrigin:.zero)
        precondition(rotated.mediaFrame.size==CGSize(width:844,height:390))
        print("PASS: window-anchored full-screen media across keyboard and rotation.")
    }
}
