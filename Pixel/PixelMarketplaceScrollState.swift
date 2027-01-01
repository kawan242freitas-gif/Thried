import Foundation

/// The search strip follows direction, not the absolute document offset. It
/// can therefore return halfway through a long list. Ignore tiny layout and
/// bounce fluctuations, and always leave a focused search accessible.
struct PixelMarketplaceScrollState {
    private(set) var offset: CGFloat = 0
    private(set) var collapsed = false
    private var travel: CGFloat = 0

    mutating func update(_ rawOffset: CGFloat, searchFocused: Bool) {
        let next = max(0, rawOffset)
        let delta = next - offset
        offset = next
        if searchFocused || next <= 2 {
            collapsed = false
            travel = 0
            return
        }
        guard abs(delta) >= 0.1 else { return }
        if (delta > 0 && travel < 0) || (delta < 0 && travel > 0) { travel = 0 }
        travel += delta
        if travel >= 4 {
            collapsed = true
            travel = 0
        } else if travel <= -4 {
            collapsed = false
            travel = 0
        }
    }

    mutating func reveal() {
        collapsed = false
        travel = 0
    }
}
