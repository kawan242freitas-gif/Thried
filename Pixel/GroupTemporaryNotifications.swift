import SwiftUI
import Foundation

// Both routes are full-screen group-specific settings. The fixed, centered
// two-line header shares the same black background as the status bar and
// keeps the glass back button clear of long group names.
private struct GroupSettingsHeader:View {
    let title:String
    let group:String
    let onBack:()->Void
    var body:some View {
        AccountHeaderLayout {
            AccountCircleButton(icon:.back,label:"Voltar",action:onBack)
            VStack(spacing:2) {
                Text(title).font(.headline).lineLimit(2).minimumScaleFactor(0.8)
                    .foregroundStyle(pixelInk).accessibilityAddTraits(.isHeader)
                Text(group).font(.footnote).foregroundStyle(pixelMuted).lineLimit(1).truncationMode(.tail)
            }.multilineTextAlignment(.center)
            Color.clear.frame(width:44,height:44).accessibilityHidden(true)
        }.padding(.horizontal,16)
    }
}
private struct GroupSettingsPage<Content:View>:View {
    @Environment(\.dismiss) private var dismiss
    let title:String
    let group:String
    let content:Content
    @State private var offset:CGFloat=0
    @State private var headerHeight:CGFloat=54
    init(title:String,group:String,@ViewBuilder content:()->Content) {
        self.title=title;self.group=group;self.content=content()
    }
    var body:some View {
        GeometryReader{geo in
            let top=geo.safeAreaInsets.top
            ZStack(alignment:.top){
                pixelBackground.ignoresSafeArea()
                ScrollView{
                    VStack(spacing:0){
                        Color.clear.frame(height:top+headerHeight)
                            .background{GeometryReader{g in
                                Color.clear.preference(key:PixelOffsetKey.self,value:-g.frame(in:.named("group-settings-scroll")).minY)
                            }}
                        VStack(alignment:.leading,spacing:0){content}
                            .padding(.horizontal,16).padding(.bottom,32)
                    }
                }
                .coordinateSpace(name:"group-settings-scroll")
                .modifier(PixelAccountScrollTracking(offset:$offset))
                .scrollIndicators(.hidden)
                .scrollBounceBehavior(.always,axes:.vertical)
                VStack(spacing:0){
                    Color.clear.frame(height:top)
                    GroupSettingsHeader(title:title,group:group,onBack:{dismiss()})
                        .background{GeometryReader{g in
                            Color.clear.preference(key:AccountHeaderHeightKey.self,value:g.size.height)
                        }}
                }
                .background{PixelScrollHeaderBackdrop(offset:offset,base:pixelBackground)}
                .zIndex(1)
            }
            .onPreferenceChange(AccountHeaderHeightKey.self){headerHeight=$0}
            .ignoresSafeArea(.container,edges:.top)
        }
        .background(pixelBackground.ignoresSafeArea())
        .toolbar(.hidden,for:.navigationBar).toolbar(.hidden,for:.tabBar)
    }
}

// A distinct group preview illustration drawn directly with scalable vector
// geometry; no raster screenshots or external assets are used.
private struct GroupTemporaryArtwork:View {
    @Environment(\.pixelAccent) private var accent
    var body:some View {
        Canvas { context,size in
            var c=context
            c.scaleBy(x:size.width/112,y:size.height/112)
            c.fill(Path(ellipseIn:CGRect(x:5,y:5,width:102,height:102)),with:.color(accent.opacity(0.10)))
            let stroke=StrokeStyle(lineWidth:2.8,lineCap:.round,lineJoin:.round)
            var bubble=Path()
            bubble.move(to:CGPoint(x:15,y:40))
            bubble.addQuadCurve(to:CGPoint(x:29,y:25),control:CGPoint(x:15,y:25))
            bubble.addLine(to:CGPoint(x:64,y:25))
            bubble.addQuadCurve(to:CGPoint(x:79,y:40),control:CGPoint(x:79,y:25))
            bubble.addLine(to:CGPoint(x:79,y:62))
            bubble.addQuadCurve(to:CGPoint(x:64,y:77),control:CGPoint(x:79,y:77))
            bubble.addLine(to:CGPoint(x:35,y:77))
            bubble.addLine(to:CGPoint(x:20,y:89))
            bubble.addLine(to:CGPoint(x:21,y:75))
            bubble.addQuadCurve(to:CGPoint(x:15,y:65),control:CGPoint(x:15,y:71))
            bubble.closeSubpath()
            c.fill(bubble,with:.color(accent.opacity(0.16)))
            c.stroke(bubble,with:.color(accent),style:stroke)
            for x in [29.0,40.0,51.0] {
                c.fill(Path(ellipseIn:CGRect(x:x-2,y:49,width:4,height:4)),with:.color(accent))
            }
            let clock=Path(ellipseIn:CGRect(x:56,y:52,width:45,height:45))
            c.fill(clock,with:.color(pixelBackground))
            c.stroke(clock,with:.color(accent),style:StrokeStyle(lineWidth:2.6,lineCap:.round,dash:[2.5,4.5]))
            var arc=Path()
            arc.addArc(center:CGPoint(x:78.5,y:74.5),radius:22.5,startAngle:.degrees(-89),endAngle:.degrees(42),clockwise:false)
            c.stroke(arc,with:.color(accent),style:stroke)
            var hand=Path()
            hand.move(to:CGPoint(x:78.5,y:62))
            hand.addLine(to:CGPoint(x:78.5,y:74.5))
            hand.addLine(to:CGPoint(x:87.5,y:79.5))
            c.stroke(hand,with:.color(accent),style:stroke)
            var crown=Path()
            crown.move(to:CGPoint(x:75,y:47));crown.addLine(to:CGPoint(x:82,y:47))
            c.stroke(crown,with:.color(accent),style:stroke)
        }.frame(width:112,height:112).accessibilityHidden(true)
    }
}

struct GroupTemporaryView:View {
    @EnvironmentObject private var model:PixelStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.pixelAccent) private var accent
    @AppStorage("pixel.temporary.duration") private var defaultDuration="Desativada"
    let id:UUID
    private let durations=["Desativada","24 horas","7 dias","90 dias"]
    private var prefs:DemoGroupPreferences { model.chat(id)?.groupPreferences ?? DemoGroupPreferences() }
    private var title:String { model.chat(id)?.title ?? "Grupo" }
    var body:some View {
        GroupSettingsPage(title:"Mensagens temporárias",group:title) {
            VStack(spacing:13) {
                GroupTemporaryArtwork()
                Text("Mensagens temporárias")
                    .font(.title2.weight(.semibold)).multilineTextAlignment(.center)
                Text("Escolha uma duração para as novas mensagens temporárias deste grupo.")
                    .font(.body).foregroundStyle(pixelMuted).multilineTextAlignment(.center)
                    .fixedSize(horizontal:false,vertical:true)
            }.frame(maxWidth:.infinity).padding(.horizontal,14).padding(.top,26).padding(.bottom,31)
            AccountSectionLabel(title:"Duração").accessibilityAddTraits(.isHeader)
            AccountCard {
                ForEach(durations,id:\.self){ option in
                    Button{save(option)}label:{AccountChoiceRow(title:option,selected:prefs.duration==option)}
                        .buttonStyle(.plain)
                        .accessibilityValue(prefs.duration==option ? "Selecionada":"Não selecionada")
                    if option != durations.last {AccountDivider()}
                }
            }
            AccountNote(text:"A duração é uma preferência local. Nesta demonstração, nenhuma mensagem é removida automaticamente.")
                .padding(.top,4)
            NavigationLink {
                AccountChoicePage(title:"Duração padrão",heading:"Duração",options:durations,
                                  selected:$defaultDuration,note:"Esta preferência é usada apenas na demonstração de novas conversas. Nenhuma mensagem é apagada automaticamente.",keepTab:false).modifier(PixelGroupTabHidden())
            } label:{
                AccountCard {
                    VStack(alignment:.leading,spacing:3) {
                        HStack {
                            Text("Definir uma duração padrão").font(.body).foregroundStyle(accent)
                                .fixedSize(horizontal:false,vertical:true)
                            Spacer(minLength:8)
                            AccountGlyph(icon:.chevron,color:pixelMuted,size:16)
                        }
                        Text("Para novas conversas").font(.footnote).foregroundStyle(pixelMuted)
                    }.padding(.horizontal,20).padding(.vertical,12).frame(minHeight:51)
                }
            }.buttonStyle(.plain).padding(.top,29)
            AccountNote(text:"A duração padrão é independente da configuração deste grupo.")
        }.onChange(of:model.chat(id)==nil){_,gone in if gone {dismiss()}}
    }
    private func save(_ duration:String) {
        guard let chat=model.chat(id),chat.group else{return}
        var p=chat.groupPreferences ?? DemoGroupPreferences()
        p.duration=duration
        model.setGroupPreferences(id,p)
    }
}

struct GroupNotificationsView:View {
    @EnvironmentObject private var model:PixelStore
    @Environment(\.dismiss) private var dismiss
    let id:UUID
    @State private var active:GroupNotificationSheet?
    private var prefs:DemoGroupPreferences {model.chat(id)?.groupPreferences ?? DemoGroupPreferences()}
    private var title:String {model.chat(id)?.title ?? "Grupo"}
    private var messageMute:String {prefs.muteMessages ?? (model.chat(id)?.muted==true ? "Sempre":"Desativada")}
    private var callMute:String {prefs.muteCalls ?? "Desativada"}
    private var notify:String {prefs.notifyScope ?? "Tudo"}
    private var alertTone:String {prefs.alertTone ?? "Nota (Padrão)"}
    private var callTone:String {prefs.callTone ?? "Padrão"}

    var body:some View {
        GroupSettingsPage(title:"Notificações",group:title) {
            AccountSectionLabel(title:"Mensagens").padding(.top,32).accessibilityAddTraits(.isHeader)
            AccountCard {
                row("Silenciar notificações",value:muteLabel(messageMute),sheet:.muteMessages)
                AccountDivider()
                row("Notificar",value:notify,sheet:.scope)
                AccountDivider()
                row("Toque de alerta",value:alertTone,sheet:.alertTone)
            }
            AccountSectionLabel(title:"Ligações").padding(.top,34).accessibilityAddTraits(.isHeader)
            AccountCard {
                row("Silenciar notificações",value:muteLabel(callMute),sheet:.muteCalls)
                AccountDivider()
                row("Toque",value:callTone,sheet:.callTone)
            }
            AccountNote(text:"Configurações salvas somente para este grupo. Notificações, ligações, prazos e sons ainda não estão conectados.")
                .padding(.top,5)
        }.pixelBottomSheet(item:$active){ sheet in
            switch sheet {
            case .scope:
                GroupNotifyScopeSheet(selection:notify){value in update{$0.notifyScope=value}}
            case .muteMessages:
                GroupMuteChoiceSheet(isCall:false,current:messageMute){value in
                    update{$0.muteMessages=value}
                    let desired=value != "Desativada"
                    if let chat=model.chat(id),(chat.muted==true) != desired {model.toggleMute(id)}
                }
            case .muteCalls:
                GroupMuteChoiceSheet(isCall:true,current:callMute){value in update{$0.muteCalls=value}}
            case .alertTone:
                GroupToneChoiceSheet(isCall:false,current:alertTone){value in update{$0.alertTone=value}}
            case .callTone:
                GroupToneChoiceSheet(isCall:true,current:callTone){value in update{$0.callTone=value}}
            }
        }.onChange(of:model.chat(id)==nil){_,gone in if gone {dismiss()}}
    }
    private func muteLabel(_ state:String)->String {state=="Desativada" ? "Desativada":state}
    private func row(_ title:String,value:String,sheet:GroupNotificationSheet)->some View {
        Button{active=sheet}label:{AccountRow(title:title,value:value)}.buttonStyle(.plain)
    }
    private func update(_ edit:(inout DemoGroupPreferences)->Void) {
        guard let chat=model.chat(id),chat.group else{return}
        var p=chat.groupPreferences ?? DemoGroupPreferences()
        edit(&p);model.setGroupPreferences(id,p)
    }
}
private enum GroupNotificationSheet:String,Identifiable {
    case scope,muteMessages,muteCalls,alertTone,callTone
    var id:String{rawValue}
}

// Rounded contextual sheets use an unambiguous selected white circle, and
// close with the right-hand glass X as in the group settings references.
private struct GroupSettingsWhiteCheck:View {
    let selected:Bool
    var body:some View {
        ZStack {
            if selected {
                Circle().fill(.white).frame(width:24,height:24)
                AccountGlyph(icon:.check,color:.black,size:15)
            }else{
                Circle().strokeBorder(pixelMuted,lineWidth:1.3).frame(width:24,height:24)
            }
        }.frame(width:26,height:26).accessibilityHidden(true)
    }
}
private struct GroupNotifyScopeSheet:View {
    @Environment(\.dismiss) private var dismiss
    let selection:String
    let onSelect:(String)->Void
    private let choices=[
        ("Tudo","Receba notificações de todas as novas mensagens."),
        ("Destaques","Receba notificações de menções a você, respostas às suas mensagens e outros destaques.")
    ]
    var body:some View {
        VStack(spacing:0) {
            AccountHeader(title:"Notificar",left:nil,action:{}) {
                AccountCircleButton(icon:.close,label:"Fechar"){dismiss()}
            }.padding(.top,13)
            ScrollView {
                AccountCard(sheet:true) {
                    ForEach(choices,id:\.0) { choice in
                        Button{onSelect(choice.0);dismiss()}label:{
                            HStack(alignment:.center,spacing:15) {
                                VStack(alignment:.leading,spacing:5) {
                                    Text(choice.0).font(.body.weight(.semibold))
                                    Text(choice.1).font(.footnote).foregroundStyle(pixelMuted).fixedSize(horizontal:false,vertical:true)
                                }
                                Spacer(minLength:8)
                                GroupSettingsWhiteCheck(selected:selection==choice.0)
                            }.padding(.horizontal,20).padding(.vertical,14).frame(minHeight:64).contentShape(Rectangle())
                        }.buttonStyle(.plain).accessibilityValue(selection==choice.0 ? "Selecionada":"Não selecionada")
                        if choice.0 != choices.last?.0 {AccountDivider()}
                    }
                }.padding(.horizontal,16).padding(.top,16)
                AccountNote(text:"Preferência de demonstração local; nenhum alerta real é enviado.").padding(.top,6)
            }.scrollIndicators(.hidden)
        }.background(accountSheetBackground).presentationDetents([.height(320),.large]).pixelBottomSheetLayout([.height(320),.large], grabber: false)
            .presentationCornerRadius(38).presentationDragIndicator(.hidden)
    }
}
private struct GroupMuteChoiceSheet:View {
    @Environment(\.dismiss) private var dismiss
    let isCall:Bool
    let current:String
    let onSelect:(String)->Void
    private var options:[String] {current=="Desativada" ? ["8 horas","1 semana","Sempre"]:["Desativada","8 horas","1 semana","Sempre"]}
    var body:some View {
        VStack(spacing:0) {
            AccountHeader(title:isCall ? "Silenciar ligações":"Silenciar notificações",left:nil,action:{}) {
                AccountCircleButton(icon:.close,label:"Fechar"){dismiss()}
            }.padding(.top,13)
            ScrollView {
                VStack(alignment:.leading,spacing:16) {
                    Text(isCall
                         ? "Escolha por quanto tempo deseja silenciar as notificações de ligações deste grupo."
                         : "Escolha por quanto tempo deseja silenciar as notificações de novas mensagens deste grupo. Os outros membros não serão avisados.")
                    .font(.body).foregroundStyle(pixelMuted).fixedSize(horizontal:false,vertical:true)
                    .padding(.horizontal,13)
                    AccountCard(sheet:true) {
                        ForEach(options,id:\.self) { option in
                            Button{onSelect(option);dismiss()}label:{
                                HStack {
                                    Text(option=="Desativada" ? "Reativar notificações":option)
                                        .font(.body).fixedSize(horizontal:false,vertical:true)
                                    Spacer(minLength:10)
                                    if current==option {GroupSettingsWhiteCheck(selected:true)}
                                }.padding(.horizontal,20).padding(.vertical,12).frame(minHeight:51).contentShape(Rectangle())
                            }.buttonStyle(.plain).accessibilityValue(current==option ? "Selecionada":"")
                            if option != options.last {AccountDivider()}
                        }
                    }
                    AccountNote(text:"O prazo é salvo localmente, sem temporizador real nesta versão.")
                }.padding(16)
            }.scrollIndicators(.hidden)
        }.background(accountSheetBackground)
            // The reference is approximately 418 pt including the bottom
            // safe area. SwiftUI adds that inset to this fixed 384 pt detent.
            .presentationDetents([.height(384)]).pixelBottomSheetLayout([.height(384)], grabber: false)
            .presentationContentInteraction(.scrolls)
            .presentationCornerRadius(38).presentationDragIndicator(.hidden)
    }
}

// A local, silent visualization is explicitly distinguished from playback.
// No recordings or music are downloaded or synthesized, and selection here
// never creates a Pixel Plus subscription, purchase, or real system ringtone.
private struct GroupToneChoiceSheet:View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.pixelAccent) private var accent
    let isCall:Bool
    let current:String
    let onSave:(String)->Void
    @State private var draft=""
    @State private var previewed:String?
    @State private var toneScrollOffset:CGFloat=0
    @State private var toneHeaderHeight:CGFloat=67
    private let alert=["Nenhum","Nota (Padrão)","Acorde","Aurora","Bambu","Chaves","Círculos","Concluído","Entrada","Olá","Pipoca","Pulso","Sintetizador"]
    private let classic=["Boing","Harpa","Sino","Tempo passando","Tom triplo","Vidro","Xilofone"]
    private let premium=["Flutuante","Ritmo","Ondas","Aventura","Percussão","Sussurro","Elétrico","Prado","Bolhas","Carnaval"]
    var body:some View {
        ZStack(alignment:.top) {
            ScrollView {
                VStack(spacing:0){
                    Color.clear.frame(height:toneHeaderHeight)
                        .background{GeometryReader{g in
                            Color.clear.preference(key:PixelOffsetKey.self,value:-g.frame(in:.named("group-tone-scroll")).minY)
                        }}
                    VStack(alignment:.leading,spacing:25) {
                    toneSection(isCall ? "Toques":"Alertas",values:isCall ? ["Padrão","Nenhum (silencioso)"]:alert)
                    if !isCall {toneSection("Clássicos",values:classic)}
                    VStack(alignment:.leading,spacing:0) {
                        HStack(spacing:7) {
                            AccountGlyph(icon:.diamond,color:accent,size:20)
                            Text("Toques adicionais").font(.headline).foregroundStyle(pixelMuted)
                        }.padding(.horizontal,20).padding(.bottom,9)
                        AccountCard(sheet:true) {
                            ForEach(premium,id:\.self) {tone in
                                premiumRow(tone)
                                if tone != premium.last {AccountDivider(leading:62)}
                            }
                        }
                        AccountNote(text:"Escolha uma opção de demonstração. As prévias são visuais e silenciosas.")
                    }
                    }.padding(.horizontal,16).padding(.top,22).padding(.bottom,24)
                }
            }
            .coordinateSpace(name:"group-tone-scroll")
            .modifier(PixelAccountScrollTracking(offset:$toneScrollOffset))
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.always,axes:.vertical)
            AccountHeader(title:isCall ? "Toque":"Toque de alerta",left:.close,leftLabel:"Cancelar",action:{dismiss()}) {
                AccountPill(text:"Salvar",color:accent){onSave(draft);dismiss()}
            }.padding(.top,13)
                .background{GeometryReader{g in
                    Color.clear.preference(key:AccountHeaderHeightKey.self,value:g.size.height)
                }}
                .background{PixelScrollHeaderBackdrop(offset:toneScrollOffset,base:accountSheetBackground)}
                .zIndex(1)
        }
        .onPreferenceChange(AccountHeaderHeightKey.self){toneHeaderHeight=$0}
        .background(accountSheetBackground).presentationDetents([.large]).presentationCornerRadius(38)
            .presentationDragIndicator(.hidden).onAppear{draft=current}
    }
    private func toneSection(_ title:String,values:[String])->some View {
        VStack(spacing:0) {
            AccountSectionLabel(title:title)
            AccountCard(sheet:true) {
                ForEach(values,id:\.self) {tone in
                    Button{draft=tone;previewed=nil}label:{AccountChoiceRow(title:tone,selected:draft==tone)}
                        .buttonStyle(.plain).accessibilityValue(draft==tone ? "Selecionado":"Não selecionado")
                    if tone != values.last {AccountDivider()}
                }
            }
        }
    }
    private func premiumRow(_ tone:String)->some View {
        VStack(spacing:0) {
            HStack(spacing:5) {
                Button {
                    previewed=previewed==tone ? nil:tone
                } label:{
                    ZStack {
                        Circle().fill(pixelSurface(0.27)).frame(width:34,height:34)
                        GroupTonePreviewGlyph(stop:previewed==tone).fill(.white).frame(width:14,height:14)
                    }.frame(width:44,height:44).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityLabel((previewed==tone ? "Fechar prévia visual de ":"Prévia visual de ")+tone)
                Button{draft=tone}label:{
                    HStack {
                        Text(tone).font(.body)
                        Spacer(minLength:8)
                        if draft==tone {AccountGlyph(icon:.check,color:accent,size:21)}
                    }.frame(maxWidth:.infinity,minHeight:51).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityValue(draft==tone ? "Selecionado":"Não selecionado")
            }.padding(.horizontal,13)
            if previewed==tone {
                HStack(spacing:7) {
                    HStack(spacing:3) {
                        ForEach(0..<12,id:\.self){i in Capsule().fill(accent).frame(width:2,height:CGFloat([8,14,20,11,16,7][i%6]))}
                    }.accessibilityHidden(true)
                    Text("Prévia visual, sem áudio").font(.footnote).foregroundStyle(pixelMuted)
                }.frame(maxWidth:.infinity,alignment:.leading).padding(.leading,63).padding(.bottom,10)
            }
        }
    }
}
private struct GroupTonePreviewGlyph:Shape {
    let stop:Bool
    func path(in rect:CGRect)->Path {
        if stop{return Path(roundedRect:rect.insetBy(dx:1,dy:1),cornerRadius:2)}
        var p=Path();p.move(to:CGPoint(x:rect.minX+2,y:rect.minY))
        p.addLine(to:CGPoint(x:rect.maxX,y:rect.midY));p.addLine(to:CGPoint(x:rect.minX+2,y:rect.maxY))
        p.closeSubpath();return p
    }
}
