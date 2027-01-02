import Foundation
import CoreGraphics

/// Both detail screens use an edge-to-edge scroll layer and a fixed glass
/// header. The hero must start after the *entire* header, including its
/// bottom extension and safe-area inset, while resting at scroll offset zero.
enum PixelDetailAvatarLayout{
    static let restingGap:CGFloat=12

    static func spacer(top:CGFloat,headerHeight:CGFloat,stackSpacing:CGFloat)->CGFloat{
        max(0,max(0,top)+max(0,headerHeight)+restingGap-max(0,stackSpacing))
    }
}
