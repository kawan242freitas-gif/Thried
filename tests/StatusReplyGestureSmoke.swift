import Foundation
@main struct StatusReplyGestureSmoke {
    static func main() {
        typealias P = PixelStatusReplyGesturePolicy
        precondition(P.vertical(x: 1, y: -90, expanded:false, canReply:true) == .openReply)
        precondition(P.vertical(x: 1, y: 80, expanded:true, canReply:true) == .collapseReply)
        precondition(P.vertical(x: 1, y: 80, expanded:false, canReply:true) == .closeStatus)
        precondition(P.vertical(x: 90, y: -62, expanded:false, canReply:true) == .none)
        precondition(P.vertical(x: 3, y: -22, expanded:false, canReply:true) == .none)
        precondition(P.vertical(x: 1, y: -110, expanded:false, canReply:false) == .none)
        precondition(P.vertical(x: 1, y: -110, expanded:true, canReply:true) == .none)
        print("PASS: dedicated vertical answer gesture, collapse before close and non-replyable statuses.")
    }
}
