import SwiftUI
import UIKit

struct PixelChatRecadoAvatarKey:PreferenceKey{
    static var defaultValue:Anchor<CGRect>?=nil
    static func reduce(value:inout Anchor<CGRect>?,nextValue:()->Anchor<CGRect>?){
        if let next=nextValue(){value=next}
    }
}

/// Three fixed elements, shown with a staggered expansion. Neither the
/// header nor the history gains layout height when the glass appears.
struct PixelChatRecadoBubble:View{
    let recado:PixelChatRecado
    let avatar:CGRect
    let viewportWidth:CGFloat
    let onTap:()->Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme
    @Environment(\.pixelChatPassive) private var passive
    @ScaledMetric(relativeTo:.caption) private var textSize:CGFloat=14
    @State private var small=false
    @State private var medium=false
    @State private var capsule=false
    @State private var label=false

    private var tint:Color{scheme == .dark ? .black.opacity(0.38):.white.opacity(0.22)}
    private var placement:PixelChatRecadoPlacement{
        let measured=(recado.display as NSString).size(withAttributes:[.font:UIFont.systemFont(ofSize:textSize)]).width
        return PixelChatRecadoPlacement(avatar:avatar,viewportWidth:viewportWidth,
            desiredWidth:ceil(measured)+24,height:max(31,ceil(textSize*1.35)+12))
    }
    var body:some View{
        if passive{glass}
        else{animatedGlass}
    }
    @ViewBuilder private var glass:some View{
        Group{
            if #available(iOS 26.0,*){
                GlassEffectContainer(spacing:8){artwork}
            }else{
                artwork
            }
        }
    }
    private var animatedGlass:some View{
        glass.task(id:recado){
            var immediate=Transaction(animation:nil);immediate.disablesAnimations=true
            withTransaction(immediate){small=false;medium=false;capsule=false;label=false}
            if reduceMotion{
                withTransaction(immediate){small=true;medium=true;capsule=true;label=true}
                return
            }
            // Wait until the push transition is settled, then grow in place.
            do{try await Task.sleep(for:.milliseconds(380))}catch{return}
            guard !Task.isCancelled else{return}
            withAnimation(.easeOut(duration:0.12)){small=true}
            do{try await Task.sleep(for:.milliseconds(45))}catch{return}
            guard !Task.isCancelled else{return}
            withAnimation(.easeOut(duration:0.18)){medium=true}
            do{try await Task.sleep(for:.milliseconds(40))}catch{return}
            guard !Task.isCancelled else{return}
            withAnimation(.spring(response:0.31,dampingFraction:0.86,blendDuration:0)){capsule=true}
            do{try await Task.sleep(for:.milliseconds(75))}catch{return}
            guard !Task.isCancelled else{return}
            withAnimation(.easeOut(duration:0.15)){label=true}
        }
        .onChange(of:reduceMotion){_,enabled in
            if enabled{var t=Transaction(animation:nil);t.disablesAnimations=true;withTransaction(t){small=true;medium=true;capsule=true;label=true}}
        }
    }
    private var artwork:some View{
        let p=placement
        return ZStack(alignment:.topLeading){
            Circle().fill(Color.clear)
                .frame(width:6,height:6)
                .pixelGlass(Circle(),tint:tint)
                .scaleEffect(passive || small ? 1:0.08).opacity(passive || small ? 1:0)
                .position(p.dot)
                .allowsHitTesting(false).accessibilityHidden(true)
            Circle().fill(Color.clear)
                .frame(width:13,height:13)
                .pixelGlass(Circle(),tint:tint)
                .scaleEffect(passive || medium ? 1:0.08).opacity(passive || medium ? 1:0)
                .position(p.middle)
                .allowsHitTesting(false).accessibilityHidden(true)
            Button(action:onTap){
                Text(recado.display)
                    .font(.system(size:textSize))
                    .foregroundStyle(pixelInk)
                    .lineLimit(1).truncationMode(.tail)
                    .padding(.horizontal,12)
                    .opacity(passive || label ? 1:0)
                    .frame(width:p.capsuleWidth,height:p.capsuleHeight)
                    .pixelGlass(Capsule(),tint:tint,interactive:true)
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .scaleEffect(x:passive || capsule ? 1:0.12,y:passive || capsule ? 1:0.28,
                         anchor:UnitPoint(x:p.expansionAnchor,y:0.5))
            .opacity(passive || capsule ? 1:0)
            .position(p.capsuleCenter)
            .allowsHitTesting(label)
            .accessibilityHidden(!label)
            .accessibilityLabel("Recado: "+recado.display)
            .accessibilityHint("Responder ao recado")
            .accessibilityIdentifier("chat.recado")
        }
    }
}
