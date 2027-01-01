import Foundation
import CoreGraphics

/// Media is anchored to the actual window, never to the keyboard-resized
/// content rectangle. The controls can shrink independently.
struct PixelStatusViewportGeometry:Equatable {
    let windowSize:CGSize
    let contentOrigin:CGPoint

    var mediaFrame:CGRect{
        CGRect(x:-contentOrigin.x,y:-contentOrigin.y,width:max(1,windowSize.width),height:max(1,windowSize.height))
    }
}
