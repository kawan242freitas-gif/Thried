import Foundation

enum PixelStatusReplyGestureAction: Equatable {
    case none, openReply, collapseReply, closeStatus
}

enum PixelStatusReplyGesturePolicy {
    static func vertical(x: CGFloat, y: CGFloat, expanded: Bool, canReply: Bool) -> PixelStatusReplyGestureAction {
        guard abs(y) > abs(x), abs(y) >= 58 else { return .none }
        if y < 0 { return !expanded && canReply ? .openReply : .none }
        if expanded { return .collapseReply }
        return y > 75 ? .closeStatus : .none
    }
}
