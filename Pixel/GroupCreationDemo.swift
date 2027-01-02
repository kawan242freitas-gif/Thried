import SwiftUI

struct DemoGroupPreferences:Codable,Equatable{
    var members:[UUID]=[]
    var duration="Desativada"
    var add="Todos"
    var share="Somente admins"
    var approval=false
    var message="Todos"
    var edit="Todos"
    var cover:Int?=nil
    var photoJPEG:Data?=nil
    var adminIDs:[UUID]?=nil
    var memberTag:String?=nil
    var memberChanges:[String]?=nil
    var historyPermission:String?=nil
    var themeBubble:Int?=nil
    var themeWallpaper:Int?=nil
    var themeBrightness:Double?=nil
    var themePattern:Bool?=nil
    var themeParallax:Bool?=nil
    var themePhoto:Data?=nil
    var defaultReactions:[String]?=nil
    var savePhotos:String?=nil
    var notifyScope:String?=nil
    var muteMessages:String?=nil
    var muteCalls:String?=nil
    var alertTone:String?=nil
    var callTone:String?=nil
    var restricted:Bool?=nil
    var leftGroup:Bool?=nil
    var groupReportedAt:Date?=nil
    // Optional fields preserve compatibility with conversations saved in earlier builds.
    var description:String?=nil
    var communityName:String?=nil
    var communityMemberCount:Int?=nil
    var announcement:Bool?=nil
    var membersKnown:Bool?=nil
}
private enum GroupCreationStep:Hashable{case members,details,temporary,permissions,permission(String)}
struct GroupCreationDemo:View{
    @Environment(\.pixelAccent) private var pixelGreen
    
    @EnvironmentObject private var model:PixelStore
    @Environment(\.dismiss) private var dismiss
    var initialMembers:Set<UUID>=[]
    var onCreate:(UUID)->Void
    @State private var initialized=false
    @State private var discardGroup=false
    @State private var step=GroupCreationStep.members
    @State private var selected=Set<UUID>()
    @State private var search=""
    @State private var name=""
    @State private var prefs=DemoGroupPreferences()
    @State private var photo=false
    @State private var creationMemberHeaderHeight:CGFloat=129
    @State private var creationMemberScrollOffset:CGFloat=0
    private var people:[Conversation]{model.conversations.filter{$0.isPerson && !$0.isUnknownSender && !$0.title.hasPrefix("Minhas notas")}}
    private var chosen:[Conversation]{people.filter{selected.contains($0.id)}}
    private var contacts:[Conversation]{people.filter{search.isEmpty || $0.title.localizedCaseInsensitiveContains(search) || ($0.phone ?? "").localizedCaseInsensitiveContains(search) || ($0.username ?? "").localizedCaseInsensitiveContains(search)}}
    private var letters:[String]{Array(Set(contacts.map{String($0.title.prefix(1)).uppercased()})).sorted()}
    var body:some View{
        VStack(spacing:0){
            switch step{
            case .members:memberScreen
            case .details:detailsScreen
            case .temporary:temporaryScreen
            case .permissions:permissionsScreen
            case .permission(let name):permissionScreen(name)
            }
        }.background(accountSheetBackground).presentationCornerRadius(38).presentationDetents([.large]).presentationDragIndicator(.hidden)
        .onAppear{if !initialized{initialized=true;selected=initialMembers.intersection(Set(people.map(\.id)))}}
        .interactiveDismissDisabled(!selected.isEmpty || !name.isEmpty)
        .overlay{if discardGroup{discardOverlay}}
        .sheet(isPresented:$photo){GroupPhotoLibrary(title:"Adicionar foto do grupo"){data in prefs.photoJPEG=data;prefs.cover=nil}}
    }
    private var memberScreen:some View{
        ZStack(alignment:.top){
            ScrollViewReader{reader in
                ZStack(alignment:.trailing){
                    ScrollView{
                        VStack(spacing:0){
                            Color.clear.frame(height:0).background{GeometryReader{g in
                                Color.clear.preference(key:PixelOffsetKey.self,value:creationMemberHeaderHeight-g.frame(in:.named("group-create-members")).minY)
                            }}
                            VStack(alignment:.leading,spacing:24){
                                if !chosen.isEmpty{
                                    ScrollView(.horizontal){HStack(spacing:10){ForEach(chosen){c in memberBadge(c)}}.padding(16)}
                                        .scrollIndicators(.hidden).background(accountSheetCard,in:RoundedRectangle(cornerRadius:25))
                                }
                                if search.isEmpty && !initialMembers.isEmpty{
                                    contactSection("Deste grupo",list:contacts.filter{initialMembers.contains($0.id)})
                                }else if search.isEmpty && !contacts.isEmpty{
                                    contactSection("Contatos frequentes",list:Array(contacts.prefix(8)))
                                }
                                ForEach(letters,id:\.self){letter in
                                    contactSection(letter,list:contacts.filter{String($0.title.prefix(1)).uppercased()==letter}).id(letter)
                                }
                                if contacts.isEmpty{ContentUnavailableView("Nenhum contato",systemImage:"person.crop.circle")}
                            }.padding(.horizontal,16).padding(.bottom,30)
                        }
                    }
                    .coordinateSpace(name:"group-create-members")
                    .contentMargins(.top,creationMemberHeaderHeight,for:.scrollContent)
                    .modifier(PixelAccountScrollTracking(offset:$creationMemberScrollOffset))
                    .scrollIndicators(.hidden).scrollDismissesKeyboard(.interactively)
                    if search.isEmpty && !letters.isEmpty{
                        VStack(spacing:0){
                            ForEach(Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ#"),id:\.self){char in
                                Button{withAnimation(.snappy){reader.scrollTo(String(char),anchor:.top)}}label:{
                                    Text(String(char)).font(.system(size:10)).foregroundStyle(pixelGreen).frame(width:14,height:13)
                                }.buttonStyle(.plain)
                            }
                            Image(systemName:"person.2.fill").font(.system(size:10)).foregroundStyle(pixelGreen)
                        }.padding(.top,creationMemberHeaderHeight)
                    }
                }
            }
            VStack(spacing:0){
                HStack(spacing:12){
                    PixelRoundButton(icon:"xmark",glyph:25,label:"Fechar"){if selected.isEmpty{dismiss()}else{discardGroup=true}}
                    VStack(spacing:2){
                        Text("Adicionar membros").font(.system(size:16,weight:.semibold)).lineLimit(1).minimumScaleFactor(0.75)
                        Text("\(selected.count)/1.499").font(.system(size:11))
                    }.frame(maxWidth:.infinity)
                    greenButton("Avançar",enabled:!selected.isEmpty){step = .details}
                }.padding(.horizontal,16).padding(.vertical,14)
                PixelSearchField(text:$search,placeholder:"Nome, telefone, @nomedeusuario ou…",glass:true)
                    .padding(.horizontal,16).padding(.bottom,12)
            }
            .background{GeometryReader{g in Color.clear.preference(key:AccountHeaderHeightKey.self,value:g.size.height)}}
            .background{PixelScrollHeaderBackdrop(offset:creationMemberScrollOffset,base:accountSheetBackground)}
            .zIndex(1)
        }
        .onPreferenceChange(AccountHeaderHeightKey.self){height in
            if height.isFinite{creationMemberHeaderHeight=max(54,height)}
        }
    }
    private func memberBadge(_ c:Conversation)->some View{Button{selected.remove(c.id)}label:{VStack(spacing:6){Avatar(initials:c.initials,color:c.color,size:56).overlay(alignment:.topTrailing){Image(systemName:"xmark").font(.system(size:14,weight:.semibold)).frame(width:23,height:23).background(pixelMuted,in:Circle()).offset(x:4,y:-3)};Text(c.title).font(.system(size:12)).lineLimit(1).frame(width:65)}.frame(width:65)}.buttonStyle(.plain).accessibilityLabel("Remover "+c.title)}
    private func contactSection(_ title:String,list:[Conversation])->some View{VStack(alignment:.leading,spacing:9){AccountSectionLabel(title:title);AccountCard(sheet:true){ForEach(list){c in Button{if selected.contains(c.id){selected.remove(c.id)}else if selected.count<1499{selected.insert(c.id)}}label:{HStack(spacing:16){Avatar(initials:c.initials,color:c.color,size:40);VStack(alignment:.leading,spacing:3){Text(c.title).font(.system(size:17,weight:.semibold)).lineLimit(1).truncationMode(.tail);if let phone=c.phone{Text(phone).font(.system(size:13)).foregroundStyle(pixelMuted)}};Spacer();Image(systemName:selected.contains(c.id) ? "checkmark.circle.fill":"circle").font(.system(size:23)).foregroundStyle(selected.contains(c.id) ? pixelGreen:pixelMuted)}.padding(.horizontal,20).frame(minHeight:51).contentShape(Rectangle())}.buttonStyle(.plain);if c.id != list.last?.id{AccountDivider(leading:76)}}}}}
    private var detailsScreen:some View{VStack(spacing:0){
        AccountHeader(title:"Novo grupo",action:{step = .members}){greenButton("Criar",enabled:!selected.isEmpty){createGroup()}}.padding(.top,12)
        ScrollView{VStack(alignment:.leading,spacing:24){
            AccountCard(sheet:true){HStack(spacing:16){Button{photo=true}label:{Group{if let data=prefs.photoJPEG{GroupChosenPhoto(data:data,size:54)}else if let cover=prefs.cover{EventCover(index:cover).frame(width:54,height:54).clipShape(Circle())}else{Image(systemName:"camera.badge.ellipsis").font(.system(size:24)).foregroundStyle(pixelGreen).frame(width:54,height:54).background(pixelSurface(0.22),in:Circle())}}}.buttonStyle(.plain);Image(systemName:"pencil.line").foregroundStyle(pixelMuted);TextField("Nome do grupo (opcional)",text:$name).font(.system(size:17))}.padding(16)}
            AccountCard(sheet:true){Button{step = .temporary}label:{AccountRow(title:"Mensagens temporárias",value:prefs.duration=="Desativada" ? "Desativadas":prefs.duration)}.buttonStyle(.plain);AccountDivider();Button{step = .permissions}label:{AccountRow(title:"Permissões do grupo")}.buttonStyle(.plain)}
            Text("MEMBROS: \(selected.count) DE 1.499").font(.system(size:13,weight:.semibold)).foregroundStyle(pixelMuted).padding(.leading,16)
            LazyVGrid(columns:Array(repeating:GridItem(.adaptive(minimum:65,maximum:80),spacing:10),count:1),alignment:.leading,spacing:16){ForEach(chosen){c in memberBadge(c)}}
        }.padding(16)}.scrollIndicators(.hidden)
    }}
    private var temporaryScreen:some View{VStack(spacing:0){AccountHeader(title:"Mensagens temporárias",action:{step = .details}){EmptyView()}.padding(.top,12);VStack(alignment:.leading,spacing:10){AccountSectionLabel(title:"Duração");AccountCard(sheet:true){ForEach(["Desativada","24 horas","7 dias","90 dias"],id:\.self){option in Button{prefs.duration=option}label:{AccountChoiceRow(title:option,selected:prefs.duration==option)}.buttonStyle(.plain);if option != "90 dias"{AccountDivider()}}};AccountNote(text:"Simulação da preferência de mensagens que desaparecem após o período selecionado. Nenhuma mensagem é removida automaticamente nesta prévia. Saiba mais")}.padding(16);Spacer()}}
    private var permissionsScreen:some View{VStack(spacing:0){AccountHeader(title:"Permissões do grupo",action:{step = .details}){EmptyView()}.padding(.top,12);ScrollView{VStack(alignment:.leading,spacing:24){
        VStack(alignment:.leading,spacing:8){AccountSectionLabel(title:"Como entrar no grupo");AccountCard(sheet:true){permissionRow("Adicionar novos membros",value:prefs.add);AccountDivider();permissionRow("Compartilhar convite para grupo",value:prefs.share,multiline:true);AccountDivider();permissionRow("Exigir aprovação dos admins",value:prefs.approval ? "Ativado":"Desativado",multiline:true)}}
        VStack(alignment:.leading,spacing:8){AccountSectionLabel(title:"Mensagens");AccountCard(sheet:true){permissionRow("Enviar novas mensagens",value:prefs.message)}}
        AccountCard(sheet:true){permissionRow("Editar configurações do grupo",value:prefs.edit)}
    }.padding(16)}.scrollIndicators(.hidden)}}
    private func permissionRow(_ title:String,value:String,multiline:Bool=false)->some View{Button{step = .permission(title)}label:{if multiline{AccountRow(title:title,subtitle:value)}else{AccountRow(title:title,value:value)}}.buttonStyle(.plain)}
    private func permissionScreen(_ title:String)->some View{VStack(spacing:0){AccountHeader(title:title,action:{step = .permissions}){EmptyView()}.padding(.top,12)
        VStack(alignment:.leading,spacing:10){
            if title=="Exigir aprovação dos admins"{AccountCard(sheet:true){AccountToggle(title:title,value:$prefs.approval)};AccountNote(text:"Os admins deverão aprovar a entrada de membros no grupo. Preferência de demonstração.").padding(.bottom,10)}
            else{AccountSectionLabel(title:permissionHeading(title));AccountCard(sheet:true){ForEach(["Todos","Somente admins"],id:\.self){option in Button{setPermission(title,option)}label:{AccountChoiceRow(title:option,selected:permissionValue(title)==option)}.buttonStyle(.plain);if option=="Todos"{AccountDivider()}}};if title=="Editar configurações do grupo"{AccountNote(text:"Inclui o nome do grupo, a imagem, a descrição, a duração das mensagens temporárias, as reações e as preferências das mensagens. As escolhas são apenas locais.")}}
        }.padding(16).padding(.top,title=="Exigir aprovação dos admins" ? 25:0);Spacer()
    }}
    private func permissionHeading(_ title:String)->String{switch title{case "Adicionar novos membros":return "Quem pode adicionar novos membros";case "Compartilhar convite para grupo":return "Quem pode compartilhar o link de convite ou QR code";case "Enviar novas mensagens":return "Quem pode enviar novas mensagens";default:return "Quem pode editar as configurações do grupo"}}
    private func permissionValue(_ title:String)->String{switch title{case "Adicionar novos membros":return prefs.add;case "Compartilhar convite para grupo":return prefs.share;case "Enviar novas mensagens":return prefs.message;default:return prefs.edit}}
    private func setPermission(_ title:String,_ option:String){switch title{case "Adicionar novos membros":prefs.add=option;case "Compartilhar convite para grupo":prefs.share=option;case "Enviar novas mensagens":prefs.message=option;default:prefs.edit=option}}
    private func greenButton(_ title:String,enabled:Bool,action:@escaping()->Void)->some View{Button(action:action){Text(title).font(.system(size:17,weight:.semibold)).foregroundStyle(.black).padding(.horizontal,16).frame(height:44).background(pixelGreen,in:Capsule())}.buttonStyle(.plain).disabled(!enabled).opacity(enabled ? 1:0.55)}
    private var discardOverlay:some View{
        ZStack{
            Color.black.opacity(0.48).ignoresSafeArea().onTapGesture{discardGroup=false}
            VStack(alignment:.leading,spacing:12){
                Text("Deseja descartar o grupo?").font(.headline)
                Text("Se você sair antes de criar o grupo, as mudanças não ficarão salvas.").font(.subheadline).foregroundStyle(pixelMuted)
                HStack(spacing:8){
                    Button{discardGroup=false}label:{
                        Text("Cancelar").font(.body.weight(.semibold))
                            .foregroundStyle(pixelAdaptiveColor(dark:0xFF453A,light:0xC51E2D))
                            .multilineTextAlignment(.center)
                            .padding(.vertical,8).padding(.horizontal,12)
                            .frame(maxWidth:.infinity).frame(minHeight:45)
                            .pixelGlass(Capsule(),interactive:true)
                    }.buttonStyle(.plain)
                    AccountPrimaryButton(title:"Descartar"){discardGroup=false;dismiss()}
                }.padding(.top,12)
            }.padding(24).pixelGlass(RoundedRectangle(cornerRadius:32)).padding(.horizontal,36)
        }
    }
    private func createGroup(){let clean=name.trimmingCharacters(in:.whitespacesAndNewlines);let title=clean.isEmpty ? chosen.map(\.title).joined(separator:", "):clean;guard let id=model.createConversation(title.isEmpty ? "Novo grupo":title,isGroup:true)else{return};prefs.members=Array(selected);prefs.membersKnown=true;model.setGroupPreferences(id,prefs);onCreate(id);dismiss()}
}

// Group chats have their own details route. The group does not inherit
// individual contact phone numbers, Pix, birthdays, or contact-block actions.
private struct GroupMenuContentHeightKey:PreferenceKey{
    static var defaultValue:CGFloat?{nil}
    static func reduce(value:inout CGFloat?,nextValue:()->CGFloat?){value=nextValue() ?? value}
}

struct GroupDetailView: View {
    @Environment(\.pixelAccent) private var pixelGreen
    
    @EnvironmentObject private var model: PixelStore
    @Environment(\.dismiss) private var dismiss
    let id: UUID
    var onSearch: () -> Void = {}
    @AppStorage("pixel.demo.avatar") private var myAvatar=0
    @AppStorage("pixel.profile.mood.emoji") private var ownRecadoEmoji=""
    @AppStorage("pixel.profile.mood.expiry") private var ownRecadoExpiry:Double=0
    @State private var edit=false
    @State private var editPhoto=false
    @State private var draftPhoto:Data?
    @State private var permissionSheet=false
    @State private var memberSheet=false
    @State private var durationSheet=false
    @State private var favoritesSheet=false
    @State private var name=""
    @State private var description=""
    @State private var search=""
    @State private var clearConfirm=false
    @State private var offset:CGFloat=0
    @State private var sectionPositions:[String:CGFloat]=[:]
    @State private var section="Membros"
    @State private var navigationTarget:String?
    @State private var navigationToken=UUID()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var sectionHighlight
    private let detailHeaderControlHeight:CGFloat=51
    private let detailHeaderLowerExtension:CGFloat=7
    // The pinned selector and section jump boundary must use the full
    // extended height, while the control row stays in its original place.
    private var detailHeaderHeight:CGFloat{detailHeaderControlHeight+detailHeaderLowerExtension}
    private let selectorHeight:CGFloat=45
    private let selectorSpacing:CGFloat=12
    @State private var menuOpen=false
    // Six rows of 55 pt plus the 20 pt of vertical padding at the
    // standard size. The real content measurement supersedes this value.
    @State private var groupMenuContentHeight:CGFloat=350
    @State private var descriptionSheet=false
    @State private var addMembers=false
    @State private var tagSheet=false
    @State private var statusSheet=false
    @State private var savePhotosSheet=false
    @State private var similarGroup=false
    @State private var exportSheet=false
    @State private var invite=false
    @State private var qr=false
    @State private var memberChangesScreen=false
    @State private var mediaScreen=false
    @State private var storageScreen=false
    @State private var themeScreen=false
    @State private var reactionsScreen=false
    @State private var notificationScreen=false
    @State private var restrictedScreen=false
    @State private var lockSheet=false
    @State private var encryptionSheet=false
    @State private var listSheet=false
    @State private var clearSheet=false
    @State private var leaveSheet=false
    @State private var reportSheet=false
    @State private var toast:String?
    @State private var undoFavorite=false
    @State private var selectedMember:Conversation?
    @State private var chatRoute:UUID?
    @State private var contactRoute:UUID?
    @State private var selectedMessage:GroupMessageRoute?
    @State private var notice=""
    @State private var noticeOpen=false
    @State private var callCameraPreview=false

    private var chat:Conversation? {model.chat(id)}
    private var prefs:DemoGroupPreferences {chat?.groupPreferences ?? DemoGroupPreferences()}
    private var title:String {chat?.title ?? "Grupo"}
    private var participants:[Conversation] {
        model.conversations.filter {prefs.members.contains($0.id) && !$0.group}
    }
    private var memberCount:Int? {
        if let count=prefs.communityMemberCount{return max(count,participants.count+1)}
        if prefs.membersKnown == true || !prefs.members.isEmpty{return prefs.members.count+1}
        return nil
    }
    private var memberCaption:String {
        if let memberCount {return "\(memberCount) \(memberCount==1 ? "membro":"membros")"}
        return "Membros não detalhados nesta prévia"
    }
    var body: some View {
        // The group details destination owns the hidden native tab bar,
        // independent of the chat view's disappearance callback.
        detailRoutes
            .modifier(PixelGroupTabHidden())
    }
    private var detailContent:some View{
        GeometryReader{geo in
            let top=geo.safeAreaInsets.top
            let viewport=geo.size.height+top
            ScrollViewReader{reader in
                detailSurface(top:top,viewport:viewport,width:geo.size.width,reader:reader)
            }
        }
        .toolbar(.hidden,for:.navigationBar).toolbar(.hidden,for:.tabBar)
    }

    private func detailSurface(top:CGFloat,viewport:CGFloat,width:CGFloat,reader:ScrollViewProxy)->some View{
        let pinnedY=top+detailHeaderHeight
        // The marker is measured directly in the scrolling viewport. It
        // includes the signed rubber-band motion, header insets and any
        // viewport resize, so the selector cannot overlap the shortcuts.
        let initialY=sectionPositions["selector"].map{$0+selectorSpacing}
        let y=max(pinnedY,initialY ?? pinnedY)
        let pinned=initialY.map{$0<=pinnedY} ?? false
        // Keep the very same native effect host and scroll-driven intensity
        // as the compact heading. Pinning only extends its sampled area;
        // it must not replace the blur with a new rectangular surface.
        let approach=initialY.map{max(0,min(1,(pinnedY+selectorSpacing-$0)/selectorSpacing))} ?? 0
        let extensionHeight=selectorHeight*approach
        let backdropHeight=pinnedY+extensionHeight
        let blurProgress=Double(min(1,max(0,offset/40)))
        return ZStack(alignment:.top){
            pixelBackground.ignoresSafeArea()
            detailScroll(top:top,viewport:viewport)
            // Use the very same live, unmasked material as AccountPage.
            // An ancestor mask composites the UIKit effect into a separate
            // layer and can prevent it from sampling the scrolling content.
            // Extend the single surface over the selector as it pins; keep
            // its entire control row covered, without a separate gray strip.
            PixelHeaderBackdropSurface(progress:blurProgress,base:pixelBackground)
                .frame(height:backdropHeight)
                .allowsHitTesting(false)
            header(top:top,selectorPinned:pinned)
                .zIndex(2)
            if initialY != nil{
                sectionSelector(reader:reader,top:top,viewport:viewport)
                    .padding(.horizontal,16)
                    .frame(height:selectorHeight)
                    .offset(y:y)
                    .zIndex(3)
            }
            if let toast{groupToast(toast).zIndex(4)}
            if menuOpen{
                Color.black.opacity(0.001).ignoresSafeArea().onTapGesture{menuOpen=false}.zIndex(5)
            }
            PixelGlassMorphMenu(expanded:$menuOpen,menuWidth:min(282,width-32),
                menuHeight:min(groupMenuContentHeight,max(132,viewport-top-70)),anchor:.topTrailing,
                accessory:PixelMorphAccessory(templateAsset:"GroupPNGHeaderQR",icon:.qr,label:"QR code do grupo",action:{qr=true})){
                ScrollView{groupMenu
                    .background{
                        GeometryReader{g in
                            Color.clear.preference(key:GroupMenuContentHeightKey.self,value:g.size.height)
                        }
                    }
                }.scrollIndicators(.hidden).scrollBounceBehavior(.basedOnSize)
            }
            .onPreferenceChange(GroupMenuContentHeightKey.self){height in
                if let height,height.isFinite,height>0,abs(height-groupMenuContentHeight)>0.5{
                    groupMenuContentHeight=height
                }
            }
            .padding(.trailing,16).padding(.top,top+3.5)
            .frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.topTrailing).zIndex(6)
        }.ignoresSafeArea(edges:.top)
            .onChange(of:sectionPositions){_,_ in syncSection(top:top)}
    }

    private func detailScroll(top:CGFloat,viewport:CGFloat)->some View{
        let scroll=ScrollView{
            VStack(spacing:20){
                Color.clear.frame(height:PixelDetailAvatarLayout.spacer(top:top,headerHeight:detailHeaderHeight,stackSpacing:20))
                    .background{GeometryReader{g in Color.clear.preference(key:GroupDetailOffsetKey.self,value:-g.frame(in:.named("group-detail-viewport")).minY)}}
                identity
                quickActions
                // The space belongs to the scrolling layout, while the one
                // interactive selector tracks this marker from above.
                Color.clear.frame(height:selectorHeight+selectorSpacing)
                    .background(sectionMarker("selector"))
                    .accessibilityHidden(true)
                trackedSection("Membros"){memberSection}
                trackedSection("Mídia"){mediaSection}
                trackedSection("Configurações"){settingsSection}
                AccountNote(text:"As configurações e os integrantes são locais nesta versão. Nenhum serviço de mensagens foi conectado.")
                Spacer(minLength:24)
            }.coordinateSpace(name:"group-detail-content")
                .padding(.horizontal,16).padding(.bottom,24)
        }.coordinateSpace(name:"group-detail-viewport")
            .defaultScrollAnchor(.top)
            .scrollIndicators(.hidden)
            .onPreferenceChange(GroupSectionPositions.self){positions in sectionPositions=positions}
        return trackDetailScroll(scroll)
    }

    @ViewBuilder private func trackDetailScroll<V:View>(_ content:V)->some View{
        if #available(iOS 18.0,*) {
            content.onScrollGeometryChange(for:CGFloat.self){geometry in
                geometry.contentOffset.y+geometry.contentInsets.top
            }action:{_,value in offset=value}
        }else{
            content.onPreferenceChange(GroupDetailOffsetKey.self){if let value=$0{offset=value}}
        }
    }

    private func trackedSection<V:View>(_ name:String,@ViewBuilder content:()->V)->some View{
        VStack(spacing:0){
            Color.clear.frame(height:1).id("group-section-"+name)
                .background(sectionMarker(name)).accessibilityHidden(true)
            content()
        }
    }
    private func syncSection(top:CGFloat){
        guard navigationTarget == nil else{return}
        let threshold=top+detailHeaderHeight+selectorHeight+12
        let current=["Membros","Mídia","Configurações"].last{
            guard let position=sectionPositions[$0] else{return false}
            return position<=threshold
        }
        section=current ?? "Membros"
    }
    private func jumpToSection(_ item:String,reader:ScrollViewProxy,top:CGFloat,viewport:CGFloat){
        navigationTarget=item
        section=item
        let token=UUID()
        navigationToken=token
        // Align a one-point anchor just below the fixed two-row chrome,
        // rather than aligning a fraction of a variable-height section.
        let pinBoundary=top+detailHeaderHeight+selectorHeight+8
        let anchor=UnitPoint(x:0.5,y:min(0.95,max(0,pinBoundary/max(1,viewport-1))))
        withAnimation(reduceMotion ? nil:.snappy(duration:0.38)){
            reader.scrollTo("group-section-"+item,anchor:anchor)
        }
        DispatchQueue.main.asyncAfter(deadline:.now()+(reduceMotion ? 0.05:0.50)){
            guard navigationToken==token else{return}
            navigationTarget=nil
            syncSection(top:top)
        }
    }
    private func groupToast(_ toast:String)->some View{
        VStack{
            Spacer()
            HStack(spacing:12){
                Image(systemName:"checkmark.circle").foregroundStyle(pixelGreen)
                Text(toast).font(.subheadline.weight(.semibold))
                if undoFavorite{
                    Button("Desfazer"){model.toggleFavorite(id);self.toast=nil;undoFavorite=false}
                        .foregroundStyle(pixelGreen).padding(8).background(pixelInk.opacity(0.1),in:Capsule())
                }
            }.padding(13).background(.regularMaterial,in:Capsule()).padding(.bottom,24)
        }.padding(.horizontal,20)
    }
    private var detailSheets:some View{detailContent
        .pixelBottomSheet(isPresented:$edit){editSheet}
        .sheet(isPresented:$descriptionSheet){GroupDescriptionEditor(initial:prefs.description ?? ""){value in setPrefs{$0.description=value}}}
        .sheet(isPresented:$addMembers){GroupAddMembersView(id:id)}
        .sheet(isPresented:$memberSheet){GroupMemberSearchView(id:id,onMember:{memberID in selectedMember=model.chat(memberID)})}
        .pixelBottomSheet(item:$selectedMember){member in GroupMemberActionSheet(groupID:id,memberID:member.id,onChat:{chatRoute=$0},onDetails:{contactRoute=$0})}
        .sheet(isPresented:$tagSheet){GroupMemberTagSheet(id:id)}
        .sheet(isPresented:$statusSheet){GroupStatusGallery(groupID:id)}
        .pixelBottomSheet(isPresented:$savePhotosSheet){PixelConversationSavePhotosSheet(id:id)}
        .pixelBottomSheet(isPresented:$lockSheet){LockChangeSheet(id:id,dismissBeforeAuth:true)}
        .sheet(isPresented:$similarGroup){GroupCreationDemo(initialMembers:Set(prefs.members)){newID in DispatchQueue.main.asyncAfter(deadline:.now()+0.35){chatRoute=newID}}}
         .pixelBottomSheet(isPresented:$exportSheet){GroupExportSheet(id:id)}
        .sheet(isPresented:$encryptionSheet){GroupEncryptionInfoSheet()}
        .pixelBottomSheet(isPresented:$listSheet){GroupListMembershipSheet(id:id)}
        .fullScreenCover(isPresented:$callCameraPreview){PixelCallCameraPreview(title:model.chat(id)?.title ?? "Grupo")}
        .pixelBottomSheet(isPresented:$clearSheet){GroupClearSheet(id:id,onStorage:{clearSheet=false;DispatchQueue.main.asyncAfter(deadline:.now()+0.3){storageScreen=true}},onClear:{clearSheet=false;DispatchQueue.main.asyncAfter(deadline:.now()+0.3){clearConfirm=true}})}
        .pixelBottomSheet(isPresented:$leaveSheet){GroupLeaveSheet(id:id)}
        .pixelBottomSheet(isPresented:$reportSheet){GroupReportSheet(id:id)}
    }
    private var detailRoutes:some View{detailSheets
        .navigationDestination(isPresented:$invite){GroupInviteView(id:id).modifier(PixelGroupTabHidden())}
        .navigationDestination(isPresented:$qr){GroupInviteQRView(id:id).modifier(PixelGroupTabHidden())}
        .navigationDestination(isPresented:$memberChangesScreen){GroupMemberChangesView(id:id).modifier(PixelGroupTabHidden())}
        .navigationDestination(isPresented:$mediaScreen){GroupMediaView(id:id).modifier(PixelGroupTabHidden())}
        .navigationDestination(isPresented:$storageScreen){GroupStorageView(id:id).modifier(PixelGroupTabHidden())}
        .navigationDestination(isPresented:$favoritesSheet){GroupFavoritesView(id:id,onOpen:{messageID in selectedMessage=GroupMessageRoute(id:messageID)}).modifier(PixelGroupTabHidden())}
        .navigationDestination(isPresented:$permissionSheet){GroupPermissionsView(id:id).modifier(PixelGroupTabHidden())}
        .navigationDestination(isPresented:$durationSheet){GroupTemporaryView(id:id).modifier(PixelGroupTabHidden())}
        .navigationDestination(isPresented:$themeScreen){GroupChatThemeView(id:id).modifier(PixelGroupTabHidden())}
        .navigationDestination(isPresented:$reactionsScreen){GroupReactionsView(id:id).modifier(PixelGroupTabHidden())}
        .navigationDestination(isPresented:$notificationScreen){GroupNotificationsView(id:id).modifier(PixelGroupTabHidden())}
        .navigationDestination(isPresented:$restrictedScreen){GroupRestrictedChatView(id:id).modifier(PixelGroupTabHidden())}
        .navigationDestination(item:$chatRoute){value in ChatView(id:value).modifier(PixelGroupTabHidden())}
        .navigationDestination(item:$contactRoute){value in ContactDetailView(id:value).modifier(PixelGroupTabHidden())}
        .navigationDestination(item:$selectedMessage){value in ChatView(id:id,initialMessageID:value.id).modifier(PixelGroupTabHidden())}
        .confirmationDialog("Limpar conversa?",isPresented:$clearConfirm,titleVisibility:.visible){
            Button("Limpar",role:.destructive){model.clearConversation(id)}
            Button("Cancelar",role:.cancel){}
        }message:{Text("Apaga apenas as mensagens locais desta demonstração.")}
        .alert(notice,isPresented:$noticeOpen){Button("OK",role:.cancel){}}message:{Text("Este recurso ainda não está conectado a um serviço.")}
        .onChange(of:chat == nil){_,gone in if gone{dismiss()}}
    }
    private func header(top:CGFloat,selectorPinned:Bool)->some View{
        HStack(spacing:12){
            PixelRoundButton(icon:"chevron.left",glyph:23,label:"Voltar"){dismiss()}
            if offset>65 || selectorPinned{Text(title).font(.headline).lineLimit(1).minimumScaleFactor(0.8)}
            Spacer(minLength:0)
            Color.clear.frame(width:100,height:44).accessibilityHidden(true)
        }.padding(.horizontal,16).frame(height:detailHeaderControlHeight).padding(.top,top)
            .padding(.bottom,detailHeaderLowerExtension)
    }
    private var identity:some View{
        VStack(spacing:10){
            if let data=prefs.photoJPEG{GroupChosenPhoto(data:data,size:88)}
            else if let cover=prefs.cover{EventCover(index:cover).frame(width:88,height:88).clipShape(Circle())}
            else{Avatar(initials:chat?.initials ?? "G",color:chat?.color ?? 0,size:88)}
            Text(title).font(.system(size:28,weight:.bold)).multilineTextAlignment(.center).fixedSize(horizontal:false,vertical:true)
            Text(memberCount == nil ? "Grupo":"Grupo · "+memberCaption).font(.system(size:13)).foregroundStyle(pixelMuted)
            Button{openDescription()}label:{
                if let desc=prefs.description,!desc.isEmpty{
                    Text((try? AttributedString(markdown:desc,options:.init(interpretedSyntax:.inlineOnlyPreservingWhitespace))) ?? AttributedString(desc)).foregroundStyle(pixelInk)
                }else{Text("Adicionar descrição do grupo").foregroundStyle(pixelGreen)}
            }.buttonStyle(.plain).font(.system(size:16)).multilineTextAlignment(.center).padding(.top,6)
        }.frame(maxWidth:.infinity)
    }
    private var quickActions:some View{
        HStack(spacing:8){
            VStack(spacing:7){
                // Keep the native menu's hit region limited to the capsule.
                // The caption must never be part of the system Menu label,
                // otherwise the default iOS material expands around both.
                Menu{
                    Button("Ligação de vídeo",systemImage:"video"){callCameraPreview=true}
                    Button("Ligação de voz",systemImage:"phone"){showNotice("Ligação em grupo")}
                }label:{
                    GroupVideoChevron().frame(width:36,height:25)
                        .frame(width:60,height:48).pixelGlass(Capsule(),interactive:true)
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .buttonStyle(.plain)
                .frame(width:60,height:48)
                .accessibilityLabel("Ligar")
                Text("Ligar").font(.system(size:13)).accessibilityHidden(true)
            }.frame(maxWidth:.infinity)
            groupQuick("Status",icon:"group.status"){statusSheet=true}.disabled(prefs.leftGroup==true)
            groupQuick("Compartilhar",icon:"group.share"){invite=true}
            groupQuick("Pesquisar",icon:"magnifyingglass",action:onSearch)
        }.padding(.top,5)
    }
    private func sectionSelector(reader:ScrollViewProxy,top:CGFloat,viewport:CGFloat)->some View{
        HStack(spacing:0){
            ForEach(["Membros","Mídia","Configurações"],id:\.self){item in
                Button{jumpToSection(item,reader:reader,top:top,viewport:viewport)}label:{
                    Text(item).font(.system(size:15,weight:.semibold)).lineLimit(1).minimumScaleFactor(0.78)
                        .foregroundStyle(section==item ? pixelInk:pixelMuted).padding(.horizontal,12).frame(height:33)
                        .background{if section==item{Capsule().fill(.ultraThinMaterial).overlay{Capsule().strokeBorder(pixelInk.opacity(0.12),lineWidth:0.7)}.matchedGeometryEffect(id:"group-section-pill",in:sectionHighlight)}}
                }.buttonStyle(.plain).frame(maxWidth:.infinity).accessibilityAddTraits(section==item ? .isSelected:[])
            }
        }.padding(.vertical,6)
            .animation(reduceMotion ? nil:.snappy(duration:0.22),value:section)
    }
    private func sectionMarker(_ name:String)->some View{GeometryReader{geo in Color.clear.preference(key:GroupSectionPositions.self,value:[name:geo.frame(in:.named("group-detail-viewport")).minY])}}
    private var memberSection:some View{
        VStack(alignment:.leading,spacing:10){
            HStack{Text(memberCount==nil ? "Membros":memberCaption).font(.system(size:17,weight:.semibold)).foregroundStyle(pixelMuted);Spacer();Button{memberSheet=true}label:{AccountGlyph(icon:.search,size:20).frame(width:28,height:28).background(pixelSurface(0.14),in:Circle())}.buttonStyle(.plain).accessibilityLabel("Pesquisar membros")}.padding(.horizontal,20)
            AccountCard{
                Button{addMembers=true}label:{AccountRow(title:"Adicionar membros",icon:.plus,arrow:false,circular:true)}.buttonStyle(.plain).disabled(prefs.leftGroup==true)
                AccountDivider(leading:76)
                Button{tagSheet=true}label:{
                    HStack(spacing:16){
                        Avatar(initials:pixelProfileInitials(model.profile.name),color:myAvatar%5,size:40,photoJPEG:model.profile.photoJPEG)
                        VStack(alignment:.leading,spacing:3){Text("Você").font(.body);Text(prefs.memberTag?.isEmpty==false ? prefs.memberTag!:"Adicionar etiqueta de membro").font(.system(size:12,weight:.semibold)).foregroundStyle(pixelGreen).lineLimit(2)}
                        Spacer(minLength:3)
                        VStack(alignment:.trailing,spacing:3){
                            Text("Admin").font(.caption).foregroundStyle(pixelMuted)
                            PixelMemberRecadoLine(recado:PixelChatRecado.own(text:model.profile.bio,emoji:ownRecadoEmoji,expiry:ownRecadoExpiry))
                                .frame(maxWidth:110,alignment:.trailing)
                        }
                    }.padding(.horizontal,20).frame(minHeight:51).contentShape(Rectangle())
                }.buttonStyle(.plain)
                ForEach(participants){member in AccountDivider(leading:76);Button{selectedMember=member}label:{participantRow(member)}.buttonStyle(.plain)}
                AccountDivider(leading:76)
                Button{memberChangesScreen=true}label:{AccountRow(title:"Mostrar mudanças de membros",icon:.lists,iconBackground:PixelSettingsIconColor.blue.color)}.buttonStyle(.plain)
            }
        }.padding(.top,2)
    }
    private var mediaSection:some View{
        let media=chat?.messages.filter{["photo","image","video","gif","album"].contains($0.kind ?? "")} ?? []
        let mediaCount=media.reduce(0){$0+($1.isMediaAlbum ? ($1.albumMedia?.count ?? 0):1)}
        let bytes=(chat?.messages ?? []).filter{$0.documentMetadata != nil || ["document","file","photo","image","video","gif","album","sticker","voice","audio"].contains($0.kind ?? "")}.reduce(0){$0+((try? JSONEncoder().encode($1).count) ?? 0)}
        return VStack(alignment:.leading,spacing:10){
            AccountSectionLabel(title:"Mídia")
            AccountCard{
                Button{mediaScreen=true}label:{groupRow("Mídia, links e docs",symbol:"GroupPNGMedia",value:media.isEmpty ? "Nenhum":"\(mediaCount)")}.buttonStyle(.plain)
                AccountDivider(leading:68)
                Button{storageScreen=true}label:{groupRow("Liberar espaço de armazenamento",symbol:"GroupPNGStorage",value:ByteCountFormatter.string(fromByteCount:Int64(bytes),countStyle:.file))}.buttonStyle(.plain)
                AccountDivider(leading:68)
                Button{favoritesSheet=true}label:{GroupInfoPNGRow(title:"Favoritas",asset:"GroupPNGFavorites")}.buttonStyle(.plain)
            }
        }.padding(.top,7)
    }
    private var settingsSection:some View{
        VStack(alignment:.leading,spacing:16){
            AccountSectionLabel(title:"Configurações")
            AccountCard{
                Button{permissionSheet=true}label:{groupRow("Permissões do grupo",symbol:"GroupPNGGear",subtitle:"Gerenciar controles de membros e admins.")}.buttonStyle(.plain)
                AccountDivider(leading:68)
                Button{themeScreen=true}label:{GroupInfoPNGRow(title:"Tema da conversa",asset:"GroupPNGTheme")}.buttonStyle(.plain)
                AccountDivider(leading:68)
                Button{reactionsScreen=true}label:{groupRow("Reações padrão",symbol:"GroupPNGReactions")}.buttonStyle(.plain)
                AccountDivider(leading:68)
                Button{savePhotosSheet=true}label:{groupRow("Salvar no Fotos",symbol:"GroupPNGSave",value:prefs.savePhotos ?? "Padrão")}.buttonStyle(.plain).disabled(prefs.restricted==true)
                AccountDivider(leading:68)
                Button{durationSheet=true}label:{GroupInfoPNGRow(title:"Mensagens temporárias",asset:"GroupPNGTimer",value:prefs.duration)}.buttonStyle(.plain)
                AccountDivider(leading:68)
                Button{notificationScreen=true}label:{GroupInfoPNGRow(title:"Notificações",asset:"GroupPNGBell")}.buttonStyle(.plain)
                AccountDivider(leading:68)
                HStack(spacing:16){
                    PixelGroupSettingsPNGIcon(asset:"GroupPNGLockChat")
                    VStack(alignment:.leading,spacing:3){Text("Trancar conversa").font(.body);Text("Tranca e oculta a conversa neste dispositivo.").font(.footnote).foregroundStyle(pixelMuted)}
                    Spacer(minLength:4)
                    Toggle("Trancar conversa",isOn:Binding(get:{chat?.locked==true},set:{_ in lockSheet=true})).labelsHidden().tint(pixelGreen)
                }.padding(.horizontal,20).padding(.vertical,9).frame(minHeight:51)
                AccountDivider(leading:68)
                Button{restrictedScreen=true}label:{groupRow("Conversa restrita",symbol:"GroupPNGShield",value:prefs.restricted==true ? "Ativada":"Desativada")}.buttonStyle(.plain)
                AccountDivider(leading:68)
                Button{encryptionSheet=true}label:{GroupInfoPNGRow(title:"Criptografia",asset:"GroupPNGLock",subtitle:"Não configurada nesta versão local. Saiba mais")}.buttonStyle(.plain)
            }
            AccountCard{
                Button{similarGroup=true}label:{groupRow("Criar um grupo semelhante",symbol:"GroupPNGSimilar",subtitle:"Comece com os mesmos membros. Você poderá adicionar ou remover os membros.")}.buttonStyle(.plain)
            }
            AccountCard{
                Button{toggleGroupFavorite()}label:{AccountRow(title:chat?.favorite==true ? "Remover dos favoritos":"Adicionar aos favoritos",arrow:false,color:pixelGreen)}.buttonStyle(.plain)
                AccountDivider()
                Button{listSheet=true}label:{AccountRow(title:model.chatLists.contains(where:{!$0.standard && $0.members.contains(id)}) ? "Mudar lista":"Adicionar à lista",arrow:false,color:pixelGreen)}.buttonStyle(.plain)
                AccountDivider()
                Button{openExport()}label:{AccountRow(title:"Exportar conversa",arrow:false,color:prefs.restricted==true ? pixelMuted:pixelGreen)}.buttonStyle(.plain)
                AccountDivider()
                Button{clearSheet=true}label:{AccountRow(title:"Limpar conversa",arrow:false,color:.red)}.buttonStyle(.plain)
            }
            AccountCard{
                if prefs.leftGroup != true{
                    Button{leaveSheet=true}label:{AccountRow(title:"Sair do grupo",arrow:false,color:.red)}.buttonStyle(.plain)
                    AccountDivider()
                }
                Button{reportSheet=true}label:{AccountRow(title:"Denunciar grupo",arrow:false,color:.red)}.buttonStyle(.plain)
            }
        }
    }
    private struct GroupInfoPNGRow: View {
        let title: String
        let asset: String
        var subtitle: String? = nil
        var value: String? = nil
        var body: some View {
            HStack(spacing: 16) {
                PixelGroupSettingsPNGIcon(asset:asset)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.body).foregroundStyle(pixelInk).fixedSize(horizontal: false, vertical: true)
                    if let subtitle {
                        Text(subtitle).font(.footnote).foregroundStyle(pixelMuted).fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 6)
                if let value {
                    Text(value).font(.subheadline).foregroundStyle(pixelMuted)
                        .multilineTextAlignment(.trailing).fixedSize(horizontal: false, vertical: true)
                }
                AccountGlyph(icon: .chevron, color: pixelMuted, size: 17)
            }
            .padding(.horizontal, 20).padding(.vertical, subtitle == nil ? 9 : 10)
            .frame(minHeight: 51).contentShape(Rectangle())
        }
    }
    private func groupRow(_ title:String,symbol:String,value:String?=nil,subtitle:String?=nil)->some View{
        HStack(spacing:16){
            PixelGroupSettingsPNGIcon(asset:symbol)
            VStack(alignment:.leading,spacing:3){Text(title).font(.body).fixedSize(horizontal:false,vertical:true);if let subtitle{Text(subtitle).font(.footnote).foregroundStyle(pixelMuted)}}
            Spacer(minLength:4);if let value{Text(value).foregroundStyle(pixelMuted).font(.subheadline).lineLimit(1)}
            AccountGlyph(icon:.chevron,color:pixelMuted,size:17)
        }.padding(.horizontal,20).padding(.vertical,9).frame(minHeight:51).contentShape(Rectangle())
    }
    private var groupMenu:some View{
        VStack(spacing:0){
            menuRow("Adicionar membros",symbol:"person.badge.plus"){addMembers=true}
            menuRow("Editar nome\ne imagem",symbol:"pencil"){name=title;draftPhoto=prefs.photoJPEG;edit=true}
            menuRow("Editar descrição",symbol:"square.and.pencil"){openDescription()}
            menuRow("Exportar conversa",symbol:"square.and.arrow.up"){if prefs.restricted==true{notice="Exportação bloqueada pela conversa restrita";noticeOpen=true}else{exportSheet=true}}
            menuRow("Criar um grupo\nsemelhante",symbol:"person.2.badge.plus"){similarGroup=true}
        }.padding(.horizontal,16).padding(.vertical,10)
            
    }
    private func menuRow(_ title:String,symbol:String,action:@escaping()->Void)->some View{
        Button{menuOpen=false;DispatchQueue.main.asyncAfter(deadline:.now()+(reduceMotion ? 0:0.32),execute:action)}label:{
            HStack(spacing:14){Image(systemName:symbol).font(.system(size:20,weight:.regular)).frame(width:34);Text(title).font(.system(size:17)).multilineTextAlignment(.leading).fixedSize(horizontal:false,vertical:true);Spacer(minLength:0)}
                .frame(minHeight:49).padding(.vertical,3).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
    private func openDescription(){descriptionSheet=true}
    private func showNotice(_ title:String){notice=title;noticeOpen=true}
    private func openExport(){if prefs.restricted==true{notice="Exportação bloqueada pela conversa restrita";noticeOpen=true}else{exportSheet=true}}
    private func toggleGroupFavorite(){
        let removing=chat?.favorite==true
        model.toggleFavorite(id);undoFavorite=removing
        let message=removing ? "Removido dos favoritos.":"Adicionado aos favoritos."
        toast=message
        DispatchQueue.main.asyncAfter(deadline:.now()+3.5){if toast==message{toast=nil;undoFavorite=false}}
    }
    private func groupQuick(_ label:String,icon:String,action:@escaping()->Void)->some View{
        Button(action:action){VStack(spacing:7){
            GroupQuickGlyph(icon:icon).frame(width:25,height:25)
                .frame(width:60,height:48).pixelGlass(Capsule(),interactive:true)
            Text(label).font(.system(size:13)).lineLimit(1).minimumScaleFactor(0.8)
        }.frame(maxWidth:.infinity)}.buttonStyle(.plain).accessibilityLabel(label)
    }
    private func participantRow(_ member:Conversation)->some View{
        HStack(spacing:14){
            Avatar(initials:member.initials,color:member.color,size:40)
            VStack(alignment:.leading,spacing:3){
                Text(member.title).font(.system(size:17)).lineLimit(1).truncationMode(.tail)
                PixelMemberRecadoLine(recado:member.localVisibleRecado)
            }
            Spacer(minLength:0)
            if prefs.adminIDs?.contains(member.id)==true{Text("Admin").font(.caption).foregroundStyle(pixelMuted)}
            AccountGlyph(icon:.chevron,color:pixelMuted,size:17)
        }.padding(.horizontal,18).padding(.vertical,9)
    }
    private func setPrefs(_ action:(inout DemoGroupPreferences)->Void){
        var p=prefs;action(&p);model.setGroupPreferences(id,p)
    }
    private var editSheet:some View {
        VStack(spacing:0){
            AccountHeader(title:"Editar nome e imagem",left:.close,action:{edit=false}){
                AccountPill(text:"Salvar",color:pixelGreen){
                    let clean=name.trimmingCharacters(in:.whitespacesAndNewlines)
                    guard !clean.isEmpty else{return}
                    model.updateName(id,name:clean)
                    setPrefs{if let draftPhoto{$0.photoJPEG=draftPhoto;$0.cover=nil}};edit=false
                }
            }.padding(.top,16)
            ScrollView{
                AccountCard(sheet:true){
                    Button{editPhoto=true}label:{
                        HStack(spacing:14){
                            if let draftPhoto{GroupChosenPhoto(data:draftPhoto,size:54)}
                            else if let cover=prefs.cover{EventCover(index:cover).frame(width:54,height:54).clipShape(Circle())}
                            else{Avatar(initials:chat?.initials ?? "G",color:chat?.color ?? 0,size:54)}
                            Text("Alterar foto do grupo");Spacer();Image(systemName:"chevron.right").foregroundStyle(pixelMuted)
                        }.padding(16)
                    }.buttonStyle(.plain)
                    AccountDivider()
                    TextField("Nome do grupo",text:$name).padding(18)

                }.padding(16)
            }.scrollIndicators(.hidden)
        }.background(accountSheetBackground).presentationDetents([.medium,.large]).pixelBottomSheetLayout([.medium,.large]).presentationCornerRadius(38)
            .sheet(isPresented:$editPhoto){GroupPhotoLibrary(title:"Adicionar foto do grupo"){data in draftPhoto=data}}
    }
}

private struct GroupSectionPositions:PreferenceKey{
    static var defaultValue:[String:CGFloat]=[:]
    static func reduce(value:inout [String:CGFloat],nextValue:()->[String:CGFloat]){value.merge(nextValue(),uniquingKeysWith:{_,new in new})}
}
private struct GroupDetailOffsetKey:PreferenceKey{
    static var defaultValue:CGFloat?=nil
    static func reduce(value:inout CGFloat?,nextValue:()->CGFloat?){if let next=nextValue(){value=next}}
}
private struct GroupMessageRoute:Hashable,Identifiable{let id:UUID}
