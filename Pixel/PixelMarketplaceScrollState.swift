import Foundation

/// Only actual finger travel changes the search state. Scroll offsets still
/// drive backdrop intensity, but deceleration, bounce, layout and keyboard
/// changes cannot misrepresent the user's scrolling direction.
struct PixelMarketplaceScrollState {
    private(set) var offset:CGFloat=0
    private(set) var collapsed=false
    private var previousTranslation:CGFloat=0
    private var travel:CGFloat=0
    private var verticalDrag=false

    mutating func update(_ rawOffset:CGFloat,searchFocused:Bool){
        offset=max(0,rawOffset)
        if searchFocused{reveal()}
    }

    mutating func dragChanged(horizontal:CGFloat,vertical:CGFloat,searchFocused:Bool){
        if searchFocused{reveal();return}
        if !verticalDrag{
            guard abs(vertical)>=5,abs(vertical)>abs(horizontal)*1.15 else{return}
            verticalDrag=true
        }
        let delta=vertical-previousTranslation
        previousTranslation=vertical
        guard abs(delta)>=0.1 else{return}
        if (delta>0 && travel<0) || (delta<0 && travel>0){travel=0}
        travel+=delta
        if travel<=(-6){collapsed=true;travel=0}
        else if travel>=6{collapsed=false;travel=0}
    }

    mutating func endDrag(){
        previousTranslation=0
        travel=0
        verticalDrag=false
    }

    mutating func reveal(){
        collapsed=false
        endDrag()
    }
}
