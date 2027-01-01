import Foundation
@main struct ChatPeekLayoutSmoke {
    static func main(){
        let g=PixelChatPeekGeometry(screenWidth:393)
        precondition(abs(g.cardWidth-393*651.0/709)<0.001)
        precondition(abs(g.sourceWidth*g.scale-g.cardWidth)<0.001)
        precondition(PixelChatPresentationGeometry.bubbleWidth(screenWidth:393)==292)
        let h=g.sourceHeight-44
        let short:[CGFloat]=[148,62,66,66,66,62]
        let plan=PixelChatPeekHistoryPlan(heights:short,height:h,top:34,bottom:10,includesBeginning:true)
        precondition(plan.first==0 && abs(plan.startY-34)<0.001)
        let borderline=PixelChatPeekHistoryPlan(heights:short,height:484,top:34,bottom:10,includesBeginning:true)
        precondition(borderline.first==0 && abs(borderline.startY-4)<0.001)
        let long=PixelChatPeekHistoryPlan(heights:Array(repeating:60,count:16),height:h,top:34,bottom:10,includesBeginning:false)
        precondition(long.first>0 && long.startY>=0)
        let oversized=PixelChatPeekHistoryPlan(heights:[250,700],height:500,top:34,bottom:10,includesBeginning:false)
        precondition(oversized.first==1 && oversized.startY == -210)
        for width in stride(from:320.0,through:1024.0,by:4){
            let g=PixelChatPeekGeometry(screenWidth:CGFloat(width))
            precondition(g.cardWidth<=410 && g.scale>0 && g.scale<1)
            precondition(abs(g.cardHeight-g.sourceHeight*g.scale)<0.001)
            precondition(PixelChatPresentationGeometry.bubbleWidth(screenWidth:g.sourceWidth)*g.scale<=g.cardWidth)
        }
        print("PASS: full-chat proportions, complete short histories, chronological long-history suffix and dynamic preview sizes")
    }
}
