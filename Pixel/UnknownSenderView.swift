import SwiftUI

private struct PixelSafetyPanelHeightKey:PreferenceKey{
    static var defaultValue:CGFloat=0
    static func reduce(value:inout CGFloat,nextValue:()->CGFloat){value=max(value,nextValue())}
}

// Public WhatsApp safety references define the actions and context; this dark
// Pixel treatment is original and does not imply live verification or delivery.
struct UnknownSenderPanel:View {
    @EnvironmentObject private var model:PixelStore
    @Environment(\.pixelAccent) private var accent
    let conversation:Conversation
    var maximumHeight:CGFloat=480
    var onAdd:()->Void
    var onBlock:()->Void
    var onReport:()->Void
    var onTrust:()->Void
    @State private var safetyInfo=false
    @State private var intrinsicHeight:CGFloat=272
    private var commonGroupCount:Int{
        model.conversations.filter{$0.group && $0.groupPreferences?.members.contains(conversation.id)==true}.count
    }
    // Measure the unbounded content inside the scroll view. An explicit
    // height, not a flexible max-height frame, stops the card from accepting
    // the entire chat viewport. Only accessibility/short-screen overflow scrolls.
    private var panelHeight:CGFloat{min(max(1,maximumHeight),max(1,intrinsicHeight))}
    var body:some View {
        ScrollView{
            panelContent.fixedSize(horizontal:false,vertical:true)
                .background{
                    GeometryReader{geo in Color.clear.preference(key:PixelSafetyPanelHeightKey.self,value:geo.size.height)}
                }
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollIndicators(.hidden)
        .frame(maxWidth:.infinity)
        .frame(height:panelHeight,alignment:.top)
        .onPreferenceChange(PixelSafetyPanelHeightKey.self){height in
            guard height.isFinite,height>0,abs(height-intrinsicHeight)>0.5 else{return}
            intrinsicHeight=height
        }
        .background(accountSheetBackground,in:RoundedRectangle(cornerRadius:24,style:.continuous))
        .clipShape(RoundedRectangle(cornerRadius:24,style:.continuous))
        .overlay{RoundedRectangle(cornerRadius:24,style:.continuous).strokeBorder(pixelInk.opacity(0.08),lineWidth:0.7).allowsHitTesting(false)}
        .pixelBottomSheet(isPresented:$safetyInfo){
            safetyInformation
        }
    }
    private var panelContent:some View {
        VStack(alignment:.leading,spacing:7){
            HStack(alignment:.center,spacing:11){
                Image(systemName:"person.crop.circle.badge.questionmark").font(.system(size:30,weight:.medium)).foregroundStyle(accent).frame(width:38)
                VStack(alignment:.leading,spacing:4){
                    Text("Este número não está nos seus contatos").font(.subheadline.weight(.semibold)).fixedSize(horizontal:false,vertical:true)
                    Text([conversation.demoCountry,commonGroupCount == 0 ? "Nenhum grupo em comum":"\(commonGroupCount) grupo(s) em comum"].compactMap{$0}.joined(separator:" · ")).font(.caption).foregroundStyle(pixelMuted).fixedSize(horizontal:false,vertical:true)
                }
                Spacer(minLength:0)
            }
            Text("Número fictício · demonstração local").font(.caption2).foregroundStyle(pixelMuted)
            Button{ safetyInfo=true }label:{
                Label("Ferramentas de segurança",systemImage:"shield.lefthalf.filled").font(.caption.weight(.semibold)).foregroundStyle(accent).frame(minHeight:44,alignment:.leading).contentShape(Rectangle())
            }.buttonStyle(.plain)
            HStack(spacing:8){
                action("Bloquear",color:Color(red:1,green:0.38,blue:0.42),onBlock)
                action("Denunciar",color:pixelInk,onReport)
            }
            action("Adicionar aos contatos",color:accent,onAdd)
            Button(action:onTrust){Text("Marcar como confiável").font(.caption.weight(.medium)).foregroundStyle(pixelMuted).frame(maxWidth:.infinity,minHeight:44).contentShape(Rectangle())}
                .buttonStyle(.plain)
        }
        .padding(12).frame(maxWidth:.infinity)
    }
    private var safetyInformation:some View{
            VStack(spacing:16){
                AccountHeader(title:"Ferramentas de segurança",left:.close,leftLabel:"Fechar",action:{safetyInfo=false}){EmptyView()}.padding(.top,14)
                ScrollView{VStack(alignment:.leading,spacing:18){
                    Image(systemName:"shield.lefthalf.filled").font(.system(size:56)).foregroundStyle(accent).frame(maxWidth:.infinity).accessibilityHidden(true)
                    Text("Confira antes de responder").font(.title2.weight(.semibold)).frame(maxWidth:.infinity,alignment:.center)
                    Text("Se não reconhecer o remetente, verifique a identidade da pessoa por outro meio. Evite compartilhar informações pessoais, senhas ou códigos.")
                    Text("Você pode adicionar o contato, continuar a conversa, bloquear o número ou registrar uma denúncia.")
                    Text("Demonstração local: este número e as mensagens são fictícios. Nenhuma conta foi verificada e nenhuma mensagem será enviada a terceiros.").font(.footnote).foregroundStyle(pixelMuted)
                }.padding(20)}.scrollIndicators(.hidden)
                AccountPrimaryButton(title:"OK"){safetyInfo=false}.padding(.horizontal,16).padding(.bottom,16)
            }.background(accountSheetBackground).presentationDetents([.medium,.large]).pixelBottomSheetLayout([.medium,.large], radius: 36, grabber: false).presentationCornerRadius(36).presentationDragIndicator(.hidden)
    }
    private func action(_ title:String,color:Color,_ action:@escaping()->Void)->some View{
        Button(action:action){Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(color).multilineTextAlignment(.center).padding(.horizontal,7).padding(.vertical,8).frame(maxWidth:.infinity,minHeight:44).background(pixelSurface(0.19),in:Capsule())}
            .buttonStyle(.plain)
    }
}

// Rendered in the chat when the local block state is active. All send paths
// also validate the state in PixelStore, not only the visible composer.
struct BlockedSenderBar:View {
    @Environment(\.pixelAccent) private var accent
    var onUnblock:()->Void
    var body:some View{
        VStack(spacing:8){
            Text("Você bloqueou este contato").font(.footnote).foregroundStyle(pixelMuted).multilineTextAlignment(.center)
            Button(action:onUnblock){Text("Desbloquear").font(.body.weight(.semibold)).foregroundStyle(accent).frame(maxWidth:.infinity,minHeight:42).background(pixelInk.opacity(0.08),in:Capsule())}.buttonStyle(.plain)
        }.padding(12).frame(maxWidth:.infinity).background(accountSheetBackground,in:RoundedRectangle(cornerRadius:24,style:.continuous))
    }
}
