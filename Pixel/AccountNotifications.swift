import SwiftUI

struct AccountToggle:View {
    @Environment(\.pixelAccent) private var pixelGreen
    
    var title:String; @Binding var value:Bool
    var body:some View{Toggle(isOn:$value){Text(title).font(.body)}.tint(pixelGreen).padding(.horizontal,20).padding(.vertical,10).frame(minHeight:51)}
}
struct AccountChoiceRow:View {
    @Environment(\.pixelAccent) private var pixelGreen
    
    var title:String;var selected:Bool
    var body:some View{HStack{Text(title).font(.body).fixedSize(horizontal:false,vertical:true);Spacer(minLength:10);if selected{AccountGlyph(icon:.check,color:pixelGreen,size:21)}}.padding(.horizontal,20).padding(.vertical,8).frame(minHeight:51).contentShape(Rectangle())}
}
struct AccountChoicePage:View {
    var title:String;var heading:String?=nil;var options:[String];@Binding var selected:String;var note:String?=nil;var keepTab=true;var headerTopPadding:CGFloat=0
    var body:some View{AccountPage(title,keepTab:keepTab,headerTopPadding:headerTopPadding,right:{EmptyView()}){if let heading{AccountSectionLabel(title:heading)};AccountCard{ForEach(options,id:\.self){x in Button{selected=x}label:{AccountChoiceRow(title:x,selected:selected==x)}.buttonStyle(.plain);if x != options.last{AccountDivider()}}};if let note{AccountNote(text:note)}}}
}
struct AccountNotificationGroup:View {
    let title:String
    @AppStorage private var show:Bool
    @AppStorage private var reactions:Bool
    @AppStorage private var sound:String
    @State private var sheet=false
    init(_ title:String,key:String){self.title=title;_show=AppStorage(wrappedValue:true,"pixel.notif."+key+".show");_reactions=AppStorage(wrappedValue:true,"pixel.notif."+key+".reactions");_sound=AppStorage(wrappedValue:"Nota (Padrão)","pixel.notif."+key+".sound")}
    var body:some View{VStack(spacing:0){AccountSectionLabel(title:title);AccountCard{AccountToggle(title:"Mostrar notificações",value:$show);AccountDivider();Button{sheet=true}label:{AccountRow(title:"Som",value:sound=="Nota (Padrão)" ? "Nota":sound)}.buttonStyle(.plain);AccountDivider();AccountToggle(title:"Notificações de reações",value:$reactions)}}.sheet(isPresented:$sheet){AccountSoundSheet(selection:$sound)}}
}
struct AccountNotificationsView:View{
    @EnvironmentObject private var model:PixelStore
    @AppStorage("pixel.notif.reminders") private var reminders=true
    @AppStorage("pixel.notif.preview") private var preview=true
    @AppStorage("pixel.notif.email") private var email=false
    @AppStorage("pixel.notif.badge") private var badge="Limpa quando você confere todas as mensagens e ligações"
    @AppStorage("pixel.notif.style") private var style="Banners"
    @AppStorage("pixel.notif.ringtone") private var ringtone="Padrão"
    @State private var ring=false
    @State private var reset=false
    @State private var plus=false
    @State private var revision=0
    var body:some View{AccountPage("Notificações",keepTab:true,right:{EmptyView()}){
        AccountCard{PixelNotificationPermissionRow()}.padding(.top,35)
        AccountNote(text:"A permissão é do sistema do iPhone. O Pixel ainda não possui servidor de notificações; autorizar não ativa o recebimento de mensagens ou ligações.")
        NavigationLink{AccountMutedView()}label:{AccountCard{AccountRow(title:"Silenciadas ou arquivadas",icon:.notification,subtitle:"Você não receberá essas notificações.",value:"\(model.conversations.filter{($0.archived || $0.muted == true) && $0.locked != true}.count)")}}.buttonStyle(.plain).padding(.top,35)
        AccountNotificationGroup("Notificações de mensagens",key:"messages").id("messages-\(revision)").padding(.top,26)
        AccountNotificationGroup("Notificações de grupos",key:"groups").id("groups-\(revision)").padding(.top,26)
        AccountNotificationGroup("Notificações de atualizações de status",key:"status").id("status-\(revision)").padding(.top,26)
        NavigationLink{AccountFocusView()}label:{AccountCard{AccountRow(title:"Horários de foco",value:"◆")}}.buttonStyle(.plain).padding(.top,35)
        AccountNote(text:"Defina quando você deseja receber notificações e ver certas conversas na aba Conversas.")
        AccountSectionLabel(title:"Ligações").padding(.top,15)
        Button{ring=true}label:{AccountCard{AccountRow(title:"Toque",value:"◆")}}.buttonStyle(.plain);AccountNote(text:"Personalize seu toque (prévia).")
        AccountCard{AccountToggle(title:"Lembretes",value:$reminders)}.padding(.top,24);AccountNote(text:"Receba lembretes de mensagens, ligações e atualizações de status que você ainda não viu.")
        AccountSectionLabel(title:"Notificações na tela inicial").padding(.top,15)
        NavigationLink{AccountBadgeView()}label:{AccountCard{AccountRow(title:"Contagem no ícone do app",subtitle:badge)}}.buttonStyle(.plain)
        NavigationLink{AccountInAppNotificationView()}label:{AccountCard{AccountRow(title:"Notificações no app",subtitle:style+", Sons, Vibrar")}}.buttonStyle(.plain).padding(.top,35)
        AccountCard{AccountToggle(title:"Mostrar prévia",value:$preview)}.padding(.top,35);AccountNote(text:"Uma prévia das mensagens será exibida nas notificações.")
        AccountCard{AccountToggle(title:"Lembretes por email",value:$email)}.padding(.top,24);AccountNote(text:"Receba lembretes do que você pode ter perdido, como mensagens ou ligações.")
        Button{reset=true}label:{AccountCard{AccountRow(title:"Redefinir configurações de notificação",arrow:false,color:.red)}}.buttonStyle(.plain).padding(.top,24)
        AccountNote(text:"Os banners de mensagens simuladas funcionam no app. Notificações do servidor, sons e emails reais ainda não estão conectados.")
    }.sheet(isPresented:$ring){AccountSoundSheet(selection:$ringtone,ringtone:true)}.confirmationDialog("Redefinir configurações de notificação?",isPresented:$reset,titleVisibility:.visible){Button("Redefinir",role:.destructive){for k in UserDefaults.standard.dictionaryRepresentation().keys where k.hasPrefix("pixel.notif."){UserDefaults.standard.removeObject(forKey:k)};reminders=true;preview=true;email=false;badge="Limpa quando você confere todas as mensagens e ligações";style="Banners";ringtone="Padrão";revision+=1};Button("Cancelar",role:.cancel){}}}
}
struct AccountSoundSheet:View{
    @Environment(\.pixelAccent) private var pixelGreen
    
    @Environment(\.dismiss) private var dismiss
    @Binding var selection:String
    var ringtone=false
    @State private var draft=""
    @State private var plus=false
    private let tones=["Nenhum","Nota (Padrão)","Acorde","Aurora","Bambu","Chaves","Círculos","Concluído","Entrada","Olá","Pipoca","Pulso","Sintetizador"]
    private let classic=["Boing","Harpa","Sino","Tempo passando","Tom triplo","Vidro","Xilofone"]
    private let premium=["Flutuante","Ritmo","Ondas","Aventura","Percussão","Sussurro","Elétrico","Prado","Bolhas","Carnaval"]
    var body:some View{VStack(spacing:0){AccountHeader(title:ringtone ? "Toque":"Som",left:.close,leftLabel:"Cancelar",action:{dismiss()}){AccountPill(text:"Salvar",color:ringtone ? pixelGreen:.white){selection=draft;dismiss()}}.padding(.top,10).background{PixelHeaderBackdropSurface()};ScrollView{VStack(spacing:24){VStack(spacing:0){if !ringtone{AccountSectionLabel(title:"Alerta")};choices(ringtone ? ["Padrão","Nenhum (silencioso)"]:tones)};if ringtone{VStack(spacing:0){AccountSectionLabel(title:"Toques adicionais");AccountCard(sheet:true){ForEach(premium,id:\.self){x in Button{plus=true}label:{AccountRow(title:x,icon:.arrow,arrow:false,circular:true)}.buttonStyle(.plain);if x != premium.last{AccountDivider(leading:70)}}}}}else{VStack(spacing:0){AccountSectionLabel(title:"Clássicos");choices(classic)}}}.padding(16).padding(.top,ringtone ? 25:0)}.scrollIndicators(.hidden);if ringtone{AccountNote(text:"Escolha um toque de demonstração.",centered:true);AccountPrimaryButton(title:"Mais opções de personalização",icon:.diamond){plus=true}.padding(16)}}.background(accountSheetBackground).presentationCornerRadius(38).onAppear{draft=selection}.sheet(isPresented:$plus){AccountCustomizationPreview()}}
    private func choices(_ values:[String])->some View{AccountCard(sheet:true){ForEach(values,id:\.self){x in Button{draft=x}label:{HStack(spacing:12){AccountGlyph(icon:.check,color:draft==x ? pixelGreen:.clear,size:16);Text(x).font(.system(size:17));Spacer()}.padding(.horizontal,20).frame(height:51).contentShape(Rectangle())}.buttonStyle(.plain);if x != values.last{AccountDivider(leading:44)}}}}
}
struct AccountInAppNotificationView:View{
    @Environment(\.pixelAccent) private var pixelGreen
    
    @AppStorage("pixel.notif.style") private var style="Banners"
    @AppStorage("pixel.notif.soundInApp") private var sounds=true
    @AppStorage("pixel.notif.vibration") private var vibration=true
    var body:some View{AccountPage("Notificações no app",keepTab:true,right:{EmptyView()}){
        AccountSectionLabel(title:"Estilo do Alerta")
        AccountCard{HStack(spacing:12){ForEach(["Nenhum","Banners","Alertas"],id:\.self){x in Button{style=x}label:{VStack(spacing:8){ZStack(alignment:x=="Banners" ? .top:.center){RoundedRectangle(cornerRadius:9).strokeBorder(style==x ? pixelGreen:pixelMuted,lineWidth:2.5).frame(width:42,height:86).overlay(alignment:.top){Capsule().fill(style==x ? pixelGreen:pixelMuted).frame(width:14,height:3).padding(.top,5)};if x != "Nenhum"{RoundedRectangle(cornerRadius:3).fill(style==x ? pixelGreen:pixelMuted).frame(width:30,height:x=="Banners" ? 9:18).padding(.top,x=="Banners" ? 10:0)}};Text(x).font(.system(size:13,weight:style==x ? .semibold:.regular)).foregroundStyle(style==x ? .black:.white).padding(.horizontal,10).padding(.vertical,6).background(style==x ? pixelGreen:.clear,in:Capsule())}.frame(maxWidth:.infinity)}.buttonStyle(.plain)}}.padding(.vertical,30).padding(.horizontal,12)}
        AccountNote(text:"Os alertas requerem uma ação antes de continuar. Os banners aparecem no topo da tela e desaparecem automaticamente.")
        AccountCard{AccountToggle(title:"Sons",value:$sounds);AccountDivider();AccountToggle(title:"Vibrar",value:$vibration)}.padding(.top,24)
    }}
}
struct AccountBadgeView:View{
    @Environment(\.pixelAccent) private var pixelGreen
    
    @AppStorage("pixel.notif.badge") private var badge="Limpa quando você confere todas as mensagens e ligações"
    let options=["Limpa quando você confere todas as mensagens e ligações","Limpa quando você abre o Pixel"]
    var body:some View{AccountPage("Contagem no ícone do app",keepTab:true,right:{EmptyView()}){ZStack(alignment:.topTrailing){AccountGlyph(icon:.chat,color:pixelGreen,size:85);Circle().fill(.red).frame(width:29,height:29)}.frame(maxWidth:.infinity).padding(.vertical,25);AccountSectionLabel(title:"Defina quando limpar a contagem no ícone do Pixel na sua tela inicial.");AccountCard{ForEach(options,id:\.self){x in Button{badge=x}label:{AccountChoiceRow(title:x,selected:badge==x)}.buttonStyle(.plain);if x != options.last{AccountDivider()}}}}}
}
struct AccountFocusView:View{
    @Environment(\.pixelAccent) private var pixelGreen
    
    @State private var plus=false
    var body:some View{AccountPage("",right:{EmptyView()}){HStack(spacing:0){AccountGlyph(icon:.calendar,color:.black,size:66).frame(width:110,height:105).background(Color(red:0.87,green:0.99,blue:0.83),in:RoundedRectangle(cornerRadius:16));AccountGlyph(icon:.bell,color:pixelGreen,size:86).offset(x:-10)}.frame(maxWidth:.infinity).padding(.top,24);Text("Horários de foco").font(.system(size:28,weight:.semibold)).frame(maxWidth:.infinity).padding(.top,16);AccountNote(text:"Silencie ou oculte listas de conversas com base em uma programação e proteja seu tempo mais importante.",centered:true);AccountSectionLabel(title:"Comece com uma sugestão").padding(.top,20);AccountCard{Button{plus=true}label:{AccountRow(title:"Trabalho",icon:.clock,subtitle:"Definir horários permitidos")}.buttonStyle(.plain);AccountDivider(leading:56);Button{plus=true}label:{AccountRow(title:"Horário personalizado",icon:.plus,arrow:false,color:pixelGreen)}.buttonStyle(.plain)};AccountPrimaryButton(title:"Mais opções de personalização",icon:.diamond){plus=true}.padding(.top,44)}.sheet(isPresented:$plus){AccountCustomizationPreview()}}
}
struct AccountMutedView:View{
    @EnvironmentObject private var model:PixelStore
    var muted:[Conversation]{model.conversations.filter{$0.muted==true && !$0.archived && $0.locked != true}}
    var body:some View{AccountPage("Silenciadas ou arquivadas",keepTab:true,right:{EmptyView()}){AccountNote(text:"Abra uma conversa para analisar as configurações de notificação.",centered:true);AccountSectionLabel(title:"Conversas individuais").padding(.top,24);AccountCard{if muted.isEmpty{AccountNote(text:"Nenhuma conversa silenciada.",centered:true)}else{ForEach(muted){chat in NavigationLink{AccountConversationNotifications(id:chat.id)}label:{HStack{Avatar(initials:chat.initials,color:chat.color,size:40);AccountRow(title:chat.title,subtitle:"Sempre silenciada")}.padding(.leading,16)}.buttonStyle(.plain);if chat.id != muted.last?.id{AccountDivider(leading:65)}}}};NavigationLink{ArchivedView()}label:{AccountCard{AccountRow(title:"Conversas arquivadas",value:"\(model.conversations.filter(\.archived).count)")}}.buttonStyle(.plain).padding(.top,35)}}
}
struct AccountConversationNotifications:View{
    @EnvironmentObject private var model:PixelStore
    let id:UUID
    @State private var sound="Nota (Padrão)"
    @State private var ringtone="Padrão"
    @State private var soundSheet=false
    @State private var ringSheet=false
    var body:some View{AccountPage("Notificações",keepTab:true,right:{EmptyView()}){Text(model.chat(id)?.title ?? "").font(.caption).frame(maxWidth:.infinity).padding(.bottom,12);AccountSectionLabel(title:"Mensagens");AccountCard{Button{model.toggleMute(id)}label:{AccountRow(title:"Silenciada",value:model.chat(id)?.muted==true ? "Sempre":"Desativada")}.buttonStyle(.plain);AccountDivider();Button{soundSheet=true}label:{AccountRow(title:"Toque de alerta",value:sound)}.buttonStyle(.plain)};AccountSectionLabel(title:"Ligações").padding(.top,26);Button{ringSheet=true}label:{AccountCard{AccountRow(title:"Toque",value:ringtone)}}.buttonStyle(.plain);AccountNote(text:"Preferências locais, não conectadas a notificações reais.")}.sheet(isPresented:$soundSheet){AccountSoundSheet(selection:$sound)}.sheet(isPresented:$ringSheet){AccountSoundSheet(selection:$ringtone,ringtone:true)}}
}
