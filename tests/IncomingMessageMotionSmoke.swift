import Foundation

@main struct IncomingMessageMotionSmoke {
    static func main(){
        let policy=PixelIncomingMessageMotion.self
        precondition(policy.typingDelay>0 && policy.typingDelay<policy.simulationDelay)
        precondition(policy.simulationDelay-policy.typingDelay>1.5)
        precondition(policy.typingFade>0 && policy.typingFade<=0.2)
        precondition(policy.surfaceDuration<policy.contentsResponse && policy.contentsDelay<policy.surfaceDuration)
        precondition(policy.contentsDamping>0.7 && policy.contentsDamping<1)
        precondition(policy.bannerLifetime>3)
        precondition(policy.unreadAfterReceipt(previous:0,manuallyUnread:false,reading:false)==1)
        precondition(policy.unreadAfterReceipt(previous:1,manuallyUnread:false,reading:false)==2)
        precondition(policy.unreadAfterReceipt(previous:6,manuallyUnread:false,reading:true)==0)
        precondition(policy.unreadAfterReceipt(previous:1,manuallyUnread:true,reading:false)==1)
        precondition(policy.unreadAfterReceipt(previous:-12,manuallyUnread:false,reading:false)==1)
        precondition(policy.unreadAfterReceipt(previous:Int.max,manuallyUnread:false,reading:false)==Int.max)
        precondition(policy.canNotify(reading:false,blocked:false,locked:false,archived:false,muted:false))
        for i in 0..<5{
            let flags=(0..<5).map{$0==i}
            precondition(!policy.canNotify(reading:flags[0],blocked:flags[1],locked:flags[2],archived:flags[3],muted:flags[4]))
        }
        let id=UUID(),message=UUID()
        let e=PixelIncomingMessageEvent(conversationID:id,messageID:message)
        precondition(e.id==message && e.conversationID==id)
        print("PASS: receipt timing, unread state, event identity, and notification privacy guards.")
    }
}
