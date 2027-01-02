import Foundation

/// Transient receipt, emitted only after the local history commits.
struct PixelIncomingMessageEvent:Identifiable,Equatable {
    let conversationID:UUID
    let messageID:UUID
    var id:UUID{messageID}
}

enum PixelIncomingMessageMotion {
    static let simulationDelay:TimeInterval=5
    static let typingDelay:TimeInterval=3.2
    static let typingFade:TimeInterval=0.16
    static let surfaceDuration:TimeInterval=0.12
    static let contentsDelay:TimeInterval=0.06
    static let contentsResponse:TimeInterval=0.38
    static let contentsDamping:Double=0.82
    static let bannerLifetime:TimeInterval=4.5
    static let dismissalDuration:TimeInterval=0.20

    static func unreadAfterReceipt(previous:Int,manuallyUnread:Bool,reading:Bool)->Int{
        if reading{return 0}
        if manuallyUnread{return 1}
        return max(0,previous)<Int.max ? max(0,previous)+1:Int.max
    }

    static func canNotify(reading:Bool,blocked:Bool,locked:Bool,archived:Bool,muted:Bool)->Bool{
        !reading && !blocked && !locked && !archived && !muted
    }
}
