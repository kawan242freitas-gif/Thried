import SwiftUI
import UIKit

extension Conversation{
    /// A shared presentation policy for profiles and participant rows.
    /// Only real stored metadata or the explicitly local demo is eligible.
    @MainActor var localVisibleRecado:PixelChatRecado?{
        guard isPerson,blocked != true,!isUnknownSender else{return nil}
        return contactRecado ?? (id==PixelStore.incomingDemoID ? .demo:nil)
    }
}

/// Recado above an avatar: compact for short text, up to four lines for
/// longer text. The two thought dots point down to the photo.
struct PixelProfileRecadoBadge:View{
    let recado:PixelChatRecado
    @ScaledMetric(relativeTo:.caption) private var textSize:CGFloat=14
    @Environment(\.colorScheme) private var scheme
    private var tint:Color{scheme == .dark ? .black.opacity(0.32):.white.opacity(0.28)}
    private var width:CGFloat{
        let measured=(recado.display as NSString).size(withAttributes:[.font:UIFont.systemFont(ofSize:textSize)]).width
        return min(208,max(70,ceil(measured)+26))
    }
    var body:some View{
        Group{
            if #available(iOS 26.0,*){
                GlassEffectContainer(spacing:7){artwork}
            }else{artwork}
        }.accessibilityElement(children:.ignore)
            .accessibilityLabel("Recado: "+recado.display)
            .accessibilityIdentifier("profile.recado")
    }
    private var artwork:some View{
        VStack(spacing:0){
            Text(recado.display)
                .font(.system(size:textSize))
                .foregroundStyle(pixelInk)
                .multilineTextAlignment(.center)
                .lineLimit(4)
                .fixedSize(horizontal:false,vertical:true)
                .padding(.horizontal,12).padding(.vertical,10)
                .frame(width:width)
                .pixelGlass(Capsule(),tint:tint)
            Circle().fill(Color.clear).frame(width:15,height:15)
                .pixelGlass(Circle(),tint:tint).offset(x:-22,y:-4)
                .accessibilityHidden(true)
            Circle().fill(Color.clear).frame(width:6,height:6)
                .pixelGlass(Circle(),tint:tint).offset(x:-16,y:-6)
                .accessibilityHidden(true)
        }.padding(.bottom,-7)
    }
}

/// A line of recado in a member list; expiry removes only the label.
struct PixelMemberRecadoLine:View{
    let recado:PixelChatRecado?
    var body:some View{
        if let recado{
            PixelDeadlineView(deadline:recado.expiresAt){now in
                if recado.isActive(at:now){
                    Text(recado.display).font(.caption).foregroundStyle(pixelMuted)
                        .lineLimit(1).truncationMode(.tail)
                        .accessibilityLabel("Recado: "+recado.display)
                }
            }
        }
    }
}
