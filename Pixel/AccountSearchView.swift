import SwiftUI

private struct AccountSearchItem: Identifiable {
    let title:String; let parent:String?; let icon:AccountIcon?
    let destination:@MainActor ()->AnyView
    var id:String{(parent ?? "")+"|"+title}
    func matches(_ query:String)->Bool{
        let text=(title+" "+(parent ?? "")).folding(options:[.caseInsensitive,.diacriticInsensitive],locale:Locale(identifier:"pt_BR"))
        return query.folding(options:[.caseInsensitive,.diacriticInsensitive],locale:Locale(identifier:"pt_BR")).split(whereSeparator:{$0.isWhitespace}).allSatisfy{text.contains(String($0))}
    }
}
@MainActor struct AccountSearchView:View{
    let onClose:()->Void
    @State private var query=""
    @State private var offset:CGFloat=0
    @State private var selected:String?
    @State private var addAccount=false
    @FocusState private var focused:Bool
    private var results:[AccountSearchItem]{index.filter{$0.matches(query)}}
    var body:some View{GeometryReader{geo in
        let top=geo.safeAreaInsets.top
        ZStack(alignment:.top){
            pixelBackground.ignoresSafeArea()
            ScrollViewReader{reader in
                ScrollView{VStack(spacing:0){
                    Color.clear.frame(height:top+54).id("start").background{GeometryReader{g in Color.clear.preference(key:PixelOffsetKey.self,value:-g.frame(in:.named("account-search")).minY)}}
                    if results.isEmpty{Text("Nenhuma configuração encontrada").font(.system(size:17)).foregroundStyle(pixelMuted).padding(.top,50)}
                    LazyVStack(spacing:0){ForEach(results){entry in
                        Button{focused=false;if entry.title=="Adicionar conta"{addAccount=true}else{selected=entry.id}}label:{row(entry)}.buttonStyle(.plain)
                        Rectangle().fill(pixelDivider).frame(height:0.7).padding(.leading,44)
                    }}.padding(.horizontal,16)
                    Spacer(minLength:32)
                }}.coordinateSpace(name:"account-search").scrollIndicators(.hidden).scrollDismissesKeyboard(.never).onPreferenceChange(PixelOffsetKey.self){offset=$0}.onChange(of:query){_,_ in reader.scrollTo("start",anchor:.top)}
            }
            VStack(spacing:0){
                Color.clear.frame(height:top)
                HStack(spacing:11){
                    HStack(spacing:10){
                        AccountGlyph(icon:.search,size:21)
                        TextField("Pesquisar",text:$query,prompt:Text("Pesquisar").foregroundStyle(pixelAdaptiveColor(dark:0x666666,light:0x606060))).font(.system(size:17)).foregroundStyle(pixelInk).tint(pixelInk).submitLabel(.search).autocorrectionDisabled().focused($focused).onSubmit{focused=false}
                        if !query.isEmpty{Button{query=""}label:{Image(systemName:"xmark.circle.fill").foregroundStyle(pixelMuted)}.buttonStyle(.plain).accessibilityLabel("Limpar pesquisa")}
                    }.padding(.horizontal,14).frame(height:44).background(pixelCard,in:Capsule())
                    AccountCircleButton(icon:.close,label:"Fechar pesquisa"){focused=false;onClose()}
                }.padding(.horizontal,16)
                Color.clear.frame(height:10)
            }.background(alignment:.top){PixelHeaderBackdropSurface(progress:Double(min(1,max(0,offset/18)))).frame(height:top)}
        }.ignoresSafeArea(edges:.top)
    }.toolbar(.hidden,for:.navigationBar).toolbar(.hidden,for:.tabBar)
        .navigationDestination(item:$selected){id in if let entry=index.first(where:{$0.id==id}){entry.destination()}}
        .fullScreenCover(isPresented:$addAccount){SecurityAddAccount()}
        .task{try? await Task.sleep(for:.milliseconds(130));if selected==nil && !addAccount && !Task.isCancelled{focused=true}}
    }
    private func row(_ item:AccountSearchItem)->some View{HStack(spacing:16){
        Group{if let icon=item.icon{if icon == .heart{Image(systemName:"heart").font(.system(size:21))}else{AccountGlyph(icon:icon,size:23)}}else{Color.clear}}.frame(width:28,height:28)
        VStack(alignment:.leading,spacing:2){Text(item.title).font(.body).foregroundStyle(pixelInk).fixedSize(horizontal:false,vertical:true);if let path=item.parent{Text(path).font(.footnote).foregroundStyle(pixelMuted).fixedSize(horizontal:false,vertical:true)}}
        Spacer(minLength:0)
    }.padding(.vertical,8).frame(minHeight:49.5).contentShape(Rectangle())}
    private func item<V:View>(_ title:String,_ parent:String?=nil,icon:AccountIcon?=nil,@ViewBuilder route:@escaping @MainActor ()->V)->AccountSearchItem{AccountSearchItem(title:title,parent:parent,icon:icon,destination:{AnyView(route())})}
    private var index:[AccountSearchItem]{
        var rows:[AccountSearchItem]=[]
        let a="Conta",p="Privacidade",c="Conversas",ap="Aparência",n="Notificações",d="Armazenamento e dados",h="Ajuda e feedback"
        rows.append(item("Favoritos",icon:.heart){AccountListDetail(listID:"favorites")})
        rows.append(item("Listas",icon:.lists){AccountListsView()})
        rows.append(item("Favoritas",icon:.star){AccountStarredView()})
        rows.append(item("Mensagens de transmissão",icon:.broadcast){AccountBroadcastView()})
        rows.append(item("Dispositivos conectados",icon:.laptop){AccountDevicesView()})
        rows.append(item("Adicionar conta",icon:.plus){SecurityAddAccount()})
        rows.append(item("Conta",icon:.key){AccountLocalSettings()})
        rows.append(item("Notificações de segurança",a){SecurityNotifications()})
        rows.append(item("Senha",a){SecurityPassword()})
        rows.append(item("Verificação em duas etapas",a){SecurityTwoStep()})
        rows.append(item("Endereço de email",a){SecurityEmail()})
        rows.append(item("Chaves de acesso",a){SecurityPasskeys()})
        rows.append(item("Nome de usuário",a){SecurityUsername()})
        rows.append(item("Mudar número",a){SecurityPhone()})
        rows.append(item("Pedir dados da conta",a){AccountUnavailable(title:"Pedir dados da conta")})
        rows.append(item("Apagar conta",a){AccountUnavailable(title:"Apagar conta",detail:"Nenhuma conta real conectada. Nenhum dado será apagado.")})
        rows.append(item("Desconectar",a){SecurityLogout()})
        rows.append(item("Privacidade",icon:.lock){AccountLocalPrivacy()})
        rows.append(item("Checkup de Privacidade",p){PrivacyCheckupView()})
        rows.append(item("Visto por último e online",p){PrivacyAudienceView(field:.last)})
        rows.append(item("Foto do perfil",p){PrivacyAudienceView(field:.photo)})
        rows.append(item("Recado",p){PrivacyAudienceView(field:.about)})
        rows.append(item("Grupos",p){PrivacyAudienceView(field:.groups)})
        rows.append(item("Status",p){PrivacyAudienceView(field:.status)})
        rows.append(item("Duração padrão",p){PrivacyDurationView()})
        rows.append(item("Mensagens temporárias",p){PrivacyDurationView()})
        rows.append(item("Permitir efeitos da câmera",p){AccountSearchTogglePage(title:"Permitir efeitos da câmera",key:"pixel.privacy.cameraEffects",initial:false)})
        rows.append(item("Localização em tempo real",p){PrivacyLocationView()})
        rows.append(item("Bloqueados",p){PrivacyBlockedView()})
        rows.append(item("Contatos",p){PrivacyContactsView()})
        rows.append(item("Confirmações de leitura",p){PrivacyReceiptView()})
        rows.append(item("Bloqueio do app",p){AccountAppLockView()})
        rows.append(item("Conversas trancadas",p){PrivacyLockedView()})
        rows.append(item("Ligações",p){PrivacyCallsView()})
        rows.append(item("Silenciar números desconhecidos",p+" → Ligações"){PrivacyCallsView()})
        rows.append(item("Configurações avançadas",p){PrivacyAdvancedView()})
        rows.append(item("Bloquear mensagens de contas desconhecidas",p+" → Configurações avançadas"){AccountSearchTogglePage(title:"Bloquear mensagens de contas desconhecidas",key:"pixel.privacy.blockUnknown",initial:false)})
        rows.append(item("Proteger endereço IP nas ligações",p+" → Configurações avançadas"){AccountSearchTogglePage(title:"Proteger endereço IP nas ligações",key:"pixel.privacy.protectIP",initial:false)})
        rows.append(item("Desativar prévia de links",p+" → Configurações avançadas"){AccountSearchTogglePage(title:"Desativar prévia de links",key:"pixel.privacy.disableLinkPreview",initial:false)})
        rows.append(item("Configurações rigorosas da conta",p){PrivacyStrictView()})
        rows.append(item("Links",p){PrivacyAudienceView(field:.links)})
        rows.append(item("Email",p){SecurityEmail()})
        rows.append(item("Conversas",icon:.chat){AccountConversationSettings()})
        rows.append(item("Salvar no Fotos",c){AccountSearchTogglePage(title:"Salvar no Fotos",key:"pixel.chats.savePhotos",initial:false)})
        rows.append(item("Sugestões de figurinhas",c){AccountSearchTogglePage(title:"Sugestões de figurinhas",key:"pixel.chats.stickers",initial:true)})
        rows.append(item("Backup de conversas",c){AccountBackupView()})
        rows.append(item("Backup criptografado de ponta a ponta",c+" → Backup de conversas"){AccountBackupEncryption()})
        rows.append(item("Exportar conversa",c){ChatExportView()})
        rows.append(item("Transferir conversas para o Android",c){ChatTransferView()})
        rows.append(item("Limpar todas as conversas",c){AccountConversationSettings()})
        rows.append(item("Apagar todas as conversas",c){AccountConversationSettings()})
        rows.append(item("Transcrição de mensagens de voz",c){ChatTranscriptionView()})
        rows.append(item("Processamento Privado",c){ChatPrivateProcessing()})
        rows.append(item("Manter conversas arquivadas",c){AccountSearchTogglePage(title:"Manter conversas arquivadas",key:"pixel.keepArchived",initial:true)})
        rows.append(item("Transferir conversas para o iPhone",c){ChatTransferView()})
        rows.append(item("Transferir histórico de conversas",c){ChatTransferView()})
        rows.append(item("Arquivar todas as conversas",c){AccountConversationSettings()})
        rows.append(item("Reações padrão",c){AccountReactionsView()})
        rows.append(item("Aparência",icon:.palette){AccountAppearanceView()})
        rows.append(item("Temas",ap){PixelThemeCenter()})
        rows.append(item("Tema padrão das conversas",ap){AccountChatThemeView()})
        rows.append(item("Animações",ap){AccountAnimationsView()})
        rows.append(item("Ícone do app",ap){AccountAppAppearance(icons:true)})
        rows.append(item("Tema do app",ap){AccountAppAppearance(icons:false)})
        rows.append(item("Notificações",icon:.notification){AccountNotificationsView()})
        rows.append(item("Notificações no app",n){AccountInAppNotificationView()})
        rows.append(item("Mostrar prévia",n){PrivacyPreviewView()})
        rows.append(item("Redefinir configurações de notificação",n){AccountNotificationsView()})
        rows.append(item("Notificações de mensagens",n){AccountPage("Notificações de mensagens",right:{EmptyView()}){AccountNotificationGroup("Notificações de mensagens",key:"messages")}})
        rows.append(item("Mostrar notificações",n+" → Notificações de mensagens"){AccountSearchTogglePage(title:"Mostrar notificações",key:"pixel.notif.messages.show",initial:true)})
        rows.append(item("Som",n+" → Notificações de mensagens"){AccountSearchSoundPage(key:"pixel.notif.messages.sound",ringtone:false)})
        rows.append(item("Notificações de reações",n+" → Notificações de mensagens"){AccountSearchTogglePage(title:"Notificações de reações",key:"pixel.notif.messages.reactions",initial:true)})
        rows.append(item("Notificações de grupos",n){AccountPage("Notificações de grupos",right:{EmptyView()}){AccountNotificationGroup("Notificações de grupos",key:"groups")}})
        rows.append(item("Mostrar notificações",n+" → Notificações de grupos"){AccountSearchTogglePage(title:"Mostrar notificações",key:"pixel.notif.groups.show",initial:true)})
        rows.append(item("Som",n+" → Notificações de grupos"){AccountSearchSoundPage(key:"pixel.notif.groups.sound",ringtone:false)})
        rows.append(item("Notificações de reações",n+" → Notificações de grupos"){AccountSearchTogglePage(title:"Notificações de reações",key:"pixel.notif.groups.reactions",initial:true)})
        rows.append(item("Toque",n){AccountSearchSoundPage(key:"pixel.notif.ringtone",ringtone:true)})
        rows.append(item("Notificações de atualizações de status",n){AccountPage("Notificações de atualizações de status",right:{EmptyView()}){AccountNotificationGroup("Notificações de atualizações de status",key:"status")}})
        rows.append(item("Mostrar notificações",n+" → Notificações de atualizações de status"){AccountSearchTogglePage(title:"Mostrar notificações",key:"pixel.notif.status.show",initial:true)})
        rows.append(item("Som",n+" → Notificações de atualizações de status"){AccountSearchSoundPage(key:"pixel.notif.status.sound",ringtone:false)})
        rows.append(item("Notificações de reações",n+" → Notificações de atualizações de status"){AccountSearchTogglePage(title:"Notificações de reações",key:"pixel.notif.status.reactions",initial:true)})
        rows.append(item("Horários de foco",n){AccountFocusView()})
        rows.append(item("Limpar contagem",n){AccountBadgeView()})
        rows.append(item("Lembretes",n){AccountSearchTogglePage(title:"Lembretes",key:"pixel.notif.reminders",initial:true)})
        rows.append(item("Lembretes por email",n){AccountSearchTogglePage(title:"Lembretes por email",key:"pixel.notif.email",initial:false)})
        rows.append(item("Silenciadas ou arquivadas",n){AccountMutedView()})
        rows.append(item("Pagamentos",icon:.money){AccountPaymentsView()})
        rows.append(item("Armazenamento e dados",icon:.data){AccountStorageSettings()})
        rows.append(item("Liberar espaço de armazenamento",d){AccountStorageView()})
        rows.append(item("Uso de rede",d){AccountNetworkUsage()})
        rows.append(item("Redefinir estatísticas",d+" → Uso de rede"){AccountNetworkUsage()})
        rows.append(item("Usar menos dados em ligações",d){AccountSearchTogglePage(title:"Usar menos dados em ligações",key:"pixel.storage.lowData",initial:false)})
        rows.append(item("Servidor proxy",d){AccountProxyView()})
        rows.append(item("Qualidade da mídia",d){AccountSearchQualityPage(upload:true)})
        rows.append(item("Qualidade do download automático",d){AccountSearchQualityPage(upload:false)})
        rows.append(item("Baixar mídia automaticamente",d){AccountStorageSettings()})
        rows.append(item("Fotos",d+" → Baixar mídia automaticamente"){AccountSearchDownloadPage(title:"Fotos",key:"pixel.storage.photo",initial:"Wi-Fi e dados celulares")})
        rows.append(item("Áudio",d+" → Baixar mídia automaticamente"){AccountSearchDownloadPage(title:"Áudio",key:"pixel.storage.audio",initial:"Wi-Fi")})
        rows.append(item("Vídeos",d+" → Baixar mídia automaticamente"){AccountSearchDownloadPage(title:"Vídeos",key:"pixel.storage.video",initial:"Wi-Fi")})
        rows.append(item("Documentos",d+" → Baixar mídia automaticamente"){AccountSearchDownloadPage(title:"Documentos",key:"pixel.storage.document",initial:"Wi-Fi")})
        rows.append(item("Redefinir configurações de download automático",d+" → Baixar mídia automaticamente"){AccountStorageSettings()})
        rows.append(item("Arquivo de status",d){AccountSearchTogglePage(title:"Arquivo de status",key:"pixel.storage.statusArchive",initial:true)})
        rows.append(item("Controle parental",icon:.family){AccountParentalView()})
        rows.append(item("Convidar amigos",icon:.hand){AccountInviteView()})
        rows.append(item("Ajuda e feedback",icon:.help){AccountHelpView()})
        rows.append(item("Central de ajuda",h){AccountHelpDetail(title:"Central de ajuda")})
        rows.append(item("Enviar feedback",h){AccountHelpDetail(title:"Enviar feedback")})
        rows.append(item("Termos e Política de Privacidade",h){AccountHelpDetail(title:"Termos e Política de Privacidade")})
        rows.append(item("Denúncias de canais",h){AccountHelpDetail(title:"Denúncias de canais")})
        rows.append(item("Licenças",h){AccountHelpDetail(title:"Licenças")})
        rows.append(item("Pixel Plus",icon:.diamond){PixelPlusView()})
        rows.append(item("Changelog","Pixel Plus"){PixelChangelogView()})
        rows.append(item("Eventos",icon:.calendar){AccountEventsView()})
        return rows
    }
}
private struct AccountSearchTogglePage:View{
    let title:String
    @AppStorage private var value:Bool
    init(title:String,key:String,initial:Bool){self.title=title;_value=AppStorage(wrappedValue:initial,key)}
    var body:some View{AccountPage(title,right:{EmptyView()}){AccountCard{AccountToggle(title:title,value:$value)}.padding(.top,35);AccountNote(text:"Preferência local de demonstração.")}}
}
private struct AccountSearchSoundPage:View{
    let ringtone:Bool
    @AppStorage private var value:String
    init(key:String,ringtone:Bool){self.ringtone=ringtone;_value=AppStorage(wrappedValue:ringtone ? "Padrão":"Nota (Padrão)",key)}
    var body:some View{AccountSoundSheet(selection:$value,ringtone:ringtone).toolbar(.hidden,for:.navigationBar).toolbar(.hidden,for:.tabBar)}
}
private struct AccountSearchQualityPage:View{
    let upload:Bool
    @AppStorage private var value:String
    init(upload:Bool){self.upload=upload;_value=AppStorage(wrappedValue:"Padrão",upload ? "pixel.storage.quality":"pixel.storage.downloadQuality")}
    var body:some View{AccountMediaQuality(title:upload ? "Qualidade da mídia":"Qualidade do download automático",selected:$value,upload:upload)}
}
private struct AccountSearchDownloadPage:View{
    let title:String
    @AppStorage private var value:String
    let choices=["Nunca","Wi-Fi","Wi-Fi e dados celulares"]
    init(title:String,key:String,initial:String){self.title=title;_value=AppStorage(wrappedValue:initial,key)}
    var body:some View{AccountPage(title,right:{EmptyView()}){AccountCard{ForEach(choices,id:\.self){opt in Button{value=opt}label:{AccountChoiceRow(title:opt,selected:value==opt)}.buttonStyle(.plain);if opt != choices.last{AccountDivider()}}}.padding(.top,35)}}
}
