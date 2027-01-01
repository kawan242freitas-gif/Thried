import SwiftUI

/// Group-specific display and preference. This is a local UI restriction,
/// not transport encryption, authentication, server policy, or synchronization.
struct GroupRestrictedChatView:View {
    @EnvironmentObject private var model:PixelStore
    @Environment(\.pixelAccent) private var pixelGreen
    let id:UUID
    @AppStorage("pixel.restricted.groupIntroSeen") private var introSeen=false
    @State private var showIntro=false
    private var enabled:Bool { model.chat(id)?.groupPreferences?.restricted ?? false }

    var body:some View{
        AccountPage("Conversa restrita",right:{EmptyView()}){
            VStack(alignment:.leading,spacing:27){
                AccountCard{
                    VStack(spacing:13){
                        RestrictedChatArtwork()
                            .frame(width:112,height:87)
                            .padding(.top,5)
                        Text("Conversa restrita")
                            .font(.title3.bold())
                            .multilineTextAlignment(.center)
                            .accessibilityAddTraits(.isHeader)
                        Text("Tenha mais controle sobre o uso das informações desta conversa.")
                            .font(.body)
                            .foregroundStyle(pixelMuted)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal:false,vertical:true)
                        Button{showIntro=true}label:{
                            Text("Saiba mais")
                                .font(.body.weight(.semibold))
                                .foregroundStyle(pixelGreen)
                                .frame(minHeight:44)
                                .contentShape(Rectangle())
                        }.buttonStyle(.plain)
                    }.padding(.horizontal,22).padding(.vertical,21)
                        .frame(maxWidth:.infinity)
                }

                AccountCard{
                    Toggle(isOn:Binding(get:{enabled},set:setRestricted)){
                        Text("Conversa restrita").font(.body.weight(.medium))
                    }.tint(pixelGreen)
                        .padding(.horizontal,20).padding(.vertical,13)
                        .frame(minHeight:55)
                    AccountDivider()
                    VStack(alignment:.leading,spacing:17){
                        Text("Quando ativada, as ações disponíveis nesta demonstração são limitadas para este grupo.")
                            .font(.subheadline)
                            .foregroundStyle(pixelMuted)
                            .fixedSize(horizontal:false,vertical:true)
                        restriction(icon:.photo,title:"Salvar mídias",detail:"O compartilhamento externo e a opção local de salvar mídia ficam indisponíveis quando a restrição está ativa.")
                        restriction(icon:.document,title:"Exportar conversa",detail:"A opção de exportar esta conversa é desativada no aplicativo.")
                        restriction(icon:.chat,title:"Usar recursos de IA",detail:"O processamento por IA não está conectado nesta versão.")
                        restriction(icon:.laptop,title:"Usar dispositivos conectados",detail:"Não há sincronização nem sessões remotas neste protótipo.")
                    }.padding(.horizontal,20).padding(.vertical,18)
                }

                AccountCard{
                    HStack(alignment:.top,spacing:14){
                        AccountGlyph(icon:.lock,color:pixelMuted,size:25)
                            .foregroundStyle(pixelMuted)
                            .frame(width:32,height:35)
                            .accessibilityHidden(true)
                        VStack(alignment:.leading,spacing:7){
                            Text("Sua privacidade")
                                .font(.body.weight(.semibold))
                            Text("Esta preferência é salva apenas neste dispositivo. Não substitui criptografia de ponta a ponta, autenticação ou controles de segurança de um servidor.")
                                .font(.subheadline)
                                .foregroundStyle(pixelMuted)
                                .fixedSize(horizontal:false,vertical:true)
                        }
                        Spacer(minLength:0)
                    }.padding(20)
                }
            }.padding(.top,12).padding(.bottom,20)
        }.onAppear{
            if !introSeen {showIntro=true}
        }
        .pixelBottomSheet(isPresented:$showIntro,onDismiss:{introSeen=true}){
            GroupRestrictedIntroSheet()
        }
    }

    private func setRestricted(_ value:Bool){
        guard let chat=model.chat(id),chat.group else{return}
        var preferences=chat.groupPreferences ?? DemoGroupPreferences()
        preferences.restricted=value
        model.setGroupPreferences(id,preferences)
    }

    private func restriction(icon:RestrictedFeatureIcon,title:String,detail:String)->some View{
        HStack(alignment:.top,spacing:13){
            RestrictedFeatureGlyph(icon:icon)
                .frame(width:28,height:28)
                .accessibilityHidden(true)
            VStack(alignment:.leading,spacing:4){
                Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(pixelInk)
                Text(detail).font(.subheadline).foregroundStyle(pixelMuted)
                    .fixedSize(horizontal:false,vertical:true)
            }
            Spacer(minLength:0)
        }
    }
}

private enum RestrictedFeatureIcon{case photo,document,chat,laptop}
private struct RestrictedFeatureGlyph:View{
    var icon:RestrictedFeatureIcon
    var body:some View{
        ZStack{
            switch icon{
            case .photo:
                Canvas{context,size in
                    let w=size.width,h=size.height
                    let outline=Path(roundedRect:CGRect(x:w*0.11,y:h*0.17,width:w*0.78,height:h*0.65),cornerRadius:w*0.11)
                    let stroke=StrokeStyle(lineWidth:1.5,lineCap:.round,lineJoin:.round)
                    context.stroke(outline,with:.color(.white),style:stroke)
                    context.stroke(Path(ellipseIn:CGRect(x:w*0.25,y:h*0.29,width:w*0.15,height:h*0.15)),with:.color(.white),lineWidth:1.5)
                    var hills=Path()
                    hills.move(to:CGPoint(x:w*0.15,y:h*0.72))
                    hills.addLine(to:CGPoint(x:w*0.42,y:h*0.50))
                    hills.addLine(to:CGPoint(x:w*0.55,y:h*0.62))
                    hills.addLine(to:CGPoint(x:w*0.70,y:h*0.46))
                    hills.addLine(to:CGPoint(x:w*0.85,y:h*0.63))
                    context.stroke(hills,with:.color(.white),style:stroke)
                }
            case .document:AccountGlyph(icon:.document,size:25)
            case .chat:AccountGlyph(icon:.chat,size:25)
            case .laptop:AccountGlyph(icon:.laptop,size:25)
            }
            // Small diagonal restriction mark with dark backing separates it
            // clearly from the underlying vector, like a prohibited action.
            Path{p in
                p.move(to:CGPoint(x:3,y:25))
                p.addLine(to:CGPoint(x:25,y:3))
            }.stroke(pixelSurface(0.12),style:StrokeStyle(lineWidth:4.5,lineCap:.round))
            Path{p in
                p.move(to:CGPoint(x:3,y:25))
                p.addLine(to:CGPoint(x:25,y:3))
            }.stroke(pixelInk,style:StrokeStyle(lineWidth:1.6,lineCap:.round))
        }
    }
}
private struct RestrictedChatArtwork:View{
    // Original vector, not a copied service logo or encrypted-message claim.
    var body:some View{
        ZStack(alignment:.bottomTrailing){
            Canvas{context,size in
                let w=size.width,h=size.height
                var back=Path()
                back.addRoundedRect(in:CGRect(x:w*0.08,y:h*0.12,width:w*0.64,height:h*0.61),cornerSize:CGSize(width:w*0.17,height:w*0.17))
                context.fill(back,with:.color(Color(red:0.06,green:0.36,blue:0.24)))
                var front=Path()
                front.move(to:CGPoint(x:w*0.22,y:h*0.11))
                front.addRoundedRect(in:CGRect(x:w*0.13,y:h*0.04,width:w*0.70,height:h*0.67),cornerSize:CGSize(width:w*0.20,height:w*0.20))
                front.move(to:CGPoint(x:w*0.25,y:h*0.60))
                front.addLine(to:CGPoint(x:w*0.20,y:h*0.82))
                front.addQuadCurve(to:CGPoint(x:w*0.46,y:h*0.67),control:CGPoint(x:w*0.32,y:h*0.82))
                front.closeSubpath()
                context.fill(front,with:.color(Color(red:0.42,green:0.86,blue:0.59)))
                for i in 0..<3{
                    context.fill(Path(ellipseIn:CGRect(x:w*(0.30+CGFloat(i)*0.13),y:h*0.32,width:w*0.065,height:w*0.065)),with:.color(Color(red:0.04,green:0.20,blue:0.13)))
                }
            }
            ZStack{
                Circle().fill(Color(red:0.05,green:0.25,blue:0.15))
                Circle().strokeBorder(Color(red:0.33,green:0.76,blue:0.48),lineWidth:2)
                AccountGlyph(icon:.lock,color:Color(red:0.84,green:0.99,blue:0.83),size:29)
            }.frame(width:53,height:53)
        }.accessibilityHidden(true)
    }
}

private struct GroupRestrictedIntroSheet:View{
    @Environment(\.dismiss) private var dismiss
    @Environment(\.pixelAccent) private var pixelGreen
    @State private var showMore=false
    var body:some View{
        VStack(spacing:0){
            AccountHeader(title:"",left:.close,leftLabel:"Fechar",action:{dismiss()}){EmptyView()}.padding(.top,14)
            ScrollView{
                VStack(spacing:22){
                    RestrictedChatArtwork()
                        .frame(width:110,height:85)
                    Text("Mais controle com a conversa restrita")
                        .font(.title2.bold())
                        .multilineTextAlignment(.center)
                        .accessibilityAddTraits(.isHeader)
                    info(icon:.chat,title:"Limite o uso das mensagens",
                         detail:"As opções de exportação e compartilhamento externo disponíveis neste grupo ficam limitadas quando você ativa a preferência.")
                    info(icon:.lock,title:"Controle nesta demonstração",
                         detail:"As mudanças são locais. Ainda não há serviços de IA, dispositivos conectados, criptografia ou regras de segurança de um servidor.")
                }.padding(.horizontal,23).padding(.top,8).padding(.bottom,14)
            }.scrollIndicators(.hidden)
            VStack(spacing:10){
                AccountPrimaryButton(title:"Entendi"){dismiss()}
                Button{showMore=true}label:{
                    Text("Saiba mais").font(.body.weight(.semibold))
                        .foregroundStyle(pixelInk)
                        .frame(maxWidth:.infinity,minHeight:45)
                        .background(pixelSurface(0.24),in:Capsule())
                }.buttonStyle(.plain)
            }.padding(.horizontal,20).padding(.vertical,14)
        }.background(accountSheetBackground.ignoresSafeArea())
            .presentationDetents([.height(590),.large]).pixelBottomSheetLayout([.height(590),.large], grabber: false)
            .presentationDragIndicator(.hidden)
            .presentationCornerRadius(38)
            .alert("Sobre a conversa restrita",isPresented:$showMore){
                Button("OK",role:.cancel){}
            }message:{
                Text("A preferência pode ser ativada ou desativada nas configurações deste grupo. Limita apenas ações locais do Pixel. Não garante que outras pessoas não copiem conteúdo, nem cria proteção criptográfica.")
            }
    }
    private func info(icon:AccountIcon,title:String,detail:String)->some View{
        HStack(alignment:.top,spacing:17){
            AccountGlyph(icon:icon,color:pixelGreen,size:28)
                .frame(width:42,height:42)
                .accessibilityHidden(true)
            VStack(alignment:.leading,spacing:6){
                Text(title).font(.body.weight(.semibold))
                Text(detail).font(.subheadline).foregroundStyle(pixelMuted)
                    .fixedSize(horizontal:false,vertical:true)
            }
            Spacer(minLength:0)
        }.frame(maxWidth:.infinity,alignment:.leading)
    }
}
