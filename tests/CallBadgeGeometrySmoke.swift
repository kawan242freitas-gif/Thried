import Foundation
@main struct CallBadgeGeometrySmoke {
    static func main(){
        for count in [1,2,9,10,99,100,999]{
            let g=PixelCallBadgeGeometry(count:count)
            precondition(g.iconWidth==32 && g.iconHeight==28)
            precondition(g.badgeHeight==18 && g.badgeX==28 && g.badgeY==0)
            precondition(g.badgeX+g.badgeWidth==g.width)
            precondition(g.iconY+g.iconHeight<=g.height)
            precondition(g.badgeWidth>=(count>99 ? 28:count>9 ? 21:18))
        }
        print("PASS: stable phone size, gap reservation and unclipped one-, two- and three-character badge.")
    }
}
