import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif

@main struct WallpaperMotionGeometrySmoke{
    static func main(){
        for size in [CGSize(width:320,height:568),CGSize(width:393,height:852),
                     CGSize(width:440,height:956),CGSize(width:852,height:393),
                     CGSize(width:1024,height:1366)]{
            let range=PixelWallpaperMotionGeometry(viewport:size,enabled:true)
            precondition(range.horizontal>=24 && range.horizontal<=40)
            precondition(range.vertical>=24 && range.vertical<=42)
            let bounds=CGRect(origin:.zero,size:size)
            let photo=range.imageFrame(in:bounds)
            for x in [-range.horizontal,0,range.horizontal]{
                for y in [-range.vertical,0,range.vertical]{
                    let moved=photo.offsetBy(dx:x,dy:y)
                    precondition(moved.minX<=bounds.minX-2 && moved.maxX>=bounds.maxX+2)
                    precondition(moved.minY<=bounds.minY-2 && moved.maxY>=bounds.maxY+2)
                }
            }
            let off=PixelWallpaperMotionGeometry(viewport:size,enabled:false)
            precondition(!off.moves && off.imageFrame(in:bounds).size==size)
        }
        let typical=PixelWallpaperMotionGeometry(viewport:CGSize(width:393,height:852),enabled:true)
        precondition(typical.horizontal==29 && typical.vertical==36)
        precondition(!PixelWallpaperMotionGeometry(viewport:.zero,enabled:true).moves)
        precondition(!PixelWallpaperMotionGeometry(viewport:CGSize(width:44,height:44),enabled:true).moves)
        print("PASS: calibrated motion ranges, all edge extremes, orientation, disabled state and miniature exclusion.")
    }
}
