import Foundation
@main struct MarketplaceScrollSmoke {
    static func main() {
        var state=PixelMarketplaceScrollState()
        state.update(0,searchFocused:false)
        state.dragChanged(horizontal:0,vertical:-20,searchFocused:false)
        precondition(state.collapsed,"a user scroll down hides the whole strip")
        state.endDrag()
        state.update(90,searchFocused:false)
        state.update(54,searchFocused:false)
        state.update(0,searchFocused:false)
        precondition(state.collapsed,"deceleration, bounce and relayout never re-open search")
        state.dragChanged(horizontal:0,vertical:20,searchFocused:false)
        precondition(!state.collapsed,"a deliberate reverse drag shows search")
        state.endDrag()
        state.dragChanged(horizontal:40,vertical:-15,searchFocused:false)
        precondition(!state.collapsed,"horizontal gesture must not collapse search")
        state.endDrag()
        state.dragChanged(horizontal:0,vertical:-14,searchFocused:false)
        precondition(state.collapsed)
        state.update(8,searchFocused:true)
        precondition(!state.collapsed,"focused search remains reachable")
        print("PASS: intentional drag, no rebound reopening, horizontal guard, and search focus.")
    }
}
