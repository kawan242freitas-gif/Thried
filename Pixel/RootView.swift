import SwiftUI
import UIKit
import PhotosUI
import Combine

private let hues: [Color] = [.blue,.purple,.teal,.orange,.pink]
struct Avatar: View {
    let initials: String; let color: Int; var size: CGFloat = 56
    var photoJPEG:Data?=nil
    var body: some View {
        Group{if let photoJPEG{GroupChosenPhoto(data:photoJPEG,size:size)}else{Circle().fill(LinearGradient(colors: [hues[color % hues.count].opacity(0.86), hues[color % hues.count].opacity(0.34)], startPoint: .topLeading, endPoint: .bottomTrailing))
            .overlay { Text(initials).font(.system(size: size * 0.33, weight: .semibold)).foregroundStyle(.white) }
            .frame(width: size, height: size).accessibilityHidden(true)}}
    }
}
private enum MainTab: Hashable { case profile,calls,marketplace,updates,chats }
struct RootView: View {
    @EnvironmentObject private var shakeFeedback:PixelShakeFeedbackController
    @EnvironmentObject private var appLock:PixelAppLockController
    @EnvironmentObject private var floatingStatus:PixelStatusFloatingController
    @EnvironmentObject private var model: PixelStore
    @State private var selected: MainTab = .chats
    @State private var statusClockRevision=UUID()
    @State private var accountMainVisible=true
    @State private var notice:PixelIncomingMessageEvent?
    @State private var alertNotice:PixelIncomingMessageEvent?
    @AppStorage("pixel.notif.style") private var notificationStyle="Banners"
    @AppStorage("pixel.notif.preview") private var notificationPreview=true
    @AppStorage("pixel.notif.messages.show") private var messageNotices=true
    @AppStorage("pixel.notif.groups.show") private var groupNotices=true
    @AppStorage("pixel.demo.avatar") private var avatarIndex=0
    @AppStorage("pixel.theme.iconStyle") private var themeIconStyle="original"
    @AppStorage(PixelModKeys.chatBadge) private var chatBadge=true
    @AppStorage(PixelModKeys.statusBadge) private var statusBadge=true
    @AppStorage(PixelCallBadgeLedger.historyKey) private var callHistoryData=Data()
    @AppStorage(PixelCallBadgeLedger.seenKey) private var seenMissedCallData=Data()
    private var missedCallCount:Int{
        selected == .calls ? 0:PixelCallBadgeLedger.count(history:callHistoryData,seen:seenMissedCallData)
    }
    @AppStorage(PixelConversationSettingsNotices.storageKey) private var seenConversationNotices=Data()
    private var settingsNoticeCount:Int{PixelConversationSettingsNotices.pending(in:seenConversationNotices).count}
    var unread: Int { model.unreadMessageCount }
    @Environment(\.pixelAccent) private var accent
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.colorScheme) private var colorScheme
    var body: some View {
        notificationLayer(tabContent).modifier(PixelChatPeekSource())
    }
    private var tabContent:some View {
        TabView(selection:$selected) {
            PixelTabStack(selected:selected == .profile,blocked:shakeFeedback.feedbackVisible || !accountMainVisible) {
                ProfileView(onMainVisibilityChanged:{ accountMainVisible=$0 })
            }
            .background(pixelBackground.ignoresSafeArea(.container))
            .toolbarBackground(.hidden,for:.tabBar)
            .tabItem { Label { Text("Conta") } icon: { avatarIcon() }.accessibilityValue(settingsNoticeCount>0 ? "\(settingsNoticeCount) novidades em Conversas" : "") }.tag(MainTab.profile)
            PixelTabStack(selected:selected == .calls,blocked:shakeFeedback.feedbackVisible) { CallsView() }.background(pixelBackground.ignoresSafeArea(.container)).toolbarBackground(.hidden,for:.tabBar).tabItem { tabLabel("Ligações", .calls, "Calls") }.tag(MainTab.calls)
            PixelTabStack(selected:selected == .marketplace,blocked:shakeFeedback.feedbackVisible) { PixelMarketplaceView() }.background(pixelBackground.ignoresSafeArea(.container)).toolbarBackground(.hidden,for:.tabBar).tabItem { tabLabel("Marketplace", .marketplace, "Marketplace") }.tag(MainTab.marketplace)
            PixelTabStack(selected:selected == .updates,blocked:shakeFeedback.feedbackVisible) { UpdatesView() }.background(pixelBackground.ignoresSafeArea(.container)).toolbarBackground(.hidden,for:.tabBar).tabItem { tabLabel("Atualizações", .updates, "Updates") }.tag(MainTab.updates)
            PixelTabStack(selected:selected == .chats,blocked:shakeFeedback.feedbackVisible || model.conversationTabBarHidden,returning:model.chatTabReturnTransition) { ChatsView() }.background(pixelBackground.ignoresSafeArea(.container)).toolbarBackground(.hidden,for:.tabBar).tabItem { tabLabel("Conversas", .chats, "Chats") }.tag(MainTab.chats)
        }
        // A single full-display background behind each native floating tab bar.
        // No extra footer, safe-area mask or opaque UIKit bar is added.
        .background(pixelBackground.ignoresSafeArea(.container))
        .toolbarBackground(.hidden,for:.tabBar)
        .tint(pixelInk).onAppear{migrateProfileRecado(model);model.pruneStatuses()}
            .onChange(of:selected){_,tab in if tab == .calls{acknowledgeMissedCalls()}}
            .onChange(of:callHistoryData){_,_ in if selected == .calls{acknowledgeMissedCalls()}}
            .onChange(of:scenePhase){_,phase in if phase == .active{model.pruneStatuses()}}
            .task(id:PixelDeadlineKey(deadline:model.nextStatusExpiry,active:scenePhase == .active,clockRevision:statusClockRevision)){
                guard scenePhase == .active,let expiry=model.nextStatusExpiry else{return}
                while !Task.isCancelled && model.nextStatusExpiry==expiry{
                    do{try await Task.sleep(for:.seconds(max(0.05,expiry.timeIntervalSinceNow)),tolerance:.milliseconds(100))}
                    catch{return}
                    guard !Task.isCancelled else{return}
                    model.pruneStatuses()
                }
            }
            .onReceive(NotificationCenter.default.publisher(for:UIApplication.significantTimeChangeNotification)){_ in
                model.pruneStatuses();statusClockRevision=UUID()
            }
            .overlay{if model.lockNotice{LockSuccessOverlay()}}
            .alert("Não foi possível salvar o histórico",isPresented:$model.historyStorageError){Button("OK",role:.cancel){}}message:{Text("Seus dados anteriores foram preservados. Tente novamente ou reinicie o aplicativo.")}
            .alert("Autenticação não concluída",isPresented:$model.lockAuthFailed){Button("OK",role:.cancel){}}message:{Text("A conversa não foi alterada.")}
            .alert("Conversas trancadas",isPresented:$model.lockHelp){Button("OK",role:.cancel){}}message:{Text("A proteção é local. Não há criptografia de mensagens nem sincronização entre dispositivos.")}
    }
    private func notificationLayer<Content:View>(_ content:Content)->some View{
        content
            // A foreground overlay, not a safe-area inset: list, header and tabs
            // keep their original geometry while the notification is displayed.
            .overlay(alignment:.top){incomingBanner}
            .onChange(of:model.latestIncomingMessage){_,event in
                guard let event else{return}
                presentIncoming(event)
            }
            .onChange(of:appLock.locked){_,locked in if locked{clearIncoming()}}
            .onChange(of:floatingStatus.phase){_,phase in
                if floatingStatus.session != nil && phase != .floating{clearIncoming()}
            }
            .onChange(of:scenePhase){_,phase in if phase != .active{clearIncoming()}}
            .onChange(of:notificationStyle){_,_ in clearIncoming()}
            .onChange(of:messageNotices){_,_ in clearIncoming()}
            .onChange(of:groupNotices){_,_ in clearIncoming()}
            .onChange(of:model.historyRevision){_,_ in
                if let notice,!canPresent(notice){self.notice=nil}
                if let alertNotice,!canPresent(alertNotice){self.alertNotice=nil}
            }
            .alert("Nova mensagem",isPresented:Binding(get:{alertNotice != nil},set:{if !$0{alertNotice=nil}}),presenting:alertNotice){event in
                Button("Abrir"){openIncoming(event)}
                Button("Fechar",role:.cancel){alertNotice=nil}
            }message:{event in
                Text((model.chat(event.conversationID)?.title ?? "Thried")+" — "+incomingPreview(event))
            }
    }
    private func canPresent(_ event:PixelIncomingMessageEvent)->Bool{
        guard scenePhase == .active,!appLock.locked,notificationStyle != "Nenhum",
              floatingStatus.session == nil || floatingStatus.phase == .floating,
              let chat=model.chat(event.conversationID),chat.unread>0,
              chat.messages.last(where:{$0.id==event.messageID && !$0.mine}) != nil,
              (chat.group ? groupNotices:messageNotices) else{return false}
        let reading=model.chatScreenVisible && model.activeChatID==chat.id
        return PixelIncomingMessageMotion.canNotify(reading:reading,blocked:chat.blocked==true,
            locked:chat.locked==true,archived:chat.archived,muted:chat.muted==true)
    }
    private func incomingPreview(_ event:PixelIncomingMessageEvent)->String{
        guard notificationPreview,let message=model.chat(event.conversationID)?.messages.last(where:{$0.id==event.messageID}) else{return "Nova mensagem"}
        return chatMessageSnippet(message)
    }
    private func presentIncoming(_ event:PixelIncomingMessageEvent){
        guard canPresent(event) else{return}
        if notificationStyle=="Alertas"{notice=nil;alertNotice=event}
        else if notificationStyle=="Banners"{alertNotice=nil;notice=event}
    }
    private func clearIncoming(){notice=nil;alertNotice=nil}
    private func openIncoming(_ event:PixelIncomingMessageEvent){
        guard canPresent(event) else{clearIncoming();return}
        clearIncoming()
        selected = .chats
        model.incomingNoticeOpenChatID=event.conversationID
    }
    @ViewBuilder private var incomingBanner:some View{
        if let notice,canPresent(notice),let chat=model.chat(notice.conversationID){
            PixelIncomingMessageBanner(event:notice,title:chat.title,preview:incomingPreview(notice),
                initials:chat.initials,color:chat.color,photoJPEG:chat.groupPreferences?.photoJPEG,
                onOpen:{openIncoming(notice)},onDismiss:{if self.notice?.id==notice.id{self.notice=nil}})
                .id(notice.id)
                .padding(.horizontal,8).padding(.top,5)
                .zIndex(10)
        }
    }
    private func acknowledgeMissedCalls(){
        if let data=PixelCallBadgeLedger.seenAfterOpening(history:callHistoryData),data != seenMissedCallData{
            seenMissedCallData=data
        }
    }
    @MainActor private func tabLabel(_ text:String,_ tab:MainTab,_ icon:String)->some View {
        let asset="Nav"+icon+(selected==tab ? "Selected":"Outline")
        let symbol:String? = themeIconStyle == "system" ? (tab == .marketplace ? (selected==tab ? "bag.fill":"bag") : tab == .chats ? (selected==tab ? "bubble.left.and.bubble.right.fill":"bubble.left.and.bubble.right") : tab == .calls ? (selected==tab ? "phone.fill":"phone") : "circle.dashed") : nil
        let count=tab == .chats ? (chatBadge ? unread:0) : tab == .updates ? (statusBadge ? model.statusInbox.unreadCount:0) : tab == .calls ? missedCallCount:0
        return Label{Text(text)}icon:{
            if tab == .chats || tab == .updates || (tab == .calls && count>0) {
                PixelUnreadTabIcon.image(asset:tab == .updates && selected != tab && count == 0 ? "NavUpdatesPlainOutline" : asset,count:count,dotOnly:tab == .updates,accent:accent,scheme:colorScheme,hybridChats:tab == .chats,systemName:symbol,badgeInk:tab == .calls ? ChatColors.foreground(for:PixelTheme.current().accent):nil,separatedCallBadge:tab == .calls)
            }else if let symbol{Image(systemName:symbol).renderingMode(.template)}else{Image(asset).renderingMode(.template)}
        }.accessibilityValue(count>0 ? "\(count) "+(tab == .updates ? "novos status":tab == .calls ? "ligações perdidas não vistas":"mensagens não lidas") : "")
    }
    @MainActor private func avatarIcon()->Image {
        // The white rim belongs to the avatar itself, not to the tab's
        // selection state. Keep both selected and inactive icons the same size.
        let avatar=Avatar(initials:pixelProfileInitials(model.profile.name),color:avatarIndex%5,size:28,photoJPEG:model.profile.photoJPEG)
            .overlay{Circle().strokeBorder(.white,lineWidth:1.6)}
            .frame(width:30,height:30)
            .overlay(alignment:.topTrailing){
                if settingsNoticeCount>0{PixelAccountAvatarDot(accent:accent)}
            }
        let renderer=ImageRenderer(content:avatar.environment(\.colorScheme,colorScheme));renderer.scale=3
        if let image=renderer.uiImage{return Image(uiImage:image.withRenderingMode(.alwaysOriginal)).renderingMode(.original)}
        return Image(systemName:"person.crop.circle")
    }
}
private enum ChatFilter: String,CaseIterable {case all="Todas",unread="Não lidas",favorites="Favoritos",groups="Grupos"}
struct PixelChatsTitleGeometry {
    let titleX:CGFloat
    let titleWidth:CGFloat
    let buttonX:CGFloat
    let buttonWidth:CGFloat

    init(width:CGFloat,leftReserved:CGFloat,rightReserved:CGFloat,idealTitleWidth:CGFloat){
        let availableLeft=min(max(0,leftReserved),max(0,width))
        let availableRight=max(availableLeft,width-max(0,rightReserved))
        let available=max(0,availableRight-availableLeft)
        buttonWidth=min(44,available)
        titleWidth=min(max(0,idealTitleWidth),max(0,available-buttonWidth))
        titleX=max(availableLeft,min((width-titleWidth)/2,availableRight-titleWidth-buttonWidth))
        buttonX=titleX+titleWidth
    }
}
private struct PixelChatsTitleLayout:Layout {
    let leftReserved:CGFloat
    let rightReserved:CGFloat

    func sizeThatFits(proposal:ProposedViewSize,subviews:Subviews,cache:inout ())->CGSize{
        let ideal=subviews.first?.sizeThatFits(.unspecified).width ?? 0
        return CGSize(width:proposal.width ?? leftReserved+ideal+44+rightReserved,height:proposal.height ?? 44)
    }
    func placeSubviews(in bounds:CGRect,proposal:ProposedViewSize,subviews:Subviews,cache:inout ()){
        guard subviews.count==2 else{return}
        let ideal=subviews[0].sizeThatFits(.unspecified).width
        let geometry=PixelChatsTitleGeometry(width:bounds.width,leftReserved:leftReserved,rightReserved:rightReserved,idealTitleWidth:ideal)
        subviews[0].place(at:CGPoint(x:bounds.minX+geometry.titleX,y:bounds.midY),anchor:.leading,
                          proposal:ProposedViewSize(width:geometry.titleWidth,height:bounds.height))
        subviews[1].place(at:CGPoint(x:bounds.minX+geometry.buttonX,y:bounds.midY),anchor:.leading,
                          proposal:ProposedViewSize(width:geometry.buttonWidth,height:bounds.height))
    }
}
// The filter is always mounted. Only its viewport height animates, keeping
// the conversation identities and row measurements stable throughout.
private struct PixelChatFilterRevealLayout:Layout {
    var progress:CGFloat
    var animatableData:CGFloat{
        get{progress}
        set{progress=newValue}
    }
    func sizeThatFits(proposal:ProposedViewSize,subviews:Subviews,cache:inout ())->CGSize{
        guard let content=subviews.first else{return .zero}
        let size=content.sizeThatFits(ProposedViewSize(width:proposal.width,height:nil))
        return CGSize(width:proposal.width ?? size.width,height:size.height*min(1,max(0,progress)))
    }
    func placeSubviews(in bounds:CGRect,proposal:ProposedViewSize,subviews:Subviews,cache:inout ()){
        guard let content=subviews.first else{return}
        let size=content.sizeThatFits(ProposedViewSize(width:bounds.width,height:nil))
        content.place(at:CGPoint(x:bounds.midX,y:bounds.minY),anchor:.top,
            proposal:ProposedViewSize(width:bounds.width,height:size.height))
    }
}
struct ChatsView: View {
    @Environment(\.pixelAccent) private var pixelGreen
    
    @EnvironmentObject private var model: PixelStore
    @EnvironmentObject private var floatingStatus:PixelStatusFloatingController
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @ScaledMetric(relativeTo:.body) private var editWidth:CGFloat=78
    @State private var filter=ChatFilter.all
    @State private var customFilter:String?=nil
    @State private var filtersExpanded=false
    @State private var search=""
    @State private var showNew=false
    @State private var showGlobalSearch=false
    @State private var showMenu=false
    @State private var showBrief=false
    @State private var selectionMode=false
    @State private var selectionMenu=false
    @State private var deleteSelected=false
    @State private var contextConfirm=false
    @State private var contextTarget:UUID?
    @State private var contextAction=""
    @State private var contextLists:Conversation?
    @State private var selected=Set<UUID>()
    @State private var offset:CGFloat=0
    @State private var goTo:UUID?
    @Namespace private var statusZoomNamespace
    @State private var statusAvatarFrames:[UUID:CGRect]=[:]
    @StateObject private var chatBarIntent=PixelTabBarIntent()
    @State private var openSwipe:ConversationSwipeSelection?
    @State private var swipeScrollAnchor:CGFloat?
    @State private var swipeMore:Conversation?
    @AppStorage("pixel.lock.hideFolder") private var hideLockedFolder=false
    @State private var lockRequest:Conversation?
    @State private var showLockedFolder=false
    @State private var lockAuthenticating=false
    @State private var lockFailed=false
    private var lockedCount:Int{model.conversations.filter{$0.locked==true}.count}
    private var secretMatch:Bool{!search.isEmpty && PixelLockSecret.matches(search)}
    private var revealLockRow:Bool{(lockedCount>0 || PixelLockSecret.exists) && !(hideLockedFolder && PixelLockSecret.exists) && search.isEmpty && filter == .all && customFilter == nil}
    private var unreadCount:Int { model.unreadConversationCount }
    private var archivedCount:Int { model.conversations.filter{$0.archived && $0.locked != true}.count }
    var visible:[Conversation] { model.pinnedFirst(model.conversations.filter{ chat in
        guard !chat.archived && chat.locked != true && !secretMatch else{return false};guard search.isEmpty || chat.title.localizedCaseInsensitiveContains(search) || chat.messages.contains(where:{$0.text.localizedCaseInsensitiveContains(search)})else{return false}
        if let customFilter,let list=model.chatLists.first(where:{$0.id==customFilter}){return list.members.contains(chat.id)}
        switch filter{case .all:return true;case .unread:return chat.unread>0;case .favorites:return chat.favorite;case .groups:return chat.group}
    }) }
    private let searchTravel:CGFloat=PixelSearchCollapseGeometry.travel
    private var chatRootModalBlocked:Bool {
        selectionMode || showNew || showBrief || contextLists != nil ||
        lockRequest != nil || swipeMore != nil
    }
    private var chatRootBlocked:Bool {
        chatRootModalBlocked || ((showGlobalSearch || showLockedFolder) && !model.chatTabReturnTransition)
    }
    // With the approved compact title, only the search strip collapses.
    private var collapse:CGFloat{min(1,max(0,offset/searchTravel))}
    var body: some View {
        mainLayout
            .background(PixelNavbarTransition(model:model,eligible:!chatRootModalBlocked && !model.mediaTabBarHidden && !model.archiveSelectionVisible,routeActive:goTo != nil || showGlobalSearch || showLockedFolder,intent:chatBarIntent).frame(width:0,height:0))
.toolbar(.hidden,for:.navigationBar).toolbarBackground(.hidden,for:.tabBar).toolbar(chatRootBlocked || model.conversationTabBarHidden || (goTo != nil && !model.chatTabReturnTransition) ? .hidden:.visible,for:.tabBar).navigationDestination(item:$goTo){id in ChatView(id:id)}
            .navigationDestination(isPresented:$showLockedFolder){LockedChatsView(authorized:true)}
            .navigationDestination(isPresented:$showGlobalSearch){LockedChatSearchView()}
            .pixelBottomSheet(item:$lockRequest){chat in LockChangeSheet(id:chat.id,dismissBeforeAuth:true)}
            .alert("Não foi possível autenticar",isPresented:$lockFailed){Button("OK",role:.cancel){}}message:{Text("Utilize o Face ID ou o código do dispositivo para abrir as conversas trancadas.")}
            .pixelBottomSheet(item:$contextLists){chat in ContextListsDemo(chat:chat)}
            .pixelBottomSheet(item:$swipeMore){chat in ConversationSwipeMoreSheet(id:chat.id)}
            .onAppear{resetTransientGestures();openRequestedNotice()}
            .onChange(of:model.incomingNoticeOpenChatID){_,_ in openRequestedNotice()}
            .onDisappear{resetTransientGestures()}
            .onChange(of:scenePhase){_,_ in resetTransientGestures()}
            .onChange(of:search){_,_ in openSwipe=nil}
            .onChange(of:filter){_,_ in openSwipe=nil}
            .onChange(of:customFilter){_,_ in openSwipe=nil}
            .onChange(of:selectionMode){_,active in openSwipe=nil;if active{filtersExpanded=false}}
            .onChange(of:goTo){_,_ in resetTransientGestures()}
            .confirmationDialog(contextAction+" conversa?",isPresented:$contextConfirm,titleVisibility:.visible){Button(contextAction,role:.destructive){if let id=contextTarget{switch contextAction{case "Bloquear","Desbloquear":model.toggleBlock(id);case "Limpar":model.clearConversation(id);case "Apagar":model.deleteConversation(id);default:break}};contextTarget=nil};Button("Cancelar",role:.cancel){contextTarget=nil}}message:{Text("A alteração é apenas local, dentro do protótipo fictício.")}
            .sheet(isPresented:$showNew){NewConversationView(onChoose:{id in showNew=false;DispatchQueue.main.asyncAfter(deadline:.now()+0.35){openChat(id)}})}
            .sheet(isPresented:$showBrief){PixelNavigationStack{List{Section("Não lidas"){ForEach(model.conversations.filter{$0.unread>0 && $0.locked != true}){c in Text("\(c.title): \(c.messages.last?.text ?? "")")}}}.navigationTitle("Em um relance").toolbar{ToolbarItem(placement:.confirmationAction){Button("Concluir"){showBrief=false}}}}}
            .confirmationDialog("Apagar conversas selecionadas?",isPresented:$deleteSelected,titleVisibility:.visible){Button("Apagar",role:.destructive){for id in selected{model.deleteConversation(id)};finishSelection()};Button("Cancelar",role:.cancel){}}message:{Text("Somente as conversas fictícias desta prévia serão removidas.")}
            .onPreferenceChange(PixelStatusAvatarFrameKey.self){statusAvatarFrames=$0}
    }
    private func openChatStatus(_ chat:Conversation){
        guard !selectionMode,goTo==nil else{return}
        guard model.contactStatusRing(for:chat.id) != .none else{openChat(chat.id);return}
        if floatingStatus.phase == .floating && floatingStatus.session?.originChatID==chat.id{
            floatingStatus.expand(reduceMotion:reduceMotion);return
        }
        let own=chat.title.hasPrefix("Minhas notas")
        let active=own ? model.ownStatuses.filter{$0.isActive()}:model.statusInbox.activeStories(for:chat.id)
        guard !active.isEmpty else{openChat(chat.id);return}
        let ordered=active.sorted{($0.createdAt ?? .distantPast)<($1.createdAt ?? .distantPast)}
        let story=own ? ordered[0]:(ordered.first{story in
            (0..<max(1,story.frames)).contains{model.statusInbox.viewed[story.id]?.contains($0) != true}
        } ?? ordered[0])
        let firstUnseen=own ? 0:((0..<max(1,story.frames)).first{model.statusInbox.viewed[story.id]?.contains($0) != true} ?? 0)
        floatingStatus.open(story,sequence:ordered,segment:firstUnseen,originChatID:chat.id,
            entryFrame:statusAvatarFrames[chat.id],reduceMotion:reduceMotion)
    }
    private var mainLayout:some View {
        GeometryReader{geo in
            ScrollViewReader{reader in
                chatSurface(top:geo.safeAreaInsets.top,height:geo.size.height,reader:reader)
            }
        }
    }
    private func chatSurface(top:CGFloat,height:CGFloat,reader:ScrollViewProxy)->some View{
        ZStack(alignment:.top){
            pixelBackground
            chatScroll(top:top,height:height,reader:reader)
            header(top:top)
            if selectionMode{selectionToolbar}
            if showMenu || selectionMenu{
                Color.black.opacity(0.001).contentShape(Rectangle()).ignoresSafeArea()
                    .onTapGesture(perform:dismissMenus).zIndex(4)
            }
        }
        // Only the actual morph control is overlaid on the list, not a
        // full-screen framed view when the menu is collapsed.
        .overlay(alignment:.topLeading){if !selectionMode{mainMorphMenu(top:top)}}
        .overlay(alignment:.bottomTrailing){if selectionMode{selectionMorphMenu}}
        .ignoresSafeArea(edges:.top)
        .background(pixelBackground)
        .onChange(of:model.chatLists){_,lists in
            if let customFilter,!lists.contains(where:{$0.id==customFilter}){self.customFilter=nil}
            if filter != .all && !lists.contains(where:{$0.title==filter.rawValue}){filter = .all}
        }
        // Reset the viewport only when opening from a scrolled list.
        // Do not run a competing scroll animation during the reveal/collapse.
        .onChange(of:filtersExpanded){_,expanded in
            if expanded && offset>1{
                var transaction=Transaction(animation:nil)
                transaction.disablesAnimations=true
                withTransaction(transaction){reader.scrollTo("full",anchor:.top)}
            }
        }
    }
    private func chatScroll(top:CGFloat,height:CGFloat,reader:ScrollViewProxy)->some View{
        ScrollView{
            VStack(spacing:0){
                // Safe-area + compact header + 10pt breathing room. There
                // is no large second title in the scroll content.
                Color.clear.frame(height:top+59).id("full")
                    .background{GeometryReader{g in Color.clear.preference(key:PixelOffsetKey.self,value:-g.frame(in:.named("pixel-scroll")).minY)}}
                filterReveal
                searchButton
                if secretMatch || revealLockRow{
                    Button{openLocked(bySecret:secretMatch)}label:{lockedRow}
                        .buttonStyle(.plain).disabled(selectionMode || lockAuthenticating)
                    separator
                }
                if archivedCount>0 && filter == .all && customFilter == nil && search.isEmpty{
                    NavigationLink{ArchivedView()}label:{archiveRow}
                        .buttonStyle(.plain).disabled(selectionMode).opacity(selectionMode ? 0.7:1)
                    separator
                }
                if visible.isEmpty && !secretMatch{emptyState.padding(.vertical,70).frame(maxWidth:.infinity)}
                chatListRows
                if !visible.isEmpty && !selectionMode{privacyFooter}
                Spacer(minLength:100)
            }.frame(minHeight:height+top+searchTravel,alignment:.top)
        }.coordinateSpace(name:"pixel-scroll")
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.always,axes:.vertical)
            .modifier(PixelChatsScrollTracking(offset:$offset))
            .modifier(PixelSearchSnapScroll(enabled:!selectionMode && !filtersExpanded))
            .onChange(of:openSwipe){_,value in swipeScrollAnchor=value == nil ? nil:offset}
            .onChange(of:offset){_,new in
                if let anchor=swipeScrollAnchor,abs(new-anchor)>32{openSwipe=nil}
            }
    }
    private var searchButton:some View{
        let geometry=PixelSearchCollapseGeometry(offset:filtersExpanded ? 0:offset)
        return Button{showGlobalSearch=true}label:{
            PixelCollapsingSearchBar(offset:filtersExpanded ? 0:offset){
                HStack(spacing:10){
                    PixelControlGlyph(name:"magnifyingglass",size:18,color:pixelMuted)
                    Text(searchPlaceholder).font(.body).foregroundStyle(pixelMuted)
                        .lineLimit(1).minimumScaleFactor(0.75)
                }.padding(.horizontal,14).frame(maxWidth:.infinity,alignment:.center)
            }
        }.buttonStyle(.plain).padding(.horizontal,16)
            .disabled(selectionMode || !geometry.interactive)
            .allowsHitTesting(!selectionMode && geometry.interactive)
            .accessibilityHidden(!geometry.interactive)
    }
    private var privacyFooter:some View{
        HStack(alignment:.top,spacing:7){
            Image(systemName:"lock.fill").font(.system(size:12))
            Text("Suas mensagens são de demonstração. ") + Text("Criptografia de ponta a ponta não configurada.").foregroundColor(pixelGreen)
        }.font(.system(size:13)).foregroundStyle(pixelMuted).padding(.horizontal,16)
            .padding(.vertical,17).frame(maxWidth:.infinity,alignment:.leading)
    }
    private var chatListRows:some View{
        // Keep the first viewport eagerly laid out while the filter height
        // changes. Long histories remain lazy past those initial rows.
        let chats=visible
        return VStack(spacing:0){
            ForEach(chats.prefix(24)){chat in stableChatRow(chat)}
            LazyVStack(spacing:0){
                ForEach(chats.dropFirst(24)){chat in stableChatRow(chat)}
            }
        }
    }
    private func stableChatRow(_ chat:Conversation)->some View{
        VStack(spacing:0){
            if selectionMode{selectableRow(chat)}else{swipeRow(chat)}
            separator
        }
        .transition(.identity)
    }
    private func selectableRow(_ chat:Conversation)->some View{
        let isSelected=selected.contains(chat.id)
        return Button{
            if isSelected{selected.remove(chat.id)}else{selected.insert(chat.id)}
        }label:{
            HStack(spacing:0){
                PixelSelectionMark(selected:isSelected).frame(width:40,alignment:.leading).padding(.leading,16)
                ConversationRow(chat:chat,mainListIcons:true,isTyping:model.typingConversationID==chat.id).padding(.leading,-16)
            }.contentShape(Rectangle()).background(isSelected ? pixelSurface(0.11):pixelBackground)
        }.buttonStyle(.plain).accessibilityAddTraits(isSelected ? .isSelected:[])
    }
    private func swipeRow(_ chat:Conversation)->some View{
        let hasStatus=model.contactStatusRing(for:chat.id) != .none
        return ConversationSwipeRow(chat:chat,open:$openSwipe,
            onRead:{if chat.unread>0{model.markRead(chat.id)}else{model.markUnread(chat.id)}},
            onPin:{model.togglePin(chat.id)},
            onMore:{swipeMore=chat},
            onArchive:{model.toggleArchive(chat.id)},
            onDelete:{block in if block{model.deleteAndBlockConversation(chat.id)}else{model.deleteConversation(chat.id)}},
            onOpen:{openChat(chat.id)},
            onOpenStatus:hasStatus ? {openChatStatus(chat)}:nil,
            hybridAvatar:true
        ){
            ConversationRow(chat:chat,statusZoomNamespace:statusZoomNamespace,mainListIcons:true,isTyping:model.typingConversationID==chat.id,
                reportStatusOrigin:hasStatus,detachedStatus:floatingStatus.session?.originChatID==chat.id && floatingStatus.phase.compact)
                .contextMenu(menuItems:{chatContextItems(chat)},preview:{ChatPeekDemo(id:chat.id)})
                .task(id:chat.messages.last?.id){await PixelVoiceWaveSamples.warmRecent(chat.messages)}
        }
    }
    @ViewBuilder private func chatContextItems(_ chat:Conversation)->some View{
        Button(chat.unread>0 ? "Marcar como lida":"Marcar como não lida",systemImage:"bubble.left"){if chat.unread>0{model.markRead(chat.id)}else{model.markUnread(chat.id)}}
        Button("Arquivar",systemImage:"archivebox"){model.toggleArchive(chat.id)}
        Button(chat.muted==true ? "Reativar som":"Silenciar",systemImage:chat.muted==true ? "bell":"bell.slash"){model.toggleMute(chat.id)}
        Button{lockRequest=chat}label:{Label("Trancar conversa",image:"GroupPNGLockChat")}
        Button(chat.favorite ? "Remover dos favoritos":"Adicionar aos favoritos",systemImage:chat.favorite ? "heart.fill":"heart"){model.toggleFavorite(chat.id)}
        Button(chat.isPinned ? "Desafixar":"Fixar",systemImage:chat.isPinned ? "pin.slash":"pin"){model.togglePin(chat.id)}
        Button("Selecionar conversa",systemImage:"checkmark.circle"){selectionMode=true;selected.insert(chat.id)}
        Button("Adicionar à lista",systemImage:"person.crop.rectangle.stack"){contextLists=chat}
        if chat.isPerson{Button(chat.blocked==true ? "Desbloquear "+chat.title:"Bloquear "+chat.title,systemImage:"nosign"){contextTarget=chat.id;contextAction=chat.blocked==true ? "Desbloquear":"Bloquear";contextConfirm=true}}
        Button("Limpar conversa",systemImage:"xmark.circle"){contextTarget=chat.id;contextAction="Limpar";contextConfirm=true}
        Button("Apagar conversa",systemImage:"trash",role:.destructive){contextTarget=chat.id;contextAction="Apagar";contextConfirm=true}
    }
    private func mainMorphMenu(top:CGFloat)->some View{
        PixelGlassMorphMenu(expanded:$showMenu,menuHeight:260,label:"Editar conversas e mais opções",
            triggerText:"Editar",triggerWidth:min(96,editWidth)){menuPanel}
            .padding(.leading,16).padding(.top,top+5)
    }
    private var selectionMorphMenu:some View{
        PixelGlassMorphMenu(expanded:$selectionMenu,size:48,menuWidth:250,menuHeight:104,anchor:.bottomTrailing,glyph:23,label:"Mais opções de seleção"){
            VStack(spacing:0){
                selectionOption("Apagar…",enabled:!selected.isEmpty){selectionMenu=false;deleteSelected=true}
                selectionOption("Marcar tudo como lido",enabled:!selected.isEmpty){for id in selected{model.markRead(id)};finishSelection()}
            }.padding(.vertical,8)
        }.padding(.trailing,16).padding(.bottom,15)
    }
    private func openChat(_ id:UUID){chatBarIntent.hideBeforeNavigation();goTo=id}
    private func openRequestedNotice(){
        guard let id=model.incomingNoticeOpenChatID else{return}
        model.incomingNoticeOpenChatID=nil
        guard let chat=model.chat(id),chat.locked != true,chat.blocked != true else{return}
        resetTransientGestures()
        if selectionMode{finishSelection()}
        openChat(id)
    }
    private func resetTransientGestures(){
        var transaction=Transaction(animation:nil)
        transaction.disablesAnimations=true
        withTransaction(transaction){showMenu=false;selectionMenu=false;filtersExpanded=false;openSwipe=nil;swipeScrollAnchor=nil}
    }
    private func dismissMenus(){if showMenu{closeMenu()};selectionMenu=false}
    private var searchPlaceholder:String {switch filter{case .all:return "Buscar";case .unread:return "Pesquisar conversas não lidas";case .favorites:return "Pesquisar favoritos";case .groups:return "Pesquisar grupos"}}
    private func filterOption(for id:String)->ChatFilter?{
        ["unread":ChatFilter.unread,"favorites":.favorites,"groups":.groups][id]
    }
    private func filterIsActive(_ id:String?)->Bool{
        guard let id else{return filter == .all && customFilter == nil}
        if let option=filterOption(for:id){return filter==option && customFilter==nil}
        return customFilter==id
    }
    private func selectFilter(_ id:String?){
        if let id,let option=filterOption(for:id){filter=option;customFilter=nil}
        else{filter = .all;customFilter=id}
        filtersExpanded=false
    }
    private var selectedFilterName:String{
        if let customFilter,let list=model.chatLists.first(where:{$0.id==customFilter}){return list.title}
        return filter.rawValue
    }
    private var titleFilterButton:some View{
        Button{
            openSwipe=nil
            filtersExpanded.toggle()
        }label:{
            Image(systemName:"line.3.horizontal.decrease")
                .font(.system(size:20,weight:.semibold))
                .foregroundStyle(pixelGreen)
                .frame(width:44,height:44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Filtrar conversas")
        .accessibilityValue(selectedFilterName + (filtersExpanded ? ", expandido" : ", recolhido"))
        .accessibilityHint(filtersExpanded ? "Recolhe os filtros" : "Expande os filtros abaixo do título")
    }
    private var filterReveal:some View{
        let expanded=filtersExpanded && !selectionMode
        return PixelChatFilterRevealLayout(progress:expanded ? 1:0){
            expandedFilterList
        }
        .clipped()
        .allowsHitTesting(expanded)
        .accessibilityHidden(!expanded)
        .animation(reduceMotion ? nil:.easeInOut(duration:0.24),value:expanded)
    }
    private var expandedFilterList:some View{
        VStack(spacing:0){
            filterListRow("Todas",id:nil)
            ForEach(model.chatLists){list in
                // Hairline runs from edge to edge; no pill, inset card,
                // separate material or popover around the options.
                Rectangle().fill(pixelDivider)
                    .frame(height:1/UIScreen.main.scale)
                    .accessibilityHidden(true)
                let title=list.id=="unread" && unreadCount>0
                    ? "\(list.title) (\(pixelUnreadLabel(unreadCount)))":list.title
                filterListRow(title,id:list.id)
            }
        }
        .padding(.vertical,5)
        .frame(maxWidth:.infinity)
        .background(pixelBackground)
    }
    private func filterListRow(_ title:String,id:String?)->some View{
        let active=filterIsActive(id)
        return Button{selectFilter(id)}label:{
            Text(title)
                .font(.body.weight(active ? .semibold : .regular))
                .foregroundStyle(active ? pixelGreen : pixelInk)
                .lineLimit(1).minimumScaleFactor(0.7)
                .overlay(alignment:.trailing){
                    if active{
                        Image(systemName:"checkmark")
                            .font(.system(size:14,weight:.semibold))
                            .foregroundStyle(pixelGreen)
                            .offset(x:22)
                            .accessibilityHidden(true)
                    }
                }
                .padding(.horizontal,36)
                .frame(maxWidth:.infinity,minHeight:44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(active ? .isSelected:[])
    }
    private func openLocked(bySecret:Bool){
        guard !lockAuthenticating else{return}
        if bySecret {
            guard secretMatch else{return}
            search=""
            UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder),to:nil,from:nil,for:nil)
            showLockedFolder=true;return
        }
        lockAuthenticating=true
        Task{let ok=await pixelAuthenticateLock("Abrir conversas trancadas do Thried");lockAuthenticating=false;if ok{showLockedFolder=true}else{lockFailed=true}}
    }
    private var lockedRow:some View {
        HStack(spacing:12){
            LockChatGlyph().stroke(pixelMuted,style:StrokeStyle(lineWidth:1.5,lineCap:.round,lineJoin:.round)).frame(width:20,height:20).frame(width:60)
            Text("Conversas trancadas").font(.body.weight(.semibold))
            Spacer()
        }.foregroundStyle(pixelMuted).padding(.horizontal,16).frame(minHeight:45).contentShape(Rectangle())
    }
    private var archiveRow:some View {HStack(spacing:12){PixelControlGlyph(name:"archivebox",size:17,color:pixelMuted).frame(width:60);Text("Arquivadas").font(.system(size:17,weight:.semibold));Spacer();Text("\(archivedCount)").font(.system(size:13))}.foregroundStyle(pixelMuted).padding(.horizontal,16).frame(minHeight:45).contentShape(Rectangle())}
    private var separator:some View {Rectangle().fill(pixelDivider).frame(height:1/UIScreen.main.scale).padding(.leading,selectionMode ? 126:86).padding(.trailing,16)}
    private var emptyState:some View {VStack(spacing:16){Image(systemName:filter == .unread ? "checkmark.circle.fill":"person.crop.circle.badge.plus").font(.system(size:64,weight:.light)).foregroundStyle(pixelGreen);Text(filter == .unread ? "Nenhuma conversa não lida":filter == .favorites ? "Adicionar aos favoritos":"Nenhuma conversa").font(.system(size:26,weight:.bold)).multilineTextAlignment(.center);Text("As conversas deste filtro aparecerão aqui.").foregroundStyle(pixelMuted).multilineTextAlignment(.center);Button("Mostrar todas as conversas"){filter = .all;customFilter=nil}.foregroundStyle(pixelGreen)}.padding(.horizontal,20)}
    private func header(top:CGFloat)->some View {
        let progress=selectionMode ? CGFloat(1):collapse
        return HStack{
            if selectionMode{
                PixelRoundButton(icon:"checkmark",glyph:26,color:.white,tint:pixelGreen,label:"Concluir seleção"){finishSelection()}
            }else{Color.clear.frame(width:min(96,editWidth),height:44).accessibilityHidden(true)}
            Spacer()
            if !selectionMode{
                PixelRoundButton(icon:"square.and.pencil",glyph:22,color:pixelAccentActionIconInk,tint:pixelGreen,label:"Nova conversa"){showNew=true}
            }
        }.overlay{
            if selectionMode{
                Text("\(selected.count) selecionados")
                    .font(.headline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.65)
                    .padding(.horizontal,max(108,min(104,editWidth)+12))
                    .accessibilityAddTraits(.isHeader)
                    .allowsHitTesting(false)
            }else{
                PixelChatsTitleLayout(leftReserved:min(96,editWidth)+4,rightReserved:48){
                    Text("Thried")
                        .font(.headline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.65)
                        .accessibilityAddTraits(.isHeader)
                        .allowsHitTesting(false)
                    titleFilterButton
                }
            }
        }
        .padding(.horizontal,16).frame(height:44)
        .padding(.top,top+5)
        .padding(.bottom,selectionMode ? 10:8)
        .background{
            PixelHeaderBackdropSurface(progress:Double(progress),base:pixelBackground)
        }
    }
    private var menuPanel:some View { VStack(spacing:0){ menuButton("Selecionar\nconversas",icon:"checkmark.circle"){ selectionMode=true;closeMenu() };menuButton("Marcar tudo\ncomo lido",icon:"checkmark.message"){ for c in model.conversations where c.locked != true{model.markRead(c.id)};closeMenu() };menuButton("Em um relance",icon:"sparkles"){closeMenu();showBrief=true};menuButton(model.demoMessagePending ? "Teste agendado":"Simular mensagem",icon:"message.badge"){closeMenu();model.scheduleIncomingDemoMessage()} }.padding(.vertical,7).frame(width:250) }
    private func menuButton(_ text:String,icon:String,action:@escaping()->Void)->some View{Button(action:action){HStack(spacing:16){Image(systemName:icon).font(.system(size:19)).frame(width:31);Text(text).font(.body).multilineTextAlignment(.leading);Spacer()}.foregroundStyle(pixelInk).padding(.horizontal,24).frame(height:64)}.buttonStyle(.plain)}
    private var selectionToolbar:some View{VStack{Spacer();HStack{Button{for id in selected{model.toggleArchive(id)};finishSelection()}label:{Text("Arquivar").font(.system(size:17,weight:.semibold)).foregroundStyle(selected.isEmpty ? pixelMuted:pixelInk).padding(.horizontal,17).frame(height:48).pixelGlass(Capsule(),interactive:true)}.buttonStyle(.plain).disabled(selected.isEmpty).opacity(selected.isEmpty ? 0.65:1);Spacer();Color.clear.frame(width:48,height:48).accessibilityHidden(true)}.padding(.horizontal,16).padding(.bottom,15)}}
    private func selectionOption(_ title:String,enabled:Bool,action:@escaping()->Void)->some View{Button(action:action){Text(title).font(.system(size:17)).foregroundStyle(enabled ? pixelInk:pixelMuted.opacity(0.5)).frame(maxWidth:.infinity,alignment:.leading).padding(.horizontal,25).frame(height:44)}.buttonStyle(.plain).disabled(!enabled)}
    private func finishSelection(){withAnimation(reduceMotion ? nil:.snappy){selectionMode=false;selectionMenu=false;selected.removeAll()}}
    private func closeMenu(){withAnimation(reduceMotion ? nil:.spring(response:0.26,dampingFraction:0.85)){showMenu=false}}
}
// Native geometry keeps moving even when the initial marker is far offscreen
// (the preference-only path was observed to leave the header expanded).
private struct PixelChatsScrollTracking:ViewModifier{
    @Binding var offset:CGFloat
    @ViewBuilder func body(content:Content)->some View{
        if #available(iOS 18.0,*){
            content.onScrollGeometryChange(for:CGFloat.self){geometry in
                max(0,geometry.contentOffset.y+geometry.contentInsets.top)
            }action:{_,value in offset=value}
        }else{
            content.onPreferenceChange(PixelOffsetKey.self){value in offset=max(0,value)}
        }
    }
}
extension Conversation {
    // Preserve the existing list demo condition in both locations.
    var showsPixelAvatarTimer: Bool { title.hasPrefix("Minhas notas") }
}

enum PixelConversationAvatarSizing{
    static func diameter(standard:CGFloat,compact:Bool,hybrid:Bool)->CGFloat{
        compact ? standard*48/56:standard*(hybrid ? 60.0/56.0:1)
    }
}

struct ConversationRow:View {
    @Environment(\.pixelAccent) private var pixelGreen
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(PixelModKeys.hidePreviews) private var hidePreviews=false
    @AppStorage(PixelModKeys.hideTimes) private var hideTimes=false
    @AppStorage(PixelModKeys.compactChats) private var compactChats=false
    let chat:Conversation
    var statusZoomNamespace:Namespace.ID?=nil
    @ScaledMetric(relativeTo:.body) private var standardAvatar:CGFloat=56
    var mainListIcons = false
    var isTyping=false
    var reportStatusOrigin=false
    var detachedStatus=false
    private var showTyping:Bool{isTyping && !hidePreviews && chat.locked != true && chat.blocked != true}
    @ScaledMetric(relativeTo: .subheadline) private var previewHeight: CGFloat = 18
    private var avatarSize:CGFloat{PixelConversationAvatarSizing.diameter(standard:standardAvatar,compact:compactChats,hybrid:mainListIcons)}
    private var snippet:String{
        guard let last=chat.messages.last else{return chat.isBroadcast ? "\(chat.broadcastRecipientIDs?.count ?? 0) destinatários":"Nova conversa"}
        if hidePreviews{return "Prévia oculta"}
        if last.kind=="voice"{return "Mensagem de voz (\(chatDuration(last.duration ?? 15)))"}
        if last.kind=="call"{return mainListIcons && isMissedCall(last) ? last.text : "Ligação de voz"}
        return chatMessageSnippet(last)
    }
    var body:some View{
        HStack(alignment:.center,spacing:mainListIcons ? 10:12){
            avatar
            VStack(alignment:.leading,spacing:compactChats ? 3:5){
                HStack(alignment:.firstTextBaseline){
                    Text(chat.title).font(.body.weight(.semibold)).lineLimit(1).layoutPriority(1)
                    if mainListIcons && chat.muted == true{rowGlyph("RowMuted").accessibilityLabel("Silenciada")}
                    Spacer(minLength:6)
                    if !hideTimes,let msg=chat.messages.last{
                        Text(dateLabel(msg.date)).font(.footnote).foregroundStyle(chat.unread>0 && chat.muted != true ? pixelGreen:pixelMuted).lineLimit(1)
                    }
                }
                HStack(alignment:.top,spacing:5){
                    // Keep the outgoing preview in the same measured slot.
                    // Only its opacity changes during typing; no row or scroll
                    // position is animated. Receipt swaps text immediately.
                    ZStack(alignment:.topLeading){
                        HStack(alignment:.top,spacing:mainListIcons ? previewTextGap:5){
                            if !hidePreviews{
                                if mainListIcons {
                                    if hasMainPreviewGlyphs{
                                        HStack(alignment:.top,spacing:3.5*previewScale){previewGlyphs}
                                    }
                                }else{previewGlyphs}
                            }
                            Text(snippet).font(.subheadline).foregroundStyle(pixelMuted).lineLimit(compactChats ? 1:2)
                        }
                        .opacity(showTyping ? 0:1)
                        .accessibilityHidden(showTyping)
                        Text("digitando...").font(.subheadline.italic()).foregroundStyle(pixelMuted)
                            .lineLimit(1).opacity(showTyping ? 1:0)
                            .accessibilityHidden(!showTyping)
                    }
                    .frame(maxWidth:.infinity,alignment:.leading)
                    .animation(reduceMotion || !showTyping ? nil:.easeInOut(duration:PixelIncomingMessageMotion.typingFade),value:showTyping)
                    if chat.muted == true && !mainListIcons {
                        PixelControlGlyph(name:"bell.slash.fill",size:14,color:pixelMuted).accessibilityLabel("Silenciada")
                    }
                    if mainListIcons{
                        // A reserved minimum badge size keeps text and avatar
                        // from jumping when the first unread message arrives.
                        ZStack(alignment:.trailing){
                            Color.clear.frame(width:21,height:21).accessibilityHidden(true)
                            unreadBadge
                        }
                    }else{unreadBadge}
                    if chat.isPinned{Image(systemName:"pin.fill").rotationEffect(.degrees(40)).foregroundStyle(pixelMuted).font(.system(size:13))}
                }
            }.frame(maxHeight:.infinity,alignment:.top).padding(.vertical,compactChats ? 7:(mainListIcons ? 8:10))
        }.padding(.horizontal,16).frame(minHeight:minimumRowHeight).contentShape(Rectangle())
    }
    private var minimumRowHeight:CGFloat {
        let base:CGFloat=compactChats ? 64:(mainListIcons ? 76:80)
        // Keep the decorative protrusion inside the swipe row's rectangular clipping,
        // even when the scaled avatar grows beyond the ordinary minimum height.
        return chat.showsPixelAvatarTimer ? max(base,avatarSize + 2 * 2.333 * avatarSize / 56) : base
    }
    private var avatar:some View{
        Group{
            if chat.isBroadcast{BroadcastAvatar(size:avatarSize)}
            else{PixelContactStatusAvatar(chat:chat,size:avatarSize,detached:detachedStatus)}
        }
        .background{
            if reportStatusOrigin{
                GeometryReader{geo in
                    Color.clear.preference(key:PixelStatusAvatarFrameKey.self,value:[chat.id:geo.frame(in:.global)])
                }
            }
        }
        // The zoom configuration clips only the avatar source, not the timer.
        .modifier(PixelPhotoZoomSource(id:chat.id,namespace:statusZoomNamespace,cornerRadius:avatarSize/2))
        .overlay(alignment:.bottomTrailing){
            if chat.showsPixelAvatarTimer {
                let factor = avatarSize / 56
                Image("TimerList").renderingMode(.template).resizable().scaledToFit()
                    .frame(width:20 * factor, height:20 * factor)
                    .foregroundStyle(pixelMuted)
                    .frame(width:24.667 * factor, height:24.667 * factor)
                    .background(pixelBackground, in:Circle())
                    .offset(x:2.333 * factor, y:2.333 * factor)
                    .allowsHitTesting(false).accessibilityHidden(true)
            }
        }
    }
    private var previewScale:CGFloat { previewHeight / 18 }
    private var hasMainPreviewGlyphs:Bool {
        guard let last=chat.messages.last else{return false}
        return showsMainChecks(last) || ["deleted","call","sticker","photo","image","contact","voice","gif"].contains(last.kind)
    }
    private func showsMainChecks(_ last:Message)->Bool {
        last.mine && !chat.isBroadcast && last.photoJPEG == nil && last.recordedAudio == nil
    }
    private var previewTextGap:CGFloat {
        guard let last=chat.messages.last, !hidePreviews,hasMainPreviewGlyphs else{return 5*previewScale}
        // Match the optical gap from the approved 3x row crops, preserving
        // each image's independent natural size and the text's own font.
        let gap:CGFloat
        switch last.kind{
        case "call":gap=6
        case "deleted":gap=2.5
        case "voice":gap=4.5
        default:gap=4
        }
        return gap*previewScale
    }
    private func rowGlyph(_ asset: String, tint: Color = pixelMuted) -> some View {
        let size = UIImage(named: asset)?.size ?? CGSize(width:16,height:16)
        return Image(asset).renderingMode(.template).resizable().scaledToFit()
            .frame(width:previewScale*size.width,height:previewScale*size.height)
            .frame(height:previewHeight,alignment:.center).foregroundStyle(tint)
    }
    private func isMissedCall(_ message: Message) -> Bool {
        guard message.kind == "call", !message.mine else { return false }
        return ["ligação de voz perdida", "ligação perdida"].contains(
            message.text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        )
    }
    @ViewBuilder private var previewGlyphs:some View {
        if mainListIcons {
            if let last = chat.messages.last {
                if showsMainChecks(last) {
                    rowGlyph("RowChecks", tint: chat.title.hasPrefix("Minhas notas") ? Color.blue : pixelMuted)
                        .accessibilityHidden(true)
                }
                switch last.kind {
                case "deleted": rowGlyph("RowDeleted").accessibilityHidden(true)
                case "call":
                    if isMissedCall(last) {
                        rowGlyph("RowMissed", tint: Color(red: 1, green: 0.30, blue: 0.37)).accessibilityHidden(true)
                    } else if last.mine {
                        rowGlyph("RowCall").accessibilityHidden(true)
                    } else {
                        Image(systemName:"phone.arrow.up.right").font(.system(size:15)).foregroundStyle(pixelMuted)
                    }
                case "sticker": rowGlyph("RowSticker").accessibilityHidden(true)
                case "photo", "image": rowGlyph("RowPhoto").accessibilityHidden(true)
                case "contact": rowGlyph("RowContact").accessibilityHidden(true)
                case "voice": rowGlyph("RowVoice").accessibilityHidden(true)
                case "gif": PixelGIFBadge(fill:pixelMuted,ink:.black)
                default: EmptyView()
                }
            }
        } else {
            originalPreviewGlyphs
        }
    }
    @ViewBuilder private var originalPreviewGlyphs:some View{
        if chat.messages.last?.mine==true && !chat.isBroadcast && chat.messages.last?.photoJPEG==nil && chat.messages.last?.recordedAudio==nil{
            PixelDoubleCheck().stroke(chat.title.hasPrefix("Minhas notas") ? Color.blue:pixelMuted,style:StrokeStyle(lineWidth:1.6,lineCap:.round,lineJoin:.round)).frame(width:18,height:13).padding(.top,3)
        }
        if let kind=chat.messages.last?.kind{
            switch kind{
            case "voice":Image(systemName:"mic.fill").font(.system(size:15)).foregroundStyle(pixelMuted)
            case "call":Image(systemName:"phone.arrow.up.right").font(.system(size:15)).foregroundStyle(pixelMuted)
            case "sticker":Image(systemName:"face.smiling").font(.system(size:15)).foregroundStyle(pixelMuted)
            case "gif":PixelGIFBadge(fill:pixelMuted,ink:.black)
            case "photo","image":Image(systemName:"camera.fill").font(.system(size:15)).foregroundStyle(pixelMuted)
            default:EmptyView()
            }
        }
    }
    @ViewBuilder private var unreadBadge:some View{
        if chat.unread>0{
            if chat.manuallyUnread==true{Circle().fill(pixelGreen).frame(width:13,height:13).accessibilityLabel("Não lida")}
            else if mainListIcons{
                Text(pixelUnreadLabel(chat.unread)).font(.system(size:13,weight:.semibold))
                    .foregroundStyle(chat.muted == true ? pixelInk:ChatColors.foreground(for:PixelTheme.current().accent)).monospacedDigit()
                    .padding(.horizontal,5).frame(minWidth:21,minHeight:21)
                    .background(chat.muted == true ? pixelSurface(0.21):pixelGreen,in:Capsule())
                    .accessibilityLabel("\(chat.unread) mensagens não lidas")
            }else{Text("\(chat.unread)").font(.system(size:13,weight:.medium)).foregroundStyle(.black).padding(.horizontal,5).frame(minWidth:18,minHeight:18).background(pixelGreen,in:Capsule())}
        }
    }
    private func dateLabel(_ date:Date)->String{
        let cal=Calendar.current
        if cal.isDateInToday(date){return date.formatted(.dateTime.hour().minute())}
        if cal.isDateInYesterday(date){return "Ontem"}
        return date.formatted(.dateTime.day().month().year())
    }
}
private struct PixelSelectionMark:View {
    @Environment(\.pixelAccent) private var pixelGreen
    
    let selected:Bool
    var body:some View {
        ZStack {
            Circle().strokeBorder(selected ? pixelGreen:pixelSurface(0.30),lineWidth:1.5)
            if selected{Circle().fill(pixelGreen);Image(systemName:"checkmark").font(.system(size:13,weight:.semibold)).foregroundStyle(.white)}
        }.frame(width:22,height:22).accessibilityHidden(true)
    }
}
struct ArchivedView: View {
    @Environment(\.pixelAccent) private var pixelGreen
    
    @EnvironmentObject private var model: PixelStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("pixel.keepArchived") private var keep=true
    @State private var menu=false
    @State private var preference=false
    @State private var selecting=false
    @State private var selected=Set<UUID>()
    @State private var selectionMenu=false
    @State private var clearConfirm=false
    @State private var archiveHeaderHeight:CGFloat=54
    @State private var scrollOffset:CGFloat=0
    @State private var openSwipe:ConversationSwipeSelection?
    @State private var swipeScrollAnchor:CGFloat?
    @State private var swipeMore:Conversation?
    @State private var goTo:UUID?
    @State private var archiveLock:Conversation?
    @State private var archiveLists:Conversation?
    @State private var archiveContextTarget:UUID?
    @State private var archiveContextAction=""
    @State private var archiveContextConfirm=false
    private var archives: [Conversation] { model.pinnedFirst(model.conversations.filter{$0.archived && $0.locked != true}) }
    private var active: [Conversation] { archives.filter { selected.contains($0.id) } }

    var body:some View {
        GeometryReader { geo in
            let top=geo.safeAreaInsets.top
            let bottom=geo.safeAreaInsets.bottom
            ZStack(alignment:.top) {
                pixelBackground.ignoresSafeArea()
                ScrollView {
                    VStack(spacing:0) {
                        Color.clear.frame(height:top+archiveHeaderHeight).background{GeometryReader{g in Color.clear.preference(key:PixelOffsetKey.self,value:-g.frame(in:.named("archive-scroll")).minY)}}
                        Button { preference=true } label: {
                            (Text("Essas conversas permanecem arquivadas quando você recebe novas mensagens. ").foregroundStyle(pixelMuted)
                             + Text("Toque para mudar").foregroundStyle(pixelGreen).bold())
                                .font(.system(size:13.5))
                                .multilineTextAlignment(.center)
                                .padding(.horizontal,24).frame(minHeight:61).frame(maxWidth:.infinity)
                                .background(pixelCard)
                        }.buttonStyle(.plain)
                        Rectangle().fill(pixelDivider).frame(height:0.5)
                        if archives.isEmpty {
                            Text("Nenhuma conversa arquivada").foregroundStyle(pixelMuted).padding(.top,60)
                        }
                        ForEach(archives) { c in
                            if selecting {
                                Button {
                                    withAnimation(reduceMotion ? nil:.easeOut(duration:0.15)) {
                                        if selected.contains(c.id) { selected.remove(c.id) } else { selected.insert(c.id) }
                                    }
                                } label: {
                                    HStack(spacing:0) {
                                        PixelSelectionMark(selected:selected.contains(c.id)).frame(width:40,alignment:.leading).padding(.leading,16)
                                        ConversationRow(chat:c).padding(.leading,-16)
                                    }.contentShape(Rectangle()).background(selected.contains(c.id) ? pixelSurface(0.11) : pixelBackground)
                                }.buttonStyle(.plain).accessibilityAddTraits(selected.contains(c.id) ? .isSelected : [])
                            } else {
                                ConversationSwipeRow(chat:c,open:$openSwipe,
                                    onRead:{if c.unread>0{model.markRead(c.id)}else{model.markUnread(c.id)}},
                                    onPin:{model.togglePin(c.id)},
                                    onMore:{swipeMore=c},
                                    onArchive:{model.toggleArchive(c.id)},
                                    onDelete:{block in if block{model.deleteAndBlockConversation(c.id)}else{model.deleteConversation(c.id)}},
                                    onOpen:{goTo=c.id}
                                ){
                                    ConversationRow(chat:c)
                                        .contextMenu(menuItems:{
                                            Button(c.unread>0 ? "Marcar como lida":"Marcar como não lida",systemImage:"bubble.left"){if c.unread>0{model.markRead(c.id)}else{model.markUnread(c.id)}}
                                            Button("Desarquivar",systemImage:"archivebox"){model.toggleArchive(c.id)}
                                            Button(c.muted==true ? "Reativar som":"Silenciar",systemImage:c.muted==true ? "bell":"bell.slash"){model.toggleMute(c.id)}
                                            Button{archiveLock=c}label:{Label("Trancar conversa",image:"GroupPNGLockChat")}
                                            Button(c.favorite ? "Remover dos favoritos":"Adicionar aos favoritos",systemImage:c.favorite ? "heart.fill":"heart"){model.toggleFavorite(c.id)}
                                            Button(c.isPinned ? "Desafixar":"Fixar",systemImage:c.isPinned ? "pin.slash":"pin"){model.togglePin(c.id)}
                                            Button("Selecionar conversa",systemImage:"checkmark.circle"){startSelection();selected.insert(c.id)}
                                            Button("Adicionar à lista",systemImage:"person.crop.rectangle.stack"){archiveLists=c}
                                            if c.isPerson{Button(c.blocked==true ? "Desbloquear "+c.title:"Bloquear "+c.title,systemImage:"nosign"){archiveContextTarget=c.id;archiveContextAction=c.blocked==true ? "Desbloquear":"Bloquear";archiveContextConfirm=true}}
                                            Button("Limpar conversa",systemImage:"xmark.circle"){archiveContextTarget=c.id;archiveContextAction="Limpar";archiveContextConfirm=true}
                                            Button("Apagar conversa",systemImage:"trash",role:.destructive){archiveContextTarget=c.id;archiveContextAction="Apagar";archiveContextConfirm=true}
                                        },preview:{ChatPeekDemo(id:c.id)})
                                        .task(id:c.messages.last?.id){await PixelVoiceWaveSamples.warmRecent(c.messages)}
                                }
                            }
                            Rectangle().fill(pixelDivider).frame(height:0.5)
                                .padding(.leading,selecting ? 128:84).padding(.trailing,16)
                        }
                    }.padding(.bottom,selecting ? bottom+72 : bottom+12)
                }.coordinateSpace(name:"archive-scroll").scrollIndicators(.hidden).onPreferenceChange(PixelOffsetKey.self){ value in
                    if let anchor=swipeScrollAnchor,abs(value-anchor)>32{openSwipe=nil}
                    scrollOffset=value
                }.onChange(of:openSwipe){_,value in swipeScrollAnchor=value == nil ? nil:scrollOffset}
                VStack(spacing:0) {
                    Color.clear.frame(height:top)
                    AccountHeader(title:"Arquivadas",action:{dismiss()}) {
                        if selecting {
                            PixelRoundButton(icon:"checkmark",glyph:26,color:.white,tint:pixelGreen,label:"Concluir seleção"){finishSelection()}
                        } else {
                            Color.clear.frame(width:44,height:44).accessibilityHidden(true)
                        }
                    }.background{GeometryReader{g in Color.clear.preference(key:AccountHeaderHeightKey.self,value:g.size.height)}}
                    Rectangle().fill(pixelDivider).frame(height:0.5)
                }.background(pixelBackground)
                if selecting { selectionToolbar(bottom:bottom) }
                if menu || selectionMenu {
                    Color.black.opacity(0.001).contentShape(Rectangle()).ignoresSafeArea()
                        .onTapGesture { menu=false;selectionMenu=false }.zIndex(4)
                }
                if !selecting {
                    PixelGlassMorphMenu(expanded:$menu,menuWidth:250,menuHeight:142,anchor:.topTrailing) {
                        VStack(spacing:0) {
                            archiveMenuRow("Selecionar\nconversas",icon:"checkmark.circle"){
                                menu=false
                                if reduceMotion { startSelection() }
                                else { DispatchQueue.main.asyncAfter(deadline:.now()+0.30){startSelection()} }
                            }
                            archiveMenuRow("Editar configurações\nde arquivamento",icon:"gearshape"){menu=false;preference=true}
                        }.padding(.vertical,7)
                    }.padding(.top,top).padding(.trailing,16)
                        .frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.topTrailing).zIndex(5)
                } else if active.isEmpty {
                    PixelGlassMorphMenu(expanded:$selectionMenu,size:48,menuWidth:232,menuHeight:64,anchor:.bottomTrailing,label:"Mais opções de seleção") {
                        archiveMenuRow("Selecionar todas",icon:"checkmark.circle"){
                            selectionMenu=false
                            withAnimation(reduceMotion ? nil:.snappy(duration:0.25)){selected=Set(archives.map(\.id))}
                        }
                    }.padding(.trailing,16).padding(.bottom,max(34,bottom))
                        .frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.bottomTrailing).zIndex(5)
                }
            }.onPreferenceChange(AccountHeaderHeightKey.self){archiveHeaderHeight=$0}.ignoresSafeArea(edges:[.top,.bottom])
        }
        .background(pixelBackground.ignoresSafeArea()).toolbar(.hidden,for:.navigationBar)
        .toolbarBackground(.hidden,for:.tabBar)
        .toolbar(.hidden,for:.tabBar)
        .background(PixelDestinationTabBarAnchor(hidden:true).frame(width:0,height:0))
        .onChange(of:archives.count){old,new in
            if old > 0 && new == 0 { finishSelection();dismiss() }
        }
        .onAppear{menu=false;selectionMenu=false;openSwipe=nil;swipeScrollAnchor=nil}
        .onDisappear{model.archiveSelectionVisible=false;menu=false;selectionMenu=false;openSwipe=nil;swipeScrollAnchor=nil}
        .onChange(of:selecting){_,_ in openSwipe=nil}
        .navigationDestination(item:$goTo){id in ChatView(id:id)}
        .pixelBottomSheet(item:$swipeMore){chat in ConversationSwipeMoreSheet(id:chat.id)}
        .pixelBottomSheet(item:$archiveLock){chat in LockChangeSheet(id:chat.id,dismissBeforeAuth:true)}
        .pixelBottomSheet(item:$archiveLists){chat in ContextListsDemo(chat:chat)}
        .confirmationDialog(archiveContextAction+" conversa?",isPresented:$archiveContextConfirm,titleVisibility:.visible){
            Button(archiveContextAction,role:.destructive){if let id=archiveContextTarget{switch archiveContextAction{case "Bloquear","Desbloquear":model.toggleBlock(id);case "Limpar":model.clearConversation(id);case "Apagar":model.deleteConversation(id);default:break}};archiveContextTarget=nil}
            Button("Cancelar",role:.cancel){archiveContextTarget=nil}
        }message:{Text("A alteração é apenas local, dentro do protótipo.")}
        .pixelBottomSheet(isPresented:$preference){
            VStack(spacing:16){
                AccountHeader(title:"Arquivadas",left:nil,action:{}){AccountCircleButton(icon:.close,label:"Fechar"){preference=false}}
                AccountCard(sheet:true){AccountToggle(title:"Manter conversas arquivadas",value:$keep)}.padding(.horizontal,16)
                AccountNote(text:"Preferência local. Não há sincronização de mensagens.")
                Spacer()
            }.padding(.top,10).background(accountSheetBackground).presentationDetents([.height(240),.large]).pixelBottomSheetLayout([.height(240),.large]).presentationCornerRadius(38)
        }
        .confirmationDialog("Limpar conversas selecionadas?",isPresented:$clearConfirm,titleVisibility:.visible) {
            Button("Limpar",role:.destructive){for id in selected{model.clearConversation(id)};finishSelection()}
            Button("Cancelar",role:.cancel){}
        } message:{Text("Somente as mensagens locais de demonstração serão removidas.")}
    }

    private func startSelection() {
        withAnimation(reduceMotion ? nil:.snappy(duration:0.25)){
            menu=false; selected.removeAll(); selecting=true; model.archiveSelectionVisible=true
        }
    }
    private func finishSelection() {
        withAnimation(reduceMotion ? nil:.snappy(duration:0.25)){
            selectionMenu=false; selected.removeAll(); selecting=false; model.archiveSelectionVisible=false
        }
    }
    private func archiveMenuRow(_ text:String,icon:String,action:@escaping()->Void)->some View {
        Button(action:action) {
            HStack(spacing:16){
                Image(systemName:icon).font(.system(size:20)).frame(width:30)
                Text(text).font(.body).multilineTextAlignment(.leading)
                Spacer(minLength:0)
            }.foregroundStyle(pixelInk).padding(.horizontal,22).frame(height:64).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
    private func selectionToolbar(bottom:CGFloat)->some View {
        VStack {
            Spacer(minLength:0)
            HStack {
                archivePill("Desarquivar",enabled:!active.isEmpty){
                    for id in selected { model.toggleArchive(id) };finishSelection()
                }
                Spacer(minLength:8)
                if active.isEmpty {
                    Color.clear.frame(width:48,height:48).accessibilityHidden(true)
                } else {
                    let unread = active.contains { $0.unread>0 }
                    archivePill(unread ? "Lida":"Não lida",enabled:true){
                        for id in selected { if unread {model.markRead(id)}else{model.markUnread(id)} };finishSelection()
                    }
                    Spacer(minLength:8)
                    archivePill("Limpar",color:Color(red:1,green:0.37,blue:0.45),enabled:true){clearConfirm=true}
                }
            }.padding(.horizontal,16).padding(.bottom,max(34,bottom))
        }
    }
    private func archivePill(_ text:String,color:Color = pixelInk,enabled:Bool,action:@escaping()->Void)->some View {
        Button(action:action){Text(text).font(.system(size:17,weight:.medium)).foregroundStyle(enabled ? color : pixelMuted.opacity(0.28))
            .padding(.horizontal,17).frame(height:48).pixelGlass(Capsule(),interactive:enabled)}
            .buttonStyle(.plain).disabled(!enabled)
    }
}
