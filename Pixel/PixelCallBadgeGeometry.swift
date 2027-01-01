import Foundation

/// Reserve transparent pixels instead of positioning the indicator on top of
/// the phone silhouette. Widen only enough for the actual digit count.
struct PixelCallBadgeGeometry {
    let count:Int
    let iconX:CGFloat=1
    let iconY:CGFloat=5
    let iconWidth:CGFloat=32
    let iconHeight:CGFloat=28
    let badgeX:CGFloat=28
    let badgeY:CGFloat=0
    let badgeHeight:CGFloat=18
    var badgeWidth:CGFloat{count>99 ? 28:count>9 ? 21:18}
    var width:CGFloat{badgeX+badgeWidth}
    let height:CGFloat=34
}
