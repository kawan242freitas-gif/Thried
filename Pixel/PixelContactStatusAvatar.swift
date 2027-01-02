import SwiftUI

enum PixelContactStatusRingState:Equatable{
    case none,unseen,seen
    var color:Color{
        switch self{
        case .none:return .clear
        case .unseen:return Color(red:0.12,green:0.80,blue:0.36)
        case .seen:return .gray
        }
    }
    var accessibilityName:String{
        switch self{
        case .none:return ""
        case .unseen:return "Status novo"
        case .seen:return "Status visualizado"
        }
    }
}

/// Shared avatar decoration. The outer frame never changes, preventing the
/// header capsule, conversation row or contact detail from reflowing when
/// a story is posted, viewed or expires.
struct PixelContactStatusAvatar:View{
    @EnvironmentObject private var model:PixelStore
    let chat:Conversation?
    var size:CGFloat
    // In the conversation header only, a viewed status loses its ring.
    // The conversation list and contact details keep the existing seen state.
    var showsViewedRing:Bool=true
    var detached=false
    private var stroke:CGFloat{min(4,max(1.5,size*0.035))}
    private var gap:CGFloat{min(3,max(1.2,size*0.025))}
    var body:some View{
        Group{
            let status=chat.map{model.contactStatusRing(for:$0.id)} ?? .none
            let ring:PixelContactStatusRingState = status == .seen && !showsViewedRing ? .none:status
            let inner=ring == .none ? size:max(1,size-2*(stroke+gap))
            ZStack{
                if detached{
                    Circle().strokeBorder(pixelMuted.opacity(0.5),lineWidth:1.5)
                }else{
                    Avatar(initials:chat?.initials ?? "?",color:chat?.color ?? 0,
                        size:inner,photoJPEG:chat?.title.hasPrefix("Minhas notas")==true ? model.profile.photoJPEG:chat?.groupPreferences?.photoJPEG)
                    if ring != .none{
                        Circle().strokeBorder(ring.color,lineWidth:stroke)
                    }
                }
            }.frame(width:size,height:size)
                .accessibilityElement(children:.ignore)
                .accessibilityLabel(ring.accessibilityName)
                .accessibilityHidden(ring == .none)
        }
    }
}
