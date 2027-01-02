import Foundation

/// A read-session snapshot, based on the last actual incoming message IDs.
/// A manual unread flag is a conversation marker, not an unread message.
struct PixelUnreadBoundary:Equatable {
    let count:Int
    let incomingIDs:[UUID]

    init?(unreadCount:Int,manuallyUnread:Bool,incomingIDs:[UUID]){
        guard unreadCount>0,!manuallyUnread,!incomingIDs.isEmpty else{return nil}
        count=unreadCount
        self.incomingIDs=Array(incomingIDs.suffix(min(unreadCount,incomingIDs.count)))
    }

    func firstVisible(in visibleIDs:Set<UUID>)->UUID?{
        incomingIDs.first{visibleIDs.contains($0)}
    }

    /// Remove deleted unread messages without inventing new ones. Older
    /// seeded histories can contain fewer locally loaded rows than the count.
    func countRemaining(in allIDs:Set<UUID>)->Int{
        let remaining=incomingIDs.filter{allIDs.contains($0)}.count
        guard remaining>0 else{return 0}
        return max(1,count-(incomingIDs.count-remaining))
    }

    static func label(count:Int)->String{
        count==1 ? "Mensagem não lida: 1":"Mensagens não lidas: \(max(0,count))"
    }
}
