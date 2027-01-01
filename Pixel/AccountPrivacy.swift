import SwiftUI

// Shared presentation context keeps checkup navigation inside the rounded sheet.
private struct PrivacySheetKey: EnvironmentKey { static let defaultValue=false }
extension EnvironmentValues {
    var privacySheet:Bool { get{self[PrivacySheetKey.self]} set{self[PrivacySheetKey.self]=newValue} }
}
struct PrivacyPage<Content:View>:View {
    @Environment(\.pixelAccent) private var pixelGreen
    
    @Environment(\.privacySheet) private var sheet
    @Environment(\.dismiss) private var dismiss
    let title:String;var close=false;let content:Content
    @State private var offset:CGFloat=0
    @State private var headerHeight:CGFloat=54
    init(_ title:String,close:Bool=false,@ViewBuilder content:()->Content){self.title=title;self.close=close;self.content=content()}
    var body:some View{
        if sheet {
            ZStack(alignment:.top){
                accountSheetBackground.ignoresSafeArea()
                ScrollView{
                    VStack(alignment:.leading,spacing:0){
                        Color.clear.frame(height:headerHeight+15)
                            .background{GeometryReader{g in
                                Color.clear.preference(key:PixelOffsetKey.self,value:-g.frame(in:.named("privacy-page")).minY)
                            }}
                        content.padding(.horizontal,16)
                        Spacer(minLength:32)
                    }
                }
                .coordinateSpace(name:"privacy-page").scrollIndicators(.hidden)
                .scrollClipDisabled().scrollBounceBehavior(.always,axes:.vertical)
                .modifier(PixelAccountScrollTracking(offset:$offset))
                VStack(spacing:0){
                    AccountHeader(title:title,left:close ? nil:.back,action:{dismiss()}){
                        if close{
                            Button{dismiss()}label:{AccountGlyph(icon:.check,color:.black,size:26).frame(width:44,height:44).background(pixelGreen,in:Circle())}
                                .buttonStyle(.plain).accessibilityLabel("Concluir")
                        }
                    }
                    .background{GeometryReader{g in Color.clear.preference(key:AccountHeaderHeightKey.self,value:g.size.height)}}
                    .padding(.top,10)
                }
                .background{PixelScrollHeaderBackdrop(offset:offset,base:accountSheetBackground)}
                .zIndex(1)
            }
            .onPreferenceChange(AccountHeaderHeightKey.self){headerHeight=$0}
            .toolbar(.hidden,for:.navigationBar)
        }else{AccountPage(title,keepTab:true,right:{EmptyView()}){content}}
    }
}
struct PrivacyCard<Content:View>:View {
    @Environment(\.privacySheet) private var sheet
    let content:Content
    init(@ViewBuilder content:()->Content){self.content=content()}
    var body:some View{AccountCard(sheet:sheet){content}}
}
enum PrivacyField:String,CaseIterable {
    case last="Visto por último e online",photo="Foto do perfil",about="Recado",links="Links",groups="Grupos",status="Status",pix="Chave Pix"
    var key:String{self == .pix ? "pixel.pix.preview.visibility" : "pixel.privacy."+rawValue}
    var initial:String{self == .last ? "Ninguém":self == .groups ? "Todos":"Meus contatos"}
    var heading:String{switch self{case .last:return "Quem pode ver meu \"visto por último\"";case .photo:return "Quem pode ver minha foto do perfil";case .about:return "Quem pode ver meu recado";case .links:return "Quem pode ver os links no meu perfil";case .groups:return "Quem pode me adicionar a grupos";case .status:return "Público para quem meu status é exibido";case .pix:return "Quem pode ver a chave Pix no meu perfil"}}
    var options:[String]{if self == .status{return ["Meus contatos","Meus contatos, exceto…","Compartilhar somente com","Amigos próximos"]};return self == .groups ? ["Todos","Meus contatos","Meus contatos, exceto…"]:["Todos","Meus contatos","Meus contatos, exceto…","Ninguém"]}
}
struct AccountLocalPrivacy:View {
    @Environment(\.pixelAccent) private var pixelGreen
    
    @AppStorage("pixel.receipts") private var receipts=true
    @AppStorage("pixel.privacy.checkupHidden") private var hidden=false
    @AppStorage("pixel.temporary.duration") private var duration="Desativada"
    @AppStorage("pixel.privacy.cameraEffects") private var cameraEffects=false
    @State private var checkup=false
    var body:some View{PrivacyPage("Privacidade"){
        if !hidden{banner.padding(.top,35).padding(.bottom,35)}
        PrivacyCard{ForEach(PrivacyField.allCases,id:\.self){field in PrivacyFieldRow(field:field);if field != .pix{AccountDivider()}}}
        NavigationLink{PrivacyLocationView()}label:{PrivacyCard{AccountRow(title:"Localização em tempo real",value:"Nenhuma")}}.buttonStyle(.plain).padding(.top,35)
        AccountNote(text:"Lista das conversas em que você compartilhou sua localização em tempo real.")
        link("Ligações"){PrivacyCallsView()}.padding(.top,24)
        link("Contatos"){PrivacyContactsView()}.padding(.top,35)
        AccountSectionLabel(title:"Mensagens temporárias").padding(.top,26)
        NavigationLink{PrivacyDurationView()}label:{PrivacyCard{AccountRow(title:"Duração padrão",value:duration)}}.buttonStyle(.plain)
        AccountNote(text:"Inicie conversas com mensagens temporárias após a duração que você definir.")
        PrivacyCard{AccountToggle(title:"Confirmações de leitura",value:$receipts)}.padding(.top,24)
        AccountNote(text:"Se desativar as confirmações de leitura, você não poderá ver as confirmações de outras pessoas. Preferência local nesta prévia.")
        link("Bloqueio do app"){AccountAppLockView()}.padding(.top,26)
        AccountNote(text:"Proteja o acesso ao Pixel com a autenticação do dispositivo.")
        link("Conversas trancadas"){PrivacyLockedView()}.padding(.top,35)
        PrivacyCard{AccountToggle(title:"Permitir efeitos da câmera",value:$cameraEffects)}.padding(.top,35)
        AccountNote(text:"Preferência para efeitos na câmera e chamadas de vídeo.")
        link("Configurações avançadas"){PrivacyAdvancedView()}.padding(.top,26)
        Button{checkup=true}label:{PrivacyCard{AccountRow(title:"Checkup de Privacidade")}}.buttonStyle(.plain).padding(.top,35)
        AccountNote(text:"Preferências locais de demonstração; não alteram a privacidade de contas ou conversas reais.")
    }.sheet(isPresented:$checkup){PixelNavigationStack{PrivacyCheckupView()}.environment(\.privacySheet,true).presentationCornerRadius(38)}}
    private var banner:some View{HStack(alignment:.top,spacing:23){
        ZStack(alignment:.bottomTrailing){AccountGlyph(icon:.lock,color:pixelGreen,size:25);AccountGlyph(icon:.check,color:.black,size:8).frame(width:12,height:12).background(pixelGreen,in:Circle())}.frame(width:35).padding(.top,7)
        VStack(alignment:.leading,spacing:4){Text("Checkup de Privacidade").font(.system(size:17,weight:.semibold));Text("Controle sua privacidade e defina suas configurações da maneira que desejar.").font(.system(size:15));Button("Configurar"){checkup=true}.font(.system(size:15,weight:.semibold)).foregroundStyle(pixelGreen).buttonStyle(.plain)}
        Button{hidden=true}label:{AccountGlyph(icon:.close,color:pixelMuted,size:17).frame(width:23,height:23)}.buttonStyle(.plain).accessibilityLabel("Ocultar checkup")
    }.padding(18).background(pixelSurface(0.13),in:RoundedRectangle(cornerRadius:25))}
    private func link<V:View>(_ title:String,@ViewBuilder destination:()->V)->some View{NavigationLink(destination:destination){PrivacyCard{AccountRow(title:title)}}.buttonStyle(.plain)}
}
private struct PrivacyFieldRow:View {
    let field:PrivacyField
    @AppStorage private var selection:String
    @AppStorage private var ids:Data
    init(field:PrivacyField){self.field=field;_selection=AppStorage(wrappedValue:field.initial,field.key);_ids=AppStorage(wrappedValue:Data(),field.key+".ids")}
    var value:String{let count=((try? JSONDecoder().decode([String:[UUID]].self,from:ids)) ?? [:])[selection]?.count ?? 0;if selection=="Meus contatos, exceto…"{return "\(count) contatos excluídos"};if selection=="Compartilhar somente com" || selection=="Amigos próximos"{return "Contatos incluídos: \(count)"};return selection}
    var body:some View{NavigationLink{PrivacyAudienceView(field:field)}label:{AccountRow(title:field.rawValue,value:value)}.buttonStyle(.plain)}
}
struct PrivacyAudienceView:View {
    @Environment(\.pixelAccent) private var pixelGreen
    
    let field:PrivacyField
    @AppStorage private var selected:String
    @AppStorage private var lists:Data
    @AppStorage("pixel.privacy.online") private var online="Mesmo que \"visto por último\""
    @AppStorage("pixel.privacy.statusShare") private var share=true
    @AppStorage("pixel.privacy.statusFacebookDemo") private var facebookDemo=false
    @AppStorage("pixel.privacy.statusInstagramDemo") private var instagramDemo=false
    @State private var picker:String?
    @AppStorage("pixel.privacy.closeFriendsIntro") private var seenFriends=false
    @State private var friendsIntro=false
    init(field:PrivacyField){self.field=field;_selected=AppStorage(wrappedValue:field.initial,field.key);_lists=AppStorage(wrappedValue:Data(),field.key+".ids")}
    private func ids(_ option:String)->Set<UUID>{Set(((try? JSONDecoder().decode([String:[UUID]].self,from:lists)) ?? [:])[option] ?? [])}
    private func save(_ option:String,_ ids:Set<UUID>){var data=(try? JSONDecoder().decode([String:[UUID]].self,from:lists)) ?? [:];data[option]=Array(ids);if let d=try? JSONEncoder().encode(data){lists=d};selected=option}
    var body:some View{PrivacyPage(field == .pix ? "Editar privacidade do Pix":field == .status ? "Privacidade do Status":field.rawValue){
        if [.photo,.about,.links,.pix].contains(field){HStack(spacing:23){Image(systemName:"exclamationmark.triangle").font(.system(size:28,weight:.medium)).foregroundStyle(.yellow);Text("As escolhas de privacidade são salvas neste dispositivo. Os contatos reais não estão conectados.").font(.system(size:15));Spacer(minLength:0)}.padding(18).background(pixelSurface(0.13),in:RoundedRectangle(cornerRadius:25)).padding(.top,35).padding(.bottom,26)}
        AccountSectionLabel(title:field.heading)
        PrivacyCard{ForEach(field.options,id:\.self){option in Button{if option=="Amigos próximos" && !seenFriends{friendsIntro=true}else if needsPicker(option){picker=option}else{selected=option}}label:{choice(option)}.buttonStyle(.plain);if option != field.options.last{AccountDivider(leading:field == .status ? 76:20)}}}
        if field == .last {
            AccountSectionLabel(title:"Quem pode ver quando estou online").padding(.top,26)
            PrivacyCard{ForEach(["Todos","Mesmo que \"visto por último\""],id:\.self){option in Button{online=option}label:{AccountChoiceRow(title:option,selected:online==option)}.buttonStyle(.plain);if option=="Todos"{AccountDivider()}}}
            AccountNote(text:"Se você não compartilhar suas informações de visto por último e online, as informações de outras pessoas não serão exibidas para você.")
        }else if field == .groups{AccountNote(text:"Os admins que não conseguirem adicionar você a um grupo poderão enviar um convite por uma conversa individual.\n\nEssa configuração não é válida para grupos de avisos das comunidades.")}
        else if field == .status {
            PrivacyCard{AccountToggle(title:"Permitir compartilhamento",value:$share)}.padding(.top,35);AccountNote(text:"Permita que as pessoas recompartilhem e encaminhem suas atualizações de status.")
            AccountNote(text:"As mudanças se aplicam somente a novas atualizações de status fictícias.")
            AccountSectionLabel(title:"Compartilhar em outros perfis").padding(.top,24)
            PrivacyCard{AccountToggle(title:"Facebook Stories",value:$facebookDemo);AccountDivider();AccountToggle(title:"Instagram Stories",value:$instagramDemo)}
            AccountNote(text:"Controles fictícios; nada é publicado em outros serviços.")
        }
    }.sheet(isPresented:$friendsIntro,onDismiss:{if seenFriends{picker="Amigos próximos"}}){PrivacyCloseFriendsIntro{seenFriends=true;friendsIntro=false}}.sheet(isPresented:Binding(get:{picker != nil},set:{if !$0{picker=nil}})){if let option=picker{PrivacyPeoplePicker(title:option,initial:ids(option),included:option != "Meus contatos, exceto…"){save(option,$0);picker=nil}}}}
    private func needsPicker(_ option:String)->Bool{option=="Meus contatos, exceto…" || option=="Compartilhar somente com" || option=="Amigos próximos"}
    private func choice(_ option:String)->some View{HStack(spacing:16){
        if field == .status{ZStack{Circle().fill(pixelSurface(0.17)).frame(width:40,height:40);if option=="Amigos próximos"{Text("💜").font(.system(size:22))}else{AccountGlyph(icon:.people,size:23)}}}
        VStack(alignment:.leading,spacing:5){Text(option).font(.system(size:17));if needsPicker(option) && (field == .status || selected==option){Text(field == .status ? (ids(option).isEmpty ? "Editar  ›":"\(ids(option).count) incluídos · Editar  ›"):"\(ids(option).count) contatos excluídos").font(.system(size:13)).foregroundStyle(field == .status ? pixelGreen:pixelMuted)}}
        Spacer(minLength:5);if selected==option{AccountGlyph(icon:.check,color:pixelGreen,size:21)}else if needsPicker(option) && field != .status{AccountGlyph(icon:.chevron,color:pixelMuted,size:17)}
    }.padding(.horizontal,20).padding(.vertical,field == .status ? 9:8).frame(minHeight:51).contentShape(Rectangle())}
}
struct PrivacyPeoplePicker:View{
    @Environment(\.pixelAccent) private var pixelGreen
    
    @EnvironmentObject private var model:PixelStore
    @Environment(\.dismiss) private var dismiss
    let title:String;let initial:Set<UUID>;var included:Bool;let onSave:(Set<UUID>)->Void
    @State private var selected=Set<UUID>()
    @State private var search=""
    private var all:[Conversation]{model.conversations.filter{$0.isPerson}.sorted{$0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending}}
    private var rows:[Conversation]{all.filter{search.isEmpty || $0.title.localizedCaseInsensitiveContains(search)}}
    private var letters:[String]{Array(Set(rows.map{String($0.title.prefix(1)).uppercased()})).sorted()}
    var body:some View{VStack(spacing:10){
        ZStack{VStack(spacing:2){Text(title).font(.system(size:17,weight:.semibold)).lineLimit(1).minimumScaleFactor(0.75);Text("\(selected.count) contatos \(included ? "incluídos":"excluídos")").font(.system(size:11))}.padding(.horizontal,52);HStack{AccountCircleButton(icon:.close,label:"Cancelar"){dismiss()};Spacer();Button{onSave(selected);dismiss()}label:{AccountGlyph(icon:.check,color:pixelAccentButtonInk,size:25).frame(width:44,height:44).background(pixelGreen,in:Circle())}.buttonStyle(.plain).accessibilityLabel("Salvar")}}.padding(.horizontal,16)
        PixelSearchField(text:$search,placeholder:"Pesquisar",glass:true).padding(.horizontal,16)
        if !selected.isEmpty{ScrollView(.horizontal){HStack(spacing:12){ForEach(all.filter{selected.contains($0.id)}){chat in Button{selected.remove(chat.id)}label:{VStack(spacing:6){Avatar(initials:chat.initials,color:chat.color,size:55).overlay(alignment:.topTrailing){AccountGlyph(icon:.close,size:12).frame(width:22,height:22).background(pixelMuted,in:Circle())};Text(chat.title).font(.system(size:12)).lineLimit(1).frame(width:62)}}.buttonStyle(.plain)}}.padding(10)}.scrollIndicators(.hidden).background(accountSheetCard,in:RoundedRectangle(cornerRadius:25)).padding(.horizontal,16)}
        ScrollViewReader{reader in ZStack(alignment:.trailing){ScrollView{VStack(spacing:26){ForEach(letters,id:\.self){letter in VStack(spacing:0){AccountSectionLabel(title:letter);AccountCard(sheet:true){let subset=rows.filter{String($0.title.prefix(1)).uppercased()==letter};ForEach(subset){chat in Button{if selected.contains(chat.id){selected.remove(chat.id)}else{selected.insert(chat.id)}}label:{HStack(spacing:16){Avatar(initials:chat.initials,color:chat.color,size:40);Text(chat.title).font(.system(size:17,weight:.medium));Spacer();Circle().strokeBorder(selected.contains(chat.id) ? pixelGreen:pixelMuted,lineWidth:1.5).frame(width:22,height:22).overlay{if selected.contains(chat.id){Circle().fill(pixelGreen);AccountGlyph(icon:.check,color:pixelAccentButtonInk,size:13)}}}.padding(.horizontal,20).frame(height:51).contentShape(Rectangle())}.buttonStyle(.plain);if chat.id != subset.last?.id{AccountDivider(leading:76)}}}}.id(letter)}}.padding(16).padding(.bottom,55)}.scrollIndicators(.hidden);VStack(spacing:0){ForEach(Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ#"),id:\.self){c in Button{withAnimation(.snappy){reader.scrollTo(String(c),anchor:.top)}}label:{Text(String(c)).font(.system(size:10,weight:.medium)).foregroundStyle(pixelGreen).frame(width:14,height:13)}.buttonStyle(.plain)}}}
        }.overlay(alignment:.bottomTrailing){AccountPill(text:selected.isEmpty ? "Selecionar todos":"Desmarcar todos"){selected=selected.isEmpty ? Set(all.map(\.id)):[]}.padding(.trailing,28).padding(.bottom,14)}
    }.padding(.top,15).background(accountSheetBackground).presentationCornerRadius(38).onAppear{selected=initial}}
}
struct PrivacyDurationView:View{
    @AppStorage("pixel.temporary.duration") private var duration="Desativada"
    var body:some View{PrivacyPage("Duração padrão"){AccountNote(text:"Defina a duração das mensagens de novas conversas. Esta prévia não apaga mensagens.").padding(.bottom,15);AccountSectionLabel(title:"Duração");PrivacyCard{ForEach(["Desativada","24 horas","7 dias","90 dias"],id:\.self){x in Button{duration=x}label:{AccountChoiceRow(title:x,selected:duration==x)}.buttonStyle(.plain);if x != "90 dias"{AccountDivider()}}}}}
}
struct PrivacyCallsView:View{
    @AppStorage("pixel.privacy.silenceUnknown") private var silence=false
    var body:some View{PrivacyPage("Ligações"){PrivacyCard{AccountToggle(title:"Silenciar números desconhecidos",value:$silence)}.padding(.top,35);AccountNote(text:"Ligações de números desconhecidos serão silenciadas quando a função estiver disponível. Atualmente é uma preferência local.")}}
}
struct PrivacyLocationView:View{
    @Environment(\.pixelAccent) private var pixelGreen
    var body:some View{PrivacyPage("Localização em tempo real"){VStack(spacing:25){Image(systemName:"location.circle.fill").font(.system(size:76)).foregroundStyle(pixelGreen);Text("Você não está compartilhando sua localização em tempo real em nenhuma conversa").font(.system(size:28,weight:.bold)).multilineTextAlignment(.center);Text("As conversas em que você compartilha sua localização em tempo real serão exibidas aqui.").font(.system(size:17)).multilineTextAlignment(.center)}.frame(maxWidth:.infinity).padding(.top,165)}}}
struct PrivacyContactsView:View{
    @AppStorage("pixel.privacy.contactSync") private var sync=false
    @EnvironmentObject private var model:PixelStore
    var body:some View{PrivacyPage("Contatos"){NavigationLink{PrivacyBlockedView()}label:{PrivacyCard{AccountRow(title:"Bloqueados",value:model.blockedContactIDs.isEmpty ? "Nenhum":"Editar")}}.buttonStyle(.plain).padding(.top,35);AccountNote(text:"Lista de contatos bloqueados.");PrivacyCard{AccountToggle(title:"Contatos do Pixel",value:$sync)}.padding(.top,24);AccountNote(text:"Preferência local. Nenhum contato do dispositivo é acessado por esta opção.")}}
}
struct PrivacyBlockedView:View{
    @Environment(\.pixelAccent) private var pixelGreen
    
    @EnvironmentObject private var model:PixelStore
    @State private var picker=false
    private var ids:Set<UUID>{model.blockedContactIDs}
    private func save(_ values:Set<UUID>){model.setBlockedContacts(values)}
    var body:some View{PrivacyPage("Bloqueados"){PrivacyCard{Button{picker=true}label:{AccountRow(title:"Adicionar novo…",arrow:false,color:pixelGreen)}.buttonStyle(.plain);ForEach(model.conversations.filter{ids.contains($0.id)}){chat in AccountDivider(leading:70);Button{var copy=ids;copy.remove(chat.id);save(copy)}label:{AccountRow(title:chat.title,subtitle:"Toque para desbloquear",arrow:false)}.buttonStyle(.plain)}}.padding(.top,35);AccountNote(text:"Lista local de demonstração. Nenhuma pessoa real é bloqueada.")}.sheet(isPresented:$picker){PrivacyPeoplePicker(title:"Pessoas bloqueadas",initial:ids,included:true,onSave:save)}}
}
struct PrivacyLockedView:View{
    @EnvironmentObject private var model:PixelStore
    @AppStorage("pixel.lock.hideFolder") private var hidden=false
    @State private var confirm=false
    @State private var error=false
    @State private var busy=false
    var body:some View{
        PrivacyPage("Conversas trancadas"){
            PrivacyArtwork(icon:.lock).padding(.top,10)
            Text("O recurso de trancar conversas mantém suas conversas trancadas e ocultas").font(.title2.weight(.semibold)).multilineTextAlignment(.center).padding(.vertical,16)
            Text("Acesse suas conversas trancadas com um código secreto ou pela lista de conversas.").font(.body).multilineTextAlignment(.center)
            Button{confirm=true}label:{PrivacyCard{AccountRow(title:"Destrancar e limpar conversas trancadas",arrow:false,color:.red)}}.buttonStyle(.plain).disabled(busy || !model.conversations.contains{$0.locked==true}).padding(.top,25)
            AccountNote(text:"Para recuperar o acesso quando esquecer seu código, você pode destrancar e limpar as conversas locais. A ação exige autenticação no dispositivo e confirmação. As mensagens não são criptografadas nesta prévia.")
        }.confirmationDialog("Destrancar e limpar conversas trancadas?",isPresented:$confirm,titleVisibility:.visible){
            Button("Destrancar e limpar",role:.destructive){reset()}
            Button("Cancelar",role:.cancel){}
        }message:{Text("As mensagens locais das conversas trancadas serão apagadas; os contatos permanecerão na lista.")}
        .alert("Não foi possível recuperar o acesso",isPresented:$error){Button("OK",role:.cancel){}}
    }
    private func reset(){
        guard !busy else{return};busy=true
        Task{
            let ok=await pixelAuthenticateLock("Recuperar acesso às conversas trancadas do Pixel")
            busy=false
            guard ok,PixelLockSecret.remove() else{error=true;return}
            hidden=false
            for chat in model.conversations.filter({$0.locked==true}){model.clearConversation(chat.id);model.setLocked(chat.id,false)}
        }
    }
}
struct PrivacyAdvancedView:View{
    @AppStorage("pixel.privacy.blockUnknown") private var unknown=false
    @AppStorage("pixel.privacy.protectIP") private var ip=false
    @AppStorage("pixel.privacy.disableLinkPreview") private var links=false
    var body:some View{PrivacyPage("Configurações avançadas"){PrivacyCard{AccountToggle(title:"Bloquear mensagens de contas desconhecidas",value:$unknown)}.padding(.top,35);AccountNote(text:"Limite mensagens de contas desconhecidas quando ultrapassarem determinado volume.");PrivacyCard{AccountToggle(title:"Proteger endereço IP nas ligações",value:$ip)}.padding(.top,24);AccountNote(text:"Preferência para retransmissão de chamadas, ainda não implementada.");PrivacyCard{AccountToggle(title:"Desativar prévia de links",value:$links)}.padding(.top,24);AccountNote(text:"Não exibir prévias de links compartilhados nas conversas.");NavigationLink{PrivacyStrictView()}label:{PrivacyCard{AccountRow(title:"Configurações rigorosas da conta",value:"Desativado")}}.buttonStyle(.plain).padding(.top,24);AccountNote(text:"Preferências de demonstração, sem proteção de rede real.")}}
}

private enum PrivacyCheckupGroup:Int,CaseIterable {
    case contact,personal,chats,protection
    var title:String{switch self{case .contact:return "Defina quem pode entrar em contato com você";case .personal:return "Controle seus dados pessoais";case .chats:return "Adicione mais privacidade às suas conversas";case .protection:return "Adicione mais proteção à sua conta"}}
    var description:String{switch self{case .contact:return "Você está no controle da sua privacidade. Defina quem pode entrar em contato com você e evite mensagens e ligações indesejadas.";case .personal:return "Selecione quem pode ver suas informações pessoais, como sua atividade ou se você está online.";case .chats:return "Use recursos de privacidade para limitar o acesso às suas mensagens e mídias.";case .protection:return "Adicione uma camada extra de segurança para ajudar a proteger sua conta."}}
    var icon:AccountIcon{switch self{case .contact:return .chat;case .personal:return .people;case .chats:return .lock;case .protection:return .family}}
}
struct PrivacyArtwork:View{
    @Environment(\.pixelAccent) private var pixelGreen
    
    var icon:AccountIcon;var large=false
    var badgeInk:Color=Color(white:0.08)
    var body:some View{ZStack{
        RoundedRectangle(cornerRadius:large ? 24:17).fill(Color(red:0.88,green:1,blue:0.83)).frame(width:large ? 91:65,height:large ? 73:56).rotationEffect(.degrees(-7)).offset(x:-18)
        AccountGlyph(icon:icon,color:Color(red:0.08,green:0.14,blue:0.12),size:large ? 61:43).offset(x:-18)
        Circle().fill(pixelGreen).overlay(Circle().strokeBorder(pixelSurface(0.09),lineWidth:2)).frame(width:large ? 75:54,height:large ? 75:54).offset(x:28,y:10)
        AccountGlyph(icon:icon == .lock ? .clock:.check,color:badgeInk,size:large ? 42:30).offset(x:28,y:10)
    }.frame(maxWidth:.infinity).frame(height:large ? 132:78).accessibilityHidden(true)}
}
struct PrivacyCheckupView:View{
    var body:some View{PrivacyPage("Checkup de Privacidade",close:true){
        PrivacyArtwork(icon:.lock,large:true).padding(.top,14)
        Text("Sua privacidade\né importante").font(.system(size:28,weight:.bold)).multilineTextAlignment(.center).frame(maxWidth:.infinity).padding(.top,14)
        Text("Controle suas configurações de privacidade e configure o Pixel do jeito que você quiser.").font(.system(size:17)).multilineTextAlignment(.center).frame(maxWidth:.infinity).padding(.top,18).padding(.bottom,26)
        ForEach(PrivacyCheckupGroup.allCases,id:\.rawValue){group in NavigationLink{PrivacyCheckupDetail(group:group)}label:{PrivacyCheckupCard(title:group.title,icon:group.icon)}.buttonStyle(.plain).padding(.bottom,16)}
    }}
}
private struct PrivacyCheckupCard:View{
    @Environment(\.pixelAccent) private var pixelGreen
    
    var title:String;var icon:AccountIcon;var subtitle:String?=nil
    var body:some View{HStack(spacing:16){AccountGlyph(icon:icon,color:pixelGreen,size:22).frame(width:22);VStack(alignment:.leading,spacing:4){Text(title).font(.system(size:17,weight:.semibold)).fixedSize(horizontal:false,vertical:true);if let subtitle{Text(subtitle).font(.system(size:17)).foregroundStyle(pixelMuted).fixedSize(horizontal:false,vertical:true)}};Spacer(minLength:8);AccountGlyph(icon:.chevron,color:pixelMuted,size:18)}.padding(18).frame(minHeight:55).background(accountSheetCard,in:RoundedRectangle(cornerRadius:25))}
}
private struct PrivacyCheckupDetail:View{
    let group:PrivacyCheckupGroup
    var body:some View{PrivacyPage("Checkup de Privacidade"){
        PrivacyArtwork(icon:group.icon).padding(.top,10)
        Text(group.title).font(.system(size:28,weight:.bold)).multilineTextAlignment(.center).frame(maxWidth:.infinity).padding(.top,24)
        Text(group.description).font(.system(size:17)).multilineTextAlignment(.center).frame(maxWidth:.infinity).padding(.top,18).padding(.bottom,26)
        switch group{
        case .contact:
            card("Grupos",.people,"Defina se qualquer pessoa pode adicionar você a grupos ou apenas seus contatos."){PrivacyAudienceView(field:.groups)}
            card("Silenciar números desconhecidos",.bell,"Não receba ligações de números desconhecidos."){PrivacyCallsView()}
            card("Pessoas bloqueadas",.people,"Selecione as pessoas de quem não deseja receber mensagens, ligações e atualizações."){PrivacyBlockedView()}
        case .personal:
            card("Foto do perfil",.people,"Escolha para quem sua foto do perfil é exibida."){PrivacyAudienceView(field:.photo)}
            card("Visto por último e online",.eye,"Controle quem pode ver que você está online."){PrivacyAudienceView(field:.last)}
            card("Confirmações de leitura",.check,"Permita que as pessoas saibam quando você ler uma mensagem."){PrivacyReceiptView()}
        case .chats:
            card("Bloqueio do app",.lock,"Proteja a abertura do Pixel com o Face ID ou código do iPhone."){AccountAppLockView()}
            card("Duração padrão",.clock,"Defina a duração das mensagens temporárias."){PrivacyDurationView()}
            card("Backups criptografados de ponta a ponta",.cloud,"Confira as opções previstas para proteção de backups."){AccountBackupView()}
            card("Mostrar prévia",.chat,"Defina se o texto das mensagens será exibido nas notificações."){PrivacyPreviewView()}
        case .protection:
            card("Verificação em duas etapas",.key,"Adicione uma camada extra de segurança à conta."){SecurityTwoStep()}
            card("Chaves de acesso",.people,"Confira as opções de autenticação por Face ID, Touch ID ou código."){SecurityPasskeys()}
            card("Email de recuperação",.envelope,"Confira o email de recuperação da conta."){SecurityEmail()}
        }
    }}
    private func card<V:View>(_ title:String,_ icon:AccountIcon,_ subtitle:String,@ViewBuilder target:()->V)->some View{NavigationLink(destination:target){PrivacyCheckupCard(title:title,icon:icon,subtitle:subtitle)}.buttonStyle(.plain).padding(.bottom,16)}
}
struct PrivacyReceiptView:View{
    @AppStorage("pixel.receipts") private var receipts=true
    var body:some View{PrivacyPage("Confirmações de leitura"){PrivacyCard{AccountToggle(title:"Confirmações de leitura",value:$receipts)}.padding(.top,35);AccountNote(text:"Preferência local de confirmação de leitura.")}}
}
struct PrivacyPreviewView:View{
    @AppStorage("pixel.notif.preview") private var preview=true
    var body:some View{PrivacyPage("Notificações"){PrivacyCard{AccountToggle(title:"Mostrar prévia",value:$preview)}.padding(.top,35);AccountNote(text:"Uma prévia das mensagens seria exibida nas notificações.")}}
}
struct PrivacyStrictView:View{
    @Environment(\.pixelAccent) private var pixelGreen
    
    @Environment(\.dismiss) private var dismiss
    @State private var step=false
    var body:some View{VStack(spacing:18){AccountHeader(title:step ? "Verificação em duas etapas":"Configurações rigorosas da conta",action:{dismiss()}){EmptyView()};ScrollView{VStack(spacing:24){PrivacyArtwork(icon:.lock,large:true);if step{Text("Ativar a verificação em duas etapas").font(.system(size:28,weight:.bold)).multilineTextAlignment(.center);Text("Essa ação seria necessária para ativar as configurações rigorosas da conta.").font(.system(size:17)).multilineTextAlignment(.center)}else{Text("Esse conjunto de proteções é destinado a situações de risco elevado de ataques cibernéticos.").font(.system(size:17));ForEach([("Bloquear mídias e anexos de números desconhecidos.",AccountIcon.close),("Limitar quem pode ligar ou adicionar você a grupos.",.lock),("Restringir alterações de segurança até desativar o modo.",.family)],id:\.0){title,icon in HStack(spacing:24){AccountGlyph(icon:icon,size:22);Text(title).font(.system(size:17));Spacer(minLength:0)}};AccountNote(text:"Prévia visual de proteções ainda não conectadas.")}}.padding(20)}.scrollIndicators(.hidden);if step{NavigationLink{SecurityTwoStep()}label:{Text("Avançar").font(.system(size:17,weight:.semibold)).foregroundStyle(.black).frame(maxWidth:.infinity).frame(height:45).background(pixelGreen,in:Capsule())}.buttonStyle(.plain).padding(16)}else{AccountPrimaryButton(title:"Avançar"){step=true}.padding(16)}}.background(pixelBackground.ignoresSafeArea()).toolbar(.hidden,for:.navigationBar).toolbar(.hidden,for:.tabBar)}
}
struct PrivacyCloseFriendsIntro:View{
    @Environment(\.dismiss) private var dismiss
    let onContinue:()->Void
    var body:some View{VStack(spacing:20){HStack{Spacer();AccountCircleButton(icon:.close,label:"Fechar"){dismiss()}};ZStack(alignment:.bottom){Avatar(initials:"P",color:1,size:120).overlay{Circle().strokeBorder(.purple,lineWidth:4)};Text("💜 Amigos próximos").font(.system(size:17,weight:.semibold)).padding(9).background(accountSheetCard,in:Capsule()).offset(y:10)};Text("Agora você pode compartilhar seu status com amigos próximos").font(.system(size:28,weight:.bold)).multilineTextAlignment(.center).padding(.top,16);ForEach([("Um público personalizado para atualizações de status.",AccountIcon.heart),("Escolha quem poderá ver suas atualizações.",.eye),("A lista de pessoas permanece privada nesta prévia.",.lock)],id:\.0){label,icon in HStack(spacing:22){AccountGlyph(icon:icon,size:22);Text(label).font(.system(size:17));Spacer(minLength:0)}};Spacer();AccountPrimaryButton(title:"Continuar",action:onContinue)}.padding(16).background(accountSheetBackground).presentationCornerRadius(38)}
}
