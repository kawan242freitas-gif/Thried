import Foundation
@main struct MarketplaceScrollSmoke {
    static func main() {
        var state = PixelMarketplaceScrollState()
        precondition(!state.collapsed)
        state.update(3, searchFocused: false)
        precondition(!state.collapsed)
        state.update(7, searchFocused: false)
        precondition(state.collapsed)
        state.update(220, searchFocused: false)
        precondition(state.collapsed)
        state.update(218, searchFocused: false)
        precondition(state.collapsed, "small jitter must not flip direction")
        state.update(212, searchFocused: false)
        precondition(!state.collapsed, "upward scroll reveals before reaching top")
        state.update(230, searchFocused: false)
        precondition(state.collapsed)
        state.update(250, searchFocused: true)
        precondition(!state.collapsed, "focused search stays accessible")
        state.update(310, searchFocused: false)
        precondition(state.collapsed)
        state.update(-10, searchFocused: false)
        precondition(!state.collapsed && state.offset == 0)
        print("PASS: search direction, hysteresis, focus and top bounce.")
    }
}
