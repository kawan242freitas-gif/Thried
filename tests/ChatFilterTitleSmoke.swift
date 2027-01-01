import Foundation

@main
struct ChatFilterTitleSmoke {
    static func main() {
        let reference=PixelChatsTitleGeometry(width:361,leftReserved:82,rightReserved:48,idealTitleWidth:52)
        precondition(abs(reference.titleX + reference.titleWidth/2 - 180.5)<0.001)
        precondition(reference.buttonWidth==44)
        for width in stride(from:288.0,through:1000.0,by:4.0){
            for left in [64.0,82.0,100.0]{
                for ideal in [40.0,52.0,76.0,112.0,160.0]{
                    let layout=PixelChatsTitleGeometry(width:CGFloat(width),leftReserved:CGFloat(left),rightReserved:48,idealTitleWidth:CGFloat(ideal))
                    precondition(layout.titleX>=CGFloat(left)-0.001)
                    precondition(layout.buttonWidth==44)
                    precondition(abs(layout.buttonX-layout.titleX-layout.titleWidth)<0.001)
                    precondition(layout.buttonX+layout.buttonWidth<=CGFloat(width)-48+0.001)
                    if CGFloat(width)/2-CGFloat(ideal)/2>=CGFloat(left) && CGFloat(width)/2+CGFloat(ideal)/2+44<=CGFloat(width)-48 {
                        precondition(abs(layout.titleX+layout.titleWidth/2-CGFloat(width)/2)<0.001)
                    }
                }
            }
        }
        print("PASS: centered title and accessible 44pt filter area, without overlapping Editar/new conversation")
    }
}
