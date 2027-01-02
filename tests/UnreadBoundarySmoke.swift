import Foundation
@main struct UnreadBoundarySmoke{
    static func main(){
        let a=UUID(),b=UUID(),c=UUID(),d=UUID()
        let all:Set<UUID>=[a,b,c,d]
        precondition(PixelUnreadBoundary(unreadCount:0,manuallyUnread:false,incomingIDs:[a,b])==nil)
        precondition(PixelUnreadBoundary(unreadCount:1,manuallyUnread:true,incomingIDs:[a,b])==nil)
        precondition(PixelUnreadBoundary(unreadCount:1,manuallyUnread:false,incomingIDs:[])==nil)
        let one=PixelUnreadBoundary(unreadCount:1,manuallyUnread:false,incomingIDs:[a,c,d])!
        precondition(one.incomingIDs==[d] && one.firstVisible(in:all)==d && one.countRemaining(in:all)==1)
        let many=PixelUnreadBoundary(unreadCount:2,manuallyUnread:false,incomingIDs:[a,c,d])!
        precondition(many.incomingIDs==[c,d] && many.firstVisible(in:all)==c)
        // Outgoing b is not part of the incoming sequence.
        precondition(many.firstVisible(in:[b,d])==d && many.countRemaining(in:[a,b,d])==1)
        precondition(many.countRemaining(in:[a,b])==0)
        let incomplete=PixelUnreadBoundary(unreadCount:5,manuallyUnread:false,incomingIDs:[c,d])!
        precondition(incomplete.countRemaining(in:all)==5 && incomplete.firstVisible(in:all)==c)
        precondition(PixelUnreadBoundary.label(count:1)=="Mensagem não lida: 1")
        precondition(PixelUnreadBoundary.label(count:3)=="Mensagens não lidas: 3")
        print("PASS: unread snapshot, correct incoming boundary, manual marks, singular/plural, deletion and incomplete history.")
    }
}
