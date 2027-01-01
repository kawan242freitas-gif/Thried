import SwiftUI
import Photos

// Keep PhotoKit's lazy fetch result, but give SwiftUI a stable identifier for
// the actual asset rather than treating its current position as its identity.
struct PixelPhotoAssets:RandomAccessCollection {
    typealias Index=Int
    typealias Element=PHAsset
    let result:PHFetchResult<PHAsset>
    let limit:Int?
    init(_ result:PHFetchResult<PHAsset>,limit:Int?=nil){self.result=result;self.limit=limit}
    var startIndex:Int{0}
    var endIndex:Int{Swift.min(result.count,Swift.max(0,limit ?? result.count))}
    func index(after i:Int)->Int{i+1}
    func index(before i:Int)->Int{i-1}
    func index(_ i:Int,offsetBy distance:Int)->Int{i+distance}
    func distance(from start:Int,to end:Int)->Int{end-start}
    subscript(position:Int)->PHAsset{result.object(at:position)}
}

// scaledToFill can paint outside a SwiftUI view's nominal frame; clipped()
// alone does not restrict its hit region. Make the actual square the ONLY
// interactive shape, and make all thumbnail/overlay drawing passive.
struct PixelPhotoGridCell<Content:View>:View {
    let side:CGFloat
    let content:Content
    init(side:CGFloat,@ViewBuilder content:()->Content){self.side=side;self.content=content()}
    var body:some View{
        ZStack{
            Color.clear
            content.allowsHitTesting(false)
        }.frame(width:side,height:side)
            .clipped()
            .contentShape(.interaction,Rectangle())
    }
}

func pixelPhotoAccessibilityLabel(_ asset:PHAsset)->String{
    let kind=asset.mediaType == .video ? "Vídeo":"Foto"
    if let date=asset.creationDate{return kind+", "+date.formatted(date:.abbreviated,time:.omitted)}
    return kind
}
