import Foundation

@main struct AttachmentGestureSmoke{
    static func main(){
        let panel=PixelPanelStops(compact:318,available:780,viewport:850)
        // Every direction and velocity starting in photos or albums must
        // leave the open card's size unchanged, even at the top or bottom.
        for level:PixelPanelStops.Level in [.middle,.full]{
            for dx in stride(from:-180.0,through:180.0,by:15){
                for dy in stride(from:-720.0,through:720.0,by:15){
                    precondition(!PixelPanelStops.captures(level,dx:dx,dy:dy,header:false))
                }
            }
        }
        precondition(PixelPanelStops.captures(.compact,dx:0,dy:-100,header:false))
        precondition(PixelPanelStops.captures(.middle,dx:0,dy:-100,header:true))
        precondition(PixelPanelStops.captures(.middle,dx:0,dy:100,header:true))
        precondition(PixelPanelStops.captures(.full,dx:0,dy:100,header:true))
        precondition(!PixelPanelStops.captures(.full,dx:0,dy:-100,header:true))
        precondition(!PixelPanelStops.captures(.middle,dx:100,dy:30,header:true))
        precondition(panel.destination(.middle,dy:-100,predicted:-140) == .full)
        precondition(panel.destination(.full,dy:100,predicted:140) == .middle)
        precondition(panel.destination(.middle,dy:100,predicted:140) == .compact)
        print("PASS: open gallery body never captures vertical/horizontal drag; header detents and compact shortcuts preserved")
    }
}
