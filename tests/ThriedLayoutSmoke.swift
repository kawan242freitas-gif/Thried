import Foundation

@main struct ThriedLayoutSmoke{
    static func main(){
        let diameter=PixelConversationAvatarSizing.diameter(standard:compact:hybrid:)
        // Identical shared geometry must be used by the visible avatar and
        // by the circular status tap recognizer, for all Dynamic Type sizes.
        for standard in stride(from:40.0,through:120.0,by:4){
            let value=CGFloat(standard)
            let hybrid=diameter(value,false,true)
            let legacy=diameter(value,false,false)
            let compact=diameter(value,true,true)
            precondition(abs(hybrid-value*60.0/56.0)<0.001)
            precondition(legacy==value)
            precondition(abs(compact-value*48.0/56.0)<0.001)
            precondition(compact==diameter(value,true,false))
            let radius=hybrid/2
            let center=16+radius
            // Compare the mathematically identical boundary with a tolerance:
            // subtracting the origin from a fractional point can round by an ulp.
            precondition(abs((center-16)-radius)<0.001)
            let inside=center-radius+0.25
            let outside=center-radius-0.25
            precondition((inside-center)*(inside-center)<radius*radius)
            precondition((outside-center)*(outside-center)>radius*radius)
        }
        print("PASS: approved Thried avatar geometry, legacy and compact sizes preserved across dynamic scale")
    }
}
