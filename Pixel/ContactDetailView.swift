import SwiftUI
import UIKit

struct ContactDetailView: View {
    @EnvironmentObject private var model:PixelStore
    let id:UUID;var onSearch:()->Void={};var fromCalls=false;var onCallDemo:((PixelCallKind)->Void)?=nil;var authorized=false
    var body:some View {
        PixelLockGate(required:model.chat(id)?.locked==true,authorized:authorized){
            ContactDetailContent(id:id,onSearch:onSearch,fromCalls:fromCalls,onCallDemo:onCallDemo)
        }
        // Owning the hidden tab bar at the destination also covers locked
        // contact details and prevents the chat's onDisappear from showing it.
        .modifier(PixelAccountTabHidden())
        .background(PixelDestinationTabBarAnchor(hidden:true).frame(width:0,height:0))
    }
}
private enum PixelContactAvatarPresentation:Identifiable{
    case photo
    case status(story:UpdateStory,sequence:[UpdateStory],segment:Int)
    var id:String{
        switch self{case .photo:return "photo";case .status:return "status"}
    }
}
private struct ContactDetailContent: View {
    @Environment(\.pixelAccent) private var pixelGreen
    
    @EnvironmentObject private var model:PixelStore;@Environment(\.dismiss)private var dismiss
    let id:UUID; var onSearch:()->Void = {};var fromCalls=false;var onCallDemo:((PixelCallKind)->Void)?=nil
    @State private var callCameraPreview=false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var contactAvatarZoom
    @State private var avatarPresentation:PixelContactAvatarPresentation?
    @State private var offset:CGFloat=0;@State private var newName="";@State private var editing=false;@State private var notice="";@State private var noticeOpen=false;@State private var confirmClear=false;@State private var showExport=false;@State private var showSearch=false;@State private var query="";@State private var muted=false;@State private var showNotifications=false;@State private var showTemporary=false;@State private var showTheme=false;@State private var showStarred=false;@State private var showMedia=false;@State private var confirmBlock=false;@State private var showLanguage=false
    @State private var headerHeight:CGFloat=54
    @State private var showIdentity=false
    @State private var showAddGroup=false
    @State private var showCreateGroup=false
    @State private var openIdentityChat=false
    @State private var pendingIdentityCall:PixelCallKind?
    @State private var directChatRoute:UUID?
    private var commonGroups:[Conversation]{
        model.conversations.filter{$0.group && !$0.isBroadcast && $0.groupPreferences?.leftGroup != true && $0.groupPreferences?.members.contains(id)==true}
    }
    private var commonGroupsTitle:String{
        commonGroups.isEmpty ? "Nenhum grupo em comum" : commonGroups.count==1 ? "1 grupo em comum" : "\(commonGroups.count) grupos em comum"
    }
    @State private var changeLock=false
    @State private var confirmReport=false
    @State private var reportComplete=false
    @AppStorage("pixel.temporary.conversations") private var temporaryData=Data()
    @AppStorage("pixel.temporary.duration") private var defaultDuration="Desativada"
    @State private var showSavePhotos=false
    @AppStorage("pixel.chats.transcriptionLanguage") private var transcriptionLanguage="português (Brasil)"
    @AppStorage("pixel.theme.wallpaper") private var wallpaper=0
    @AppStorage("pixel.theme.bubble") private var bubble=0x783c27
    @AppStorage("pixel.theme.photo") private var imageData=Data()
    @AppStorage("pixel.theme.brightness") private var brightness=0.15
    @AppStorage("pixel.theme.pattern") private var pattern=false
    @AppStorage("pixel.profile.mood.emoji") private var profileRecadoEmoji=""
    @AppStorage("pixel.profile.mood.expiry") private var profileRecadoExpiry:Double=0
    private var detailRecado:PixelChatRecado?{
        if chat?.title.hasPrefix("Minhas notas")==true{
            return PixelChatRecado.own(text:model.profile.bio,emoji:profileRecadoEmoji,expiry:profileRecadoExpiry)
        }
        return chat?.localVisibleRecado
    }
    var chat:Conversation?{model.chat(id)};var title:String{chat?.title ?? "Contato"}
    private var starredCount:Int { chat?.messages.filter{$0.starred==true}.count ?? 0 }
    private var media:[Message] { (chat?.messages ?? []).filter { message in
        ["voice","sticker","image","photo","video","album","document","file"].contains(message.kind ?? "") || message.text.localizedCaseInsensitiveContains("https://") || message.text.localizedCaseInsensitiveContains("http://")
    } }
    private var temporaryDuration:String { ((try? JSONDecoder().decode([String:String].self,from:temporaryData)) ?? [:])[id.uuidString] ?? defaultDuration }
    private var compact:CGFloat{min(1,max(0,(offset-110)/80))}
    var body:some View{GeometryReader{geo in
        let top=geo.safeAreaInsets.top
        ZStack(alignment:.top){pixelBackground.ignoresSafeArea(.container);ScrollView{VStack(spacing:18){Color.clear.frame(height:PixelDetailAvatarLayout.spacer(top:top,headerHeight:headerHeight,stackSpacing:18)).background{GeometryReader{g in Color.clear.preference(key:PixelOffsetKey.self,value:-g.frame(in:.named("contact-scroll")).minY)}};VStack(spacing:12){
                VStack(spacing:0){
                    if let recado=detailRecado{
                        PixelDeadlineView(deadline:recado.expiresAt){now in
                            if recado.isActive(at:now){PixelProfileRecadoBadge(recado:recado)}
                        }
                    }
                    contactAvatar
                }
                Text(title).font(.title.weight(.bold)).multilineTextAlignment(.center);Text(chat?.phone?.isEmpty == false ? (chat?.phone ?? "") : "@\(chat?.username ?? title.lowercased().split(separator:" ").joined())").font(.system(size:17)).foregroundStyle(pixelMuted)}.padding(.bottom,8)
            ViewThatFits(in:.horizontal) {
                HStack(alignment:.top,spacing:10){quickActions}
                    .frame(minWidth:286,maxWidth:.infinity)
                LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:12),count:2),spacing:12){quickActions}
            }.padding(.bottom,14)
            card{row("Mídia, links e docs",icon:"photo",value:media.isEmpty ? "Nenhum":"\(media.reduce(0){$0+($1.isMediaAlbum ? ($1.albumMedia?.count ?? 0):1)})"){showMedia=true};divider;if fromCalls{row("Liberar espaço de armazenamento",icon:"externaldrive",value:"Mídias locais"){showMedia=true};divider};row("Favoritas",icon:"star",value:starredCount==0 ? "Nenhuma":"\(starredCount)"){showStarred=true}}
            card{row("Notificações",icon:"bell",value:chat?.muted==true ? "Silenciadas":""){showNotifications=true};divider;row("Tema da conversa",icon:"paintpalette"){showTheme=true};divider;row("Salvar no Fotos",icon:"square.and.arrow.down",value:chat?.savePhotosPreference ?? "Padrão"){showSavePhotos=true}}
            card{row("Mensagens temporárias",icon:"timer",value:temporaryDuration){showTemporary=true};divider;row("Idioma de transcrição",icon:"doc.text",subtitle:transcriptionLanguage){showLanguage=true};divider;row(chat?.locked==true ? "Destrancar conversa":"Trancar conversa",asset:"GroupPNGLockChat",value:chat?.locked==true ? "Ativada":"Desativada"){changeLock=true};divider;row("Conversa restrita",icon:"shield.lefthalf.filled",value:"Não conectada"){unavailable("Conversa restrita")};divider;row("Criptografia",icon:"lock",subtitle:"Não configurada nesta versão local."){unavailable("Criptografia")}}
            card{row(chat?.isUnknownSender==true ? "Adicionar aos contatos":"Dados do contato",icon:"person.crop.circle"){
                    if chat?.isUnknownSender==true{editing=true;newName=title}else{showIdentity=true}
                }
                if chat?.isUnknownSender==true && chat?.trustedSender != true && chat?.blocked != true{divider;row("Marcar como confiável",icon:"checkmark.shield"){model.markSenderTrusted(id)}}}
            Text(commonGroupsTitle).font(.system(size:20,weight:.bold)).frame(maxWidth:.infinity,alignment:.leading).padding(.leading,20)
            card{
                row("Criar grupo com "+title,icon:"plus.circle"){showCreateGroup=true}
                divider
                row("Adicionar ao grupo",icon:"person.2.badge.plus"){showAddGroup=true}
                ForEach(commonGroups){group in
                    divider
                    NavigationLink{ChatView(id:group.id)}label:{
                        HStack(spacing:15){
                            Avatar(initials:group.initials,color:group.color,size:42,photoJPEG:group.groupPreferences?.photoJPEG)
                            VStack(alignment:.leading,spacing:3){
                                Text(group.title).font(.system(size:17)).foregroundStyle(pixelInk).lineLimit(1)
                                let members=(group.groupPreferences?.members ?? []).compactMap{model.chat($0)?.title}.joined(separator:", ")
                                if !members.isEmpty{Text(members).font(.system(size:14)).foregroundStyle(pixelMuted).lineLimit(1)}
                            }
                            Spacer(minLength:4)
                            Image(systemName:"chevron.right").font(.system(size:14)).foregroundStyle(pixelMuted)
                        }.padding(.horizontal,20).frame(minHeight:57).contentShape(Rectangle())
                    }.buttonStyle(.plain)
                }
            }
            card{PixelFileShareButton(files:chat.flatMap{PixelSharedFile.contact($0)}.map{[$0]} ?? []){actionLabel("Compartilhar contato",color:pixelGreen)};divider;Button{model.toggleFavorite(id)}label:{actionLabel(chat?.favorite==true ? "Remover dos favoritos":"Adicionar aos favoritos",color:pixelGreen)};divider;Button{unavailable("Adicionar à lista")}label:{actionLabel("Adicionar à lista",color:pixelGreen)};divider;Button{showExport=true}label:{actionLabel("Exportar conversa",color:pixelGreen)};divider;Button{confirmClear=true}label:{actionLabel("Limpar conversa",color:.red)}}
            card{Button{confirmBlock=true}label:{actionLabel(chat?.blocked==true ? "Desbloquear \(title)":"Bloquear \(title)",color:.red)};divider;Button{confirmReport=true}label:{actionLabel("Denunciar \(title)",color:.red)}}
            // No floating tab bar or reserved footer on this destination.
            Color.clear.frame(height:30)
        }.padding(.horizontal,16)}.coordinateSpace(name:"contact-scroll").defaultScrollAnchor(.top).scrollIndicators(.hidden)
            .scrollClipDisabled().modifier(PixelAccountScrollTracking(offset:$offset))
            contactHeader(top:top)}
        .ignoresSafeArea(.container,edges:.top)}
        .background(pixelBackground.ignoresSafeArea(.container))
        .toolbar(.hidden,for:.navigationBar)
        .toolbar(.hidden,for:.tabBar)
        .toolbarBackground(.hidden,for:.tabBar)
        .navigationDestination(item:$directChatRoute){chatID in ChatView(id:chatID)}
        .fullScreenCover(isPresented:$callCameraPreview){PixelCallCameraPreview(title:model.chat(id)?.title ?? "Contato")}
        .fullScreenCover(item:$avatarPresentation){presentation in
            contactAvatarViewer(presentation)
        }
        .sheet(isPresented:$showIdentity,onDismiss:{
            if openIdentityChat{
                openIdentityChat=false
                if fromCalls{directChatRoute=id}else{dismiss()}
            }else if let kind=pendingIdentityCall{
                pendingIdentityCall=nil
                if let onCallDemo{onCallDemo(kind)}else if kind == .video{callCameraPreview=true}else{unavailable(kind.rawValue)}
            }
        }){
            ContactIdentitySheet(id:id,onConversation:{openIdentityChat=true;showIdentity=false},onCall:{kind in pendingIdentityCall=kind;showIdentity=false})
        }
        .sheet(isPresented:$showAddGroup){ContactGroupPicker(contactID:id)}
        .pixelBottomSheet(isPresented:$showSavePhotos){PixelConversationSavePhotosSheet(id:id)}
        .sheet(isPresented:$showCreateGroup){
            GroupCreationDemo(initialMembers:[id]){newID in
                DispatchQueue.main.asyncAfter(deadline:.now()+0.35){directChatRoute=newID}
            }
        }
        .pixelBottomSheet(isPresented:$showExport){
            if let chat{ChatExportOptions(chat:chat){_ in}.presentationDetents([.height(370),.large]).pixelBottomSheetLayout([.height(370),.large])}
        }
        .sheet(isPresented:$showNotifications){PixelNavigationStack{AccountConversationNotifications(id:id)}}.sheet(isPresented:$showTemporary){PixelNavigationStack{AccountChoicePage(title:"Mensagens temporárias",heading:"Duração",options:["Desativada","24 horas","7 dias","90 dias"],selected:Binding(get:{temporaryDuration},set:{duration in var values=(try? JSONDecoder().decode([String:String].self,from:temporaryData)) ?? [:];values[id.uuidString]=duration;if let encoded=try? JSONEncoder().encode(values){temporaryData=encoded}}),note:"Preferência salva apenas para esta conversa. Nenhuma mensagem será apagada automaticamente nesta prévia.",keepTab:false,headerTopPadding:14)}}.sheet(isPresented:$showLanguage){ChatLanguageSheet(selection:$transcriptionLanguage)}.sheet(isPresented:$editing){EditContactSheet(id:id)}.onChange(of:chat == nil){_,gone in if gone {dismiss()}}.alert(notice,isPresented:$noticeOpen){Button("OK",role:.cancel){}}message:{Text("Recurso de demonstração local; serviços de rede ainda não conectados.")}.alert("Limpar conversa?",isPresented:$confirmClear){Button("Cancelar",role:.cancel){};Button("Limpar",role:.destructive){model.clearConversation(id)}}message:{Text("As mensagens locais desta conversa serão removidas.")}
        .alert(chat?.blocked==true ? "Desbloquear contato?":"Bloquear contato?",isPresented:$confirmBlock){Button("Cancelar",role:.cancel){};Button(chat?.blocked==true ? "Desbloquear":"Bloquear",role:.destructive){model.toggleBlock(id)}}message:{Text("A preferência é salva apenas neste protótipo local.")}
        .confirmationDialog("Denunciar contato?",isPresented:$confirmReport,titleVisibility:.visible){
            Button("Denunciar",role:.destructive){model.reportSender(id,block:false);reportComplete=true}
            Button("Denunciar e bloquear",role:.destructive){model.reportSender(id,block:true);reportComplete=true}
            Button("Cancelar",role:.cancel){}
        }message:{Text("Nenhuma mensagem será compartilhada. Esta ação afeta somente o protótipo local.")}
        .alert("Denúncia registrada localmente",isPresented:$reportComplete){Button("OK",role:.cancel){}}
        .pixelBottomSheet(isPresented:$changeLock){LockChangeSheet(id:id){DispatchQueue.main.asyncAfter(deadline:.now()+0.25){dismiss()}}}
        .sheet(isPresented:$showStarred){PixelNavigationStack{AccountStarredView(conversationID:id)}}
        .sheet(isPresented:$showMedia){PixelNavigationStack{
            AccountPage("Mídia, links e docs",right:{EmptyView()}){
                if media.isEmpty{AccountNote(text:"Não há itens de mídia ou links nesta conversa.",centered:true).padding(.top,24)}
                else{
                    AccountCard{
                        ForEach(media){message in
                            if message.isMediaAlbum{
                                NavigationLink{PixelAlbumViewer(message:message)}label:{AccountRow(title:chatMessageSnippet(message),icon:.document,subtitle:message.date.formatted(date:.numeric,time:.shortened))}.buttonStyle(.plain)
                            }else if let movie=message.videoMedia{
                                NavigationLink{PixelMovieViewer(media:movie)}label:{AccountRow(title:"Vídeo",icon:.document,subtitle:message.date.formatted(date:.numeric,time:.shortened))}.buttonStyle(.plain)
                            }else if let jpeg=message.photoJPEG{
                                NavigationLink{PixelPhotoViewer(data:jpeg)}label:{AccountRow(title:"Foto",icon:.document,subtitle:message.date.formatted(date:.numeric,time:.shortened))}.buttonStyle(.plain)
                            }else{AccountRow(title:mediaLabel(message),subtitle:message.date.formatted(date:.numeric,time:.shortened),arrow:false)}
                            if message.id != media.last?.id{AccountDivider()}
                        }
                    }.padding(.top,24)
                    NavigationLink{GroupStorageView(id:id)}label:{AccountCard{AccountRow(title:"Liberar espaço de armazenamento")}}.buttonStyle(.plain).padding(.top,16)
                }
            }
        }}
        .sheet(isPresented:$showSearch){PixelNavigationStack{List{ForEach((chat?.messages ?? []).filter{query.isEmpty || $0.text.localizedCaseInsensitiveContains(query)}){m in Text(m.text)}}.searchable(text:$query,prompt:"Pesquisar mensagens").navigationTitle("Pesquisar").toolbar{ToolbarItem(placement:.confirmationAction){Button("Concluir"){showSearch=false}}}}}.sheet(isPresented:$showTheme){PixelNavigationStack{VStack{ZStack{PixelWallpaper(choice:wallpaper,imageData:imageData,brightness:brightness,pattern:pattern);Text("Prévia da conversa").font(.body).foregroundStyle(ChatColors.foreground(for:bubble)).padding(12).background(appearanceColor(bubble),in:RoundedRectangle(cornerRadius:18))}.frame(height:300).clipShape(RoundedRectangle(cornerRadius:22)).padding(24);Text("Tema padrão").font(.title2.bold());Text("Prévia da aparência atual").foregroundStyle(pixelMuted)}.navigationTitle("Tema da conversa").toolbar{ToolbarItem(placement:.confirmationAction){Button("Concluir"){showTheme=false}}}}}
    }
    private var contactAvatar:some View{
        PixelContactStatusAvatar(chat:chat,size:120)
            .modifier(PixelPhotoZoomSource(id:id,namespace:contactAvatarZoom,cornerRadius:60))
            .contentShape(Circle())
            .gesture(
                LongPressGesture(minimumDuration:0.42,maximumDistance:12)
                    .exclusively(before:TapGesture())
                    .onEnded{value in
                        switch value{
                        case .first(let completed):
                            if completed{openAvatarPhoto()}
                        case .second:
                            openAvatarTap()
                        }
                    }
            )
            .accessibilityHidden(false)
            .accessibilityElement(children:.ignore)
            .accessibilityLabel("Avatar de "+title)
            .accessibilityHint(model.contactStatusRing(for:id) != .none ? "Toque para visualizar o status ou mantenha pressionado para ver a foto":"Toque para ver a foto do perfil")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction{openAvatarTap()}
            .accessibilityAction(named:Text("Ver foto do perfil")){openAvatarPhoto()}
    }
    private func openAvatarTap(){
        guard avatarPresentation==nil,chat != nil else{return}
        guard model.contactStatusRing(for:id) != .none else{openAvatarPhoto();return}
        let active=model.statusInbox.activeStories(for:id).sorted{
            ($0.createdAt ?? .distantPast)<($1.createdAt ?? .distantPast)
        }
        guard !active.isEmpty else{openAvatarPhoto();return}
        let story=active.first{story in
            (0..<max(1,story.frames)).contains{model.statusInbox.viewed[story.id]?.contains($0) != true}
        } ?? active[0]
        let segment=(0..<max(1,story.frames)).first{model.statusInbox.viewed[story.id]?.contains($0) != true} ?? 0
        avatarPresentation = .status(story:story,sequence:active,segment:segment)
    }
    private func openAvatarPhoto(){
        guard avatarPresentation==nil,chat != nil else{return}
        avatarPresentation = .photo
    }
    @ViewBuilder private func contactAvatarViewer(_ presentation:PixelContactAvatarPresentation)->some View{
        let content=avatarPresentationContent(presentation)
        if #available(iOS 18.0,*),!reduceMotion{
            content.navigationTransition(.zoom(sourceID:id,in:contactAvatarZoom))
        }else if #available(iOS 27.0,*){
            content.navigationTransition(.crossFade)
        }else{content}
    }
    @ViewBuilder private func avatarPresentationContent(_ presentation:PixelContactAvatarPresentation)->some View{
        switch presentation{
        case .photo:
            PixelContactProfilePhotoViewer(name:title,initials:chat?.initials ?? "?",color:chat?.color ?? 0,
                photoJPEG:chat?.groupPreferences?.photoJPEG,onClose:{avatarPresentation=nil})
        case .status(let story,let sequence,let segment):
            StatusViewerDemo(initialStory:story,initialSegment:segment,sequence:sequence,
                onClose:{avatarPresentation=nil},onHide:{model.hideIncomingStatus($0)},onPublish:{_ in},
                onViewSegment:{id,segment in model.markStatusViewed(id,segment:segment)},
                isLiked:{id,segment in model.isIncomingStatusLiked(id,segment:segment)},
                onToggleLike:{id,segment in model.toggleIncomingStatusLike(id,segment:segment)})
        }
    }
    private func contactHeader(top: CGFloat) -> some View {
        VStack(spacing:0) {
            Color.clear.frame(height:top)
            AccountHeaderLayout{
                PixelRoundButton(icon:"chevron.left",glyph:23,label:"Voltar"){dismiss()}
                Text(compact>0.55 ? title:"Dados do contato")
                    .font(.headline).lineLimit(2).minimumScaleFactor(0.85)
                    .multilineTextAlignment(.center).accessibilityAddTraits(.isHeader)
                Button{newName=title;editing=true}label:{
                    Text("Editar").font(.body).padding(.horizontal,16)
                        .frame(minHeight:44).pixelGlass(Capsule(),interactive:true)
                }.buttonStyle(.plain)
            }.padding(.horizontal,16)
                .background{GeometryReader{g in Color.clear.preference(key:AccountHeaderHeightKey.self,value:g.size.height)}}
        }
        // Same continuous glass material as the profile reference. At rest,
        // only the app background is visible; as genuine scroll begins, the
        // material replaces it and samples the content underneath. No mask.
        .background{PixelScrollHeaderBackdrop(offset:max(0,offset))}
        .onPreferenceChange(AccountHeaderHeightKey.self){height in
            if height.isFinite{headerHeight=max(54,height)}
        }
    }
    private func card<V:View>(@ViewBuilder _ content:()->V)->some View{VStack(spacing:0,content:content).background(pixelCard,in:RoundedRectangle(cornerRadius:25)).clipShape(RoundedRectangle(cornerRadius:25))}
    private var divider:some View{Rectangle().fill(pixelInk.opacity(0.10)).frame(height:0.5).padding(.leading,60).padding(.trailing,16)}
    @ViewBuilder private var quickActions:some View{
        if fromCalls {NavigationLink{ChatView(id:id)}label:{quickLabel("Conversar",icon:"bubble.left")}.buttonStyle(.plain)}
        quick("Ligar",icon:"phone"){if let onCallDemo{onCallDemo(.voice)}else{unavailable("Ligação")}}
        quick("Vídeo",icon:"video"){if let onCallDemo{onCallDemo(.video)}else{callCameraPreview=true}}
        quick("Pix",icon:"diamond"){unavailable("Pix")}
        if !fromCalls {quick("Pesquisar",icon:"magnifyingglass"){onSearch()}}
    }
    private func quickLabel(_ label:String,icon:String)->some View{
        VStack(spacing:8){
            Image(systemName:icon).font(.system(size:24,weight:.regular))
                .frame(width:60,height:48).pixelGlass(Capsule(),interactive:true)
            Text(label).font(.caption).multilineTextAlignment(.center).fixedSize(horizontal:false,vertical:true)
        }.frame(minWidth:64,maxWidth:.infinity).contentShape(Rectangle())
    }
    private func mediaLabel(_ message:Message)->String{
        switch message.kind{
        case "voice":return "Mensagem de voz • \(message.duration ?? 0)s"
        case "sticker":return "Figurinha"
        case "image","photo":return "Foto"
        case "video":return "Vídeo"
        case "document","file":return "Documento"
        default:return message.text
        }
    }
    private func quick(_ label:String,icon:String,action:@escaping()->Void)->some View{Button(action:action){quickLabel(label,icon:icon)}.buttonStyle(.plain)}
    private func row(_ label:String,icon:String="",asset:String?=nil,subtitle:String?=nil,value:String="",action:@escaping()->Void)->some View{Button(action:action){HStack(spacing:14){contactSettingsIcon(symbol:icon,asset:asset);VStack(alignment:.leading,spacing:3){Text(label).font(.system(size:17));if let subtitle{Text(subtitle).font(.system(size:13)).foregroundStyle(pixelMuted).fixedSize(horizontal:false,vertical:true)}};Spacer(minLength:4);if !value.isEmpty{Text(value).font(.subheadline).foregroundStyle(pixelMuted).multilineTextAlignment(.trailing).lineLimit(2)};Image(systemName:"chevron.right").font(.system(size:12,weight:.semibold)).foregroundStyle(pixelAdaptiveColor(dark:0x595959,light:0x757575))}.padding(.horizontal,16).padding(.vertical,12).frame(minHeight:50).contentShape(Rectangle())}.buttonStyle(.plain)}
    @ViewBuilder private func contactSettingsIcon(symbol:String,asset:String?)->some View{
        if let tint=PixelSettingsIconColor.contact(symbol:symbol,asset:asset){
            PixelSettingsIconTile(background:tint.color){
                if let asset{
                    Image(asset).renderingMode(.template).resizable().scaledToFit()
                        .frame(width:24,height:24)
                }else if symbol=="person.2.badge.plus"{
                    // The badge makes this SF Symbol unusually wide. Fit the
                    // complete artwork (including +) inside a 22pt box,
                    // leaving 5pt clearance on all sides of the 32pt tile.
                    Image(systemName:symbol).resizable().scaledToFit()
                        .frame(width:22,height:22)
                }else{
                    Image(systemName:symbol).font(.system(size:20,weight:.regular))
                }
            }
            // Keep the original row's vertical reservation; its padding
            // provides room for the square without changing row height.
            .frame(width:32,height:24)
        }else{
            Group{
                if let asset{Image(asset).renderingMode(.template).foregroundStyle(pixelInk)}
                else{Image(systemName:symbol).font(.system(size:22,weight:.regular))}
            }.frame(width:32).accessibilityHidden(true)
        }
    }
    private func actionLabel(_ label:String,color:Color)->some View{Text(label).font(.body).foregroundStyle(color).frame(maxWidth:.infinity,alignment:.leading).padding(.horizontal,20).padding(.vertical,10).frame(minHeight:51).contentShape(Rectangle())}
    private func unavailable(_ title:String){notice=title;noticeOpen=true}
}

/// A photo is only offered to the system share sheet after a deliberate tap.
/// If no local picture exists, show the familiar initial avatar instead.
private struct PixelContactProfilePhotoViewer:View{
    let name:String
    let initials:String
    let color:Int
    let photoJPEG:Data?
    let onClose:()->Void
    private var photo:UIImage?{photoJPEG.flatMap{UIImage(data:$0)}}
    private var shareFiles:[PixelSharedFile]{
        guard let bytes=photoJPEG,photo != nil else{return []}
        return [PixelSharedFile(name:"Foto-do-perfil.jpg",data:bytes,kind:.photo)]
    }
    var body:some View{
        GeometryReader{geo in
            ZStack(alignment:.top){
                Color(red:0.045,green:0.045,blue:0.045).ignoresSafeArea()
                Group{
                    if let photo{
                        Image(uiImage:photo).resizable().scaledToFit()
                            .accessibilityLabel("Foto de perfil de "+name)
                    }else{
                        Avatar(initials:initials,color:max(0,color),size:max(1,min(geo.size.width,geo.size.height-130)))
                            .accessibilityHidden(false).accessibilityLabel("Avatar de "+name+", sem foto de perfil")
                    }
                }.frame(width:geo.size.width,height:max(1,geo.size.height-116))
                    .frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.center)
                AccountHeader(title:"Dados do contato",left:.close,leftLabel:"Fechar foto",action:onClose){
                    PixelFileShareButton(files:shareFiles){
                        Image(systemName:"square.and.arrow.up").font(.system(size:24,weight:.regular))
                            .frame(width:44,height:44)
                            .foregroundStyle(.white)
                            .pixelGlass(Circle(),interactive:true)
                    }.accessibilityLabel("Compartilhar foto do perfil")
                }.padding(.top,2)
            }
        }.preferredColorScheme(.dark)
            .toolbar(.hidden,for:.navigationBar)
            .toolbar(.hidden,for:.tabBar)
            .accessibilityAction(.escape){onClose()}
    }
}
