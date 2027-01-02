import Foundation
import CoreGraphics

@main struct DetailAvatarLayoutSmoke{
    static func main(){
        // Dynamic Island, notch, compact safe area and rotation.
        for top in [CGFloat(0),20,47,59,62]{
            for height in [CGFloat(54),58,72,96]{
                for spacing in [CGFloat(18),20]{
                    let avatarY=PixelDetailAvatarLayout.spacer(top:top,headerHeight:height,stackSpacing:spacing)+spacing
                    precondition(avatarY==top+height+PixelDetailAvatarLayout.restingGap)
                    precondition(avatarY>top+height)
                    // Genuine scrolling can still bring content into the backdrop.
                    precondition(avatarY-48<top+height)
                }
            }
        }
        print("PASS: complete header clearance at initial/resting offset, dynamic heights, safe-area variants and scrolling under glass.")
    }
}
