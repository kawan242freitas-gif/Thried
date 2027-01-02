import SwiftUI
import Combine
import UIKit
import PhotosUI
import Photos
import AVFoundation
import UniformTypeIdentifiers

struct UpdateStory: Identifiable, Hashable, Codable {
    var id: Int
    var name: String
    var time: String
    var symbol: String
    var color: Int
    var channel = false
    var archived = false
    var caption = ""
    var frames = 1
    var isText = false
    var mediaIndices: [Int] = []
    var photoJPEG: Data? = nil
    var createdAt: Date? = nil
    var videoMedia:PixelVideoMedia?=nil
    // Optional so previously saved statuses still decode. Stable UUID, not a name.
    var contactID:UUID?=nil
    static let lifetime:TimeInterval=24*60*60
    var isOwn:Bool{id<=0 && !channel && !archived}
    var expiresAt:Date?{
        guard !archived else{return nil}
        return createdAt?.addingTimeInterval(Self.lifetime)
    }
    func isActive(at now:Date=Date())->Bool{
        if archived{return true}
        if let expiresAt{return now<expiresAt}
        // Undated channel/demo fixtures are not published statuses; a
        // personal saved status must always carry its publication date.
        return !isOwn
    }
}
private let demoStories = [
    UpdateStory(id: 3, name: "Marina", time: "09:44", symbol: "sun.horizon", color: 2, caption: "💜"),
    UpdateStory(id: 1, name: "Clube Criativo", time: "15:00", symbol: "sparkles", color: 0, channel: true, caption: "Ideias para o seu dia", frames: 6),
    UpdateStory(id: 2, name: "Mundo das Artes", time: "14:52", symbol: "paintpalette", color: 1, channel: true, caption: "Inspiração da semana", frames: 3),
    UpdateStory(id: 4, name: "Rafael", time: "08:30", symbol: "mountain.2", color: 3, caption: "Um novo dia")
]
// Shared inbox state is available before the Updates tab is ever opened.
struct PixelStatusInbox:Codable {
    var stories=demoStories.filter{!$0.channel}
    var viewed:[Int:Set<Int>]=[:]
    var liked:[Int:Set<Int>]?=nil
    var nextID=1000
    var unreadCount:Int {
        stories.filter{!$0.channel && !$0.isOwn && $0.isActive()}.reduce(0){total,story in
            total+max(0,story.frames-(viewed[story.id]?.filter{(0..<story.frames).contains($0)}.count ?? 0))
        }
    }
    mutating func markViewed(_ id:Int,segment:Int)->Bool{
        guard let story=stories.first(where:{$0.id==id && $0.isActive()}), (0..<story.frames).contains(segment) else{return false}
        return viewed[id,default:[]].insert(segment).inserted
    }
    mutating func addDemo(contact:Conversation?=nil){
        pruneExpired()
        let id=nextID
        nextID += 1
        stories.insert(UpdateStory(id:id,name:contact?.title ?? "Status de teste",
            time:"Agora",symbol:"sparkles",color:contact?.color ?? 2,
            caption:"Novo status de demonstração",createdAt:Date(),contactID:contact?.id),at:0)
    }
    func activeStories(for contactID:UUID,now:Date=Date())->[UpdateStory]{
        stories.filter{story in
            story.contactID==contactID && !story.isOwn && !story.channel && !story.archived && story.isActive(at:now)
        }
    }
    @discardableResult mutating func pruneExpired(now:Date=Date())->Bool {
        var changed=false
        // Stamp legacy undated contact demo fixtures only once. A saved
        // publication keeps its original timestamp across restarts.
        for index in stories.indices where !stories[index].channel && !stories[index].archived && stories[index].createdAt==nil{
            stories[index].createdAt=now;changed=true
        }
        let expired=Set(stories.filter{!$0.isActive(at:now)}.map(\.id))
        if !expired.isEmpty{
            stories.removeAll{expired.contains($0.id)}
            for id in expired{viewed.removeValue(forKey:id);liked?.removeValue(forKey:id)}
            changed=true
        }
        return changed
    }
}
private let demoMedia = ["sunset.fill","cup.and.saucer.fill","mountain.2.fill","leaf.fill","water.waves","sparkles","moon.stars.fill","fork.knife","gift.fill","camera.fill","cloud.sun.fill","flower.fill","tram.fill","book.fill","music.note"]
private let storyColors: [Color] = [Color(red:0.18,green:0.34,blue:0.48),Color(red:0.55,green:0.27,blue:0.37),Color(red:0.32,green:0.47,blue:0.40),Color(red:0.70,green:0.42,blue:0.19),.indigo,.teal,.purple,.brown,.pink]
// Stable, explicit sRGB values: choose foreground from relative luminance rather
// than assuming all status colours have enough contrast with white.
private struct StatusPaletteEntry {
    let red: Double
    let green: Double
    let blue: Double
    var color: Color { Color(red: red, green: green, blue: blue) }
    private func linear(_ c: Double) -> Double {
        c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
    }
    var textColor: Color {
        let luminance = 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
        return luminance > 0.179 ? .black : .white
    }
}
private let statusPalette: [StatusPaletteEntry] = [
    .init(red:0.20,green:0.68,blue:0.90), .init(red:0.00,green:0.48,blue:1.00),
    .init(red:0.35,green:0.34,blue:0.84), .init(red:0.00,green:0.78,blue:0.75),
    .init(red:0.20,green:0.78,blue:0.35), .init(red:0.57,green:0.67,blue:0.26),
    .init(red:1.00,green:0.80,blue:0.00), .init(red:1.00,green:0.58,blue:0.00),
    .init(red:1.00,green:0.23,blue:0.19), .init(red:1.00,green:0.18,blue:0.33),
    .init(red:0.69,green:0.32,blue:0.87), .init(red:0.56,green:0.56,blue:0.58),
    .init(red:0.64,green:0.52,blue:0.37)
]
private let statusTextColors = statusPalette.map(\.color)
private func statusForeground(_ index: Int) -> Color {
    statusPalette[index % statusPalette.count].textColor
}

private struct OwnStatusAvatar: View {
    @EnvironmentObject private var model: PixelStore
    @AppStorage("pixel.demo.avatar") private var avatarIndex = 0
    var size: CGFloat
    var body: some View {
        Avatar(initials: pixelProfileInitials(model.profile.name),
               color: avatarIndex % 5, size: size, photoJPEG:model.profile.photoJPEG)
    }
}

private struct StoryAvatar: View {
    @EnvironmentObject private var model:PixelStore
    let story: UpdateStory
    let size: CGFloat
    var body: some View {
        if story.isOwn || story.archived {
            OwnStatusAvatar(size: size)
        } else if let id=story.contactID,let contact=model.chat(id) {
            Avatar(initials:contact.initials,color:contact.color,size:size,photoJPEG:contact.groupPreferences?.photoJPEG)
        } else {
            Avatar(initials: String(story.name.prefix(2)).uppercased(),
                   color: story.color, size: size)
        }
    }
}
private struct DemoTile: View {
    var index: Int
    var symbol: String? = nil
    var body: some View {
        GeometryReader { g in
            let c = storyColors[index % storyColors.count]
            ZStack {
                LinearGradient(colors:[c,c.opacity(0.65),Color.black.opacity(0.6)],startPoint:.topLeading,endPoint:.bottomTrailing)
                Circle().fill(pixelInk.opacity(0.13)).frame(width:g.size.width*0.8).offset(x:g.size.width*0.32,y:-g.size.height*0.22)
                Image(systemName:symbol ?? demoMedia[index % demoMedia.count]).font(.system(size:max(18,min(g.size.width,g.size.height)*0.35),weight:.light)).foregroundStyle(pixelInk.opacity(0.8))
            }.clipped()
        }.accessibilityHidden(true)
    }
}
private struct UpdateChannel:Identifiable,Hashable,Codable {
    var id: Int; var name: String; var detail: String; var time: String; var unread: String; var symbol: String; var color: Int;var photoJPEG:Data?=nil
}
private let initialChannels = [
    UpdateChannel(id:1,name:"Clube Criativo ✨",detail:"Figurinha",time:"15:00",unread:"147",symbol:"sparkles",color:0),
    UpdateChannel(id:2,name:"Mundo das Artes 🎨",detail:"Figurinha",time:"14:52",unread:"999+",symbol:"paintpalette",color:1),
    UpdateChannel(id:3,name:"Pixel",detail:"Novidades e dicas do Pixel",time:"quinta-feira",unread:"11",symbol:"bubble.left.and.bubble.right.fill",color:2),
    UpdateChannel(id:4,name:"Vida em movimento",detail:"Este canal é uma demonstração",time:"17/12/2026",unread:"6",symbol:"figure.walk",color:3),
    UpdateChannel(id:5,name:"Ideias de design 🔥",detail:"Inspiração para seu dia",time:"ontem",unread:"",symbol:"lightbulb",color:4)
]
private enum UpdateRoute: Hashable { case privacy, archive, channel(Int) }
private enum UpdateModal: String,Identifiable {
    case gallery, camera, text, createChannel
    var id: String { rawValue }
}

// Observe only the vertical Updates scroll view. Native scroll geometry
// is not affected by the nested horizontal status carousel's preferences.
private struct UpdatesScrollOffsetKey:PreferenceKey {
    static var defaultValue:CGFloat?=nil
    static func reduce(value:inout CGFloat?,nextValue:()->CGFloat?){
        if let next=nextValue(){value=next}
    }
}
private struct UpdatesScrollTracking:ViewModifier {
    @Binding var offset:CGFloat
    @ViewBuilder func body(content:Content)->some View {
        if #available(iOS 18.0,*) {
            content.onScrollGeometryChange(for:CGFloat.self){geometry in
                max(0,geometry.contentOffset.y+geometry.contentInsets.top)
            }action:{_,value in offset=value}
        }else{
            content.onPreferenceChange(UpdatesScrollOffsetKey.self){value in
                if let value{offset=max(0,value)}
            }
        }
    }
}

struct UpdatesView: View {
    @EnvironmentObject private var model:PixelStore
    @EnvironmentObject private var floatingStatus:PixelStatusFloatingController
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.pixelAccent) private var pixelGreen
    
    @FocusState private var rootSearchFocused:Bool
    @State private var search = ""
    @State private var showSearch=true
    @State private var offset:CGFloat = 0
    @State private var showMenu=false
    @State private var selecting=false
    @State private var selected=Set<Int>()
    @State private var channels=initialChannels
    @AppStorage("pixel.channels.local.v1") private var savedChannels=Data()
    @AppStorage("pixel.status.hideChannels") private var hideChannelStatuses=false
    @State private var stories=demoStories
    
    @Environment(\.scenePhase) private var scenePhase
    @State private var viewedStorySegments: [Int: Set<Int>] = [:]
    @State private var modal:UpdateModal?
    @State private var viewer:UpdateStory?
    @State private var viewerSequence:[UpdateStory]=[]
    @State private var likedStorySegments:[Int:Set<Int>]=[:]
    @State private var route:UpdateRoute?
    @StateObject private var tabBarIntent=PixelTabBarIntent()
    @State private var rootReturning=false
    private var rootBarBlocked:Bool{selecting || rootSearchFocused || !search.isEmpty || viewer != nil || modal != nil}
    private var searchTravel:CGFloat {showSearch ? PixelSearchCollapseGeometry.travel : 0}
    private var collapse:CGFloat {min(1,max(0,(offset-searchTravel)/54))}
    private var titleLift:CGFloat {min(max(0,offset),searchTravel)}
    private var filtered:[UpdateChannel] {channels.filter{search.isEmpty || $0.name.localizedCaseInsensitiveContains(search)}}
    var body: some View {
        GeometryReader { geo in
            let top=geo.safeAreaInsets.top
            ZStack(alignment:.top) {
                pixelBackground.ignoresSafeArea()
                ScrollView {
                    VStack(alignment:.leading,spacing:0) {
                        Color.clear.frame(height:top+44).background {
                            GeometryReader{g in Color.clear.preference(key:UpdatesScrollOffsetKey.self,value:-g.frame(in:.named("updates-vertical")).minY)}
                        }
                        // The large title lives in the scrolling content. It stays
                        // aligned while search disappears, then moves away with the list.
                        // It cannot remain floating over status cards even if offset stalls.
                        Text("Atualizações").font(.system(size:34,weight:.bold))
                            .frame(maxWidth:.infinity,alignment:.leading)
                            .padding(.horizontal,16)
                            .frame(height:62,alignment:.center)
                            .background(pixelBackground)
                            .opacity(selecting ? 0 : 1-collapse)
                            .offset(y:titleLift)
                            .zIndex(1)
                            .accessibilityAddTraits(.isHeader)
                            .accessibilityHidden(selecting || collapse>=0.5)
                            .allowsHitTesting(false)
                        if showSearch {
                            PixelSearchField(text:$search,placeholder:"Pesquisar",scrollOffset:offset).focused($rootSearchFocused).padding(.horizontal,16)
                        }
                        HStack { Text("Status").font(.title2.bold()); Spacer(); PixelRoundButton(icon:"camera.badge.ellipsis",size:40,glyph:16,label:"Câmera"){modal = .camera}; PixelRoundButton(icon:"pencil",size:40,glyph:16,label:"Criar status de texto"){modal = .text} }.padding(.horizontal,16).padding(.bottom,6).disabled(selecting)
                        ScrollView(.horizontal) { HStack(spacing:8) {
                            ownStatusCard
                            ForEach(orderedStories.filter{!$0.isOwn}) { story in
                                Button{openStory(story)}label:{storyCard(story)}
                                    .buttonStyle(.plain).accessibilityLabel(story.name).accessibilityValue(isStorySeen(story) ? "Visto" : "Novo status")
                            }
                        }.padding(.horizontal,16) }.scrollIndicators(.hidden).disabled(selecting)
                        Text("Canais").font(.title2.bold()).padding(.horizontal,16).padding(.top,30).padding(.bottom,10)
                        ForEach(filtered) { channel in
                            Button { if selecting { if selected.contains(channel.id){selected.remove(channel.id)}else{selected.insert(channel.id)} } else { openChannel(channel.id) } } label: { channelRow(channel) }.buttonStyle(.plain)
                        }
                        Button{modal = .createChannel}label:{Label("Criar canal",systemImage:"plus").font(.system(size:16,weight:.semibold)).foregroundStyle(pixelGreen).padding(16)}.buttonStyle(.plain).disabled(selecting)
                        Spacer(minLength:!selecting && (rootSearchFocused || !search.isEmpty) ? 32 : 110)
                    }.frame(minHeight:geo.size.height+top+100,alignment:.top)
                }.coordinateSpace(name:"updates-vertical")
                    .scrollIndicators(.hidden)
                    .modifier(UpdatesScrollTracking(offset:$offset))
                    .modifier(PixelSearchSnapScroll(enabled:showSearch && !selecting))
                // Only the compact bar is fixed. Its blur is one surface from
                // the status bar to the navigation row, never the large title.
                HStack {
                    if selecting {
                        PixelRoundButton(icon:"checkmark",color:pixelAccentActionIconInk,tint:pixelGreen,label:"Concluir seleção"){selecting=false;selected.removeAll()}
                    }else{
                        Color.clear.frame(width:44,height:44).accessibilityHidden(true)
                    }
                    Spacer()
                }.overlay {
                    Text(selecting ? "\(selected.count) selecionados":"Atualizações")
                        .font(.headline)
                        .opacity(selecting ? 1 : collapse)
                        .accessibilityHidden(!selecting && collapse<0.5)
                }
                .padding(.horizontal,16)
                .frame(height:44)
                .padding(.top,top)
                .padding(.bottom,4)
                .background{
                    PixelHeaderBackdropSurface(progress:selecting ? 1:Double(collapse),base:pixelBackground)
                }
                .allowsHitTesting(selecting)
                .zIndex(2)
                if selecting { VStack { Spacer();HStack{Text("\(selected.count) selecionados").padding(12).pixelGlass(Capsule());Spacer();Color.clear.frame(width:44,height:44).accessibilityHidden(true)}.padding(16) }.allowsHitTesting(false) }
                if showMenu { Color.black.opacity(0.002).ignoresSafeArea().onTapGesture{showMenu=false}.zIndex(4) }
                if selecting {
                    PixelGlassMorphMenu(expanded:$showMenu,menuWidth:252,menuHeight:116,anchor:.bottomTrailing,label:"Ações selecionadas") {
                        VStack(spacing:0) {
                            UpdateMenuRow("Marcar como lidos","checkmark.circle"){channels=channels.map{c in var copy=c;if selected.contains(c.id){copy.unread=""};return copy};selected.removeAll();selecting=false;showMenu=false}
                            UpdateMenuRow("Deixar de seguir","rectangle.portrait.and.arrow.right",destructive:true){stories.removeAll{story in story.channel && selected.contains(story.id)};channels.removeAll{selected.contains($0.id)};selected.removeAll();selecting=false;showMenu=false}
                        }.padding(.vertical,6)
                    }.padding(.bottom,16).padding(.trailing,16).frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.bottomTrailing).zIndex(5)
                } else {
                    PixelGlassMorphMenu(expanded:$showMenu,menuWidth:252,menuHeight:min(382,max(120,geo.size.height-top-8))) {
                        ScrollView {
                            VStack(spacing:0) {
                                UpdateMenuRow(showSearch ? "Ocultar pesquisa":"Pesquisar canais","magnifyingglass"){showSearch.toggle();if !showSearch{search=""};showMenu=false}
                                UpdateMenuRow("Selecionar canais","checkmark.circle"){selecting=true;showMenu=false}
                                UpdateMenuRow(hideChannelStatuses ? "Mostrar canais":"Ocultar canais",hideChannelStatuses ? "eye":"eye.slash"){
                                    hideChannelStatuses.toggle();showMenu=false
                                }.accessibilityHint(hideChannelStatuses ? "Volta a mostrar os status de canais":"Oculta os status de canais sem deixar de segui-los")
                                UpdateMenuRow("Criar canal","plus.app"){modal = .createChannel;showMenu=false}
                                UpdateMenuRow("Privacidade\ndo Status","lock"){route = .privacy;showMenu=false}
                                UpdateMenuRow("Status arquivados","clock.arrow.circlepath"){route = .archive;showMenu=false}
                                UpdateMenuRow("Simular novo status","sparkles"){model.simulateIncomingStatus();showMenu=false}
                            }.padding(.vertical,6)
                        }.scrollIndicators(.hidden).scrollBounceBehavior(.basedOnSize)
                    }.padding(.top,top).padding(.leading,16).frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.topLeading).zIndex(5)
                }
            }.ignoresSafeArea(edges:.top)
        }.toolbar(.hidden,for:.navigationBar)
        .background(PixelAccountTabBarAnchor(intent:tabBarIntent,rootVisible:!rootBarBlocked && route==nil,allowReturn:!rootBarBlocked,returning:$rootReturning).frame(width:0,height:0))
        .toolbar(rootBarBlocked || (route != nil && !rootReturning) ? .hidden:.visible,for:.tabBar)
        .navigationDestination(item:$route){r in
            switch r{
            case .privacy: PrivacyAudienceView(field:.status)
            case .archive: StatusArchiveDemo(onPublish:publish)
            case .channel(let id): if let c=channels.first(where:{$0.id==id}){ChannelDemo(channel:c,story:stories.first{$0.channel && $0.id==id},onStatus:openStory)}
            }
        }
        .fullScreenCover(item:$viewer){s in
            StatusViewerDemo(initialStory:s, sequence:viewerSequence,
                onClose:{viewer=nil},onHide:{id in hideStory(id)},onPublish:publish,
                onChannel:{id in viewer=nil;DispatchQueue.main.asyncAfter(deadline:.now()+0.3){openChannel(id)}},
                onViewSegment:{id,segment in if model.statusInbox.stories.contains(where:{$0.id==id}){model.markStatusViewed(id,segment:segment)}else{_ = viewedStorySegments[id, default: []].insert(segment)}},
                isLiked:{id,segment in
                    model.statusInbox.stories.contains(where:{$0.id==id}) ? model.isIncomingStatusLiked(id,segment:segment):likedStorySegments[id]?.contains(segment) == true
                },
                onToggleLike:{id,segment in
                    if model.statusInbox.stories.contains(where:{$0.id==id}){model.toggleIncomingStatusLike(id,segment:segment)}
                    else if likedStorySegments[id]?.contains(segment) == true {likedStorySegments[id]?.remove(segment)}
                    else {_ = likedStorySegments[id,default:[]].insert(segment)}
                })
        }
        .fullScreenCover(item:$modal){m in
            switch m{
            case .gallery: StatusGalleryDemo(onPublish:publish)
            case .camera: StatusCameraFlow(onPublish:publish)
            case .text: StatusComposerDemo(initialMode:"TEXTO",onPublish:publish)
            case .createChannel: ChannelCreationDemo {name,description,icon,photo in
                let id=(channels.map(\.id).max() ?? 0)+1
                channels.insert(UpdateChannel(id:id,name:name,detail:description,time:"agora",unread:"",symbol:icon,color:id,photoJPEG:photo),at:0)
            }
            }
        }
         .onAppear{model.pruneStatuses();if let saved=try? JSONDecoder().decode([UpdateChannel].self,from:savedChannels){channels=saved}}
        .onChange(of:channels){_,value in if let data=try? JSONEncoder().encode(value){savedChannels=data}}
        .onChange(of:scenePhase){_,active in if active == .active{model.pruneStatuses()}}
    }
    private func publish(_ story:UpdateStory){
        model.publishOwnStatus(story)
    }
    private func hideStory(_ id:Int) {
        if model.statusInbox.stories.contains(where:{$0.id==id}){model.hideIncomingStatus(id)}
        if id<=0{model.removeOwnStatus(id)}
        stories.removeAll{$0.id==id}
        viewedStorySegments.removeValue(forKey:id);likedStorySegments.removeValue(forKey:id)
    }
    private var orderedStories:[UpdateStory] {
        let own=model.ownStatuses.filter{$0.isActive()}
        let others=(model.statusInbox.stories + stories.filter{$0.channel})
            .filter{!$0.archived && $0.isActive() && (!hideChannelStatuses || !$0.channel)}
        return own + others.filter{!isStorySeen($0)} + others.filter{isStorySeen($0)}
    }
    private func openStory(_ story: UpdateStory) {
        guard story.isActive() else{model.pruneStatuses();return}
        // Start with the earliest still active own status, preserving each
        // independently posted item until its own publication deadline.
        if story.channel{
            // Channels keep their native full-screen route and menus.
            viewerSequence=hideChannelStatuses ? [story]:orderedStories.filter{!$0.isOwn}
            viewer=story
        }else if story.isOwn{
            let active=model.ownStatuses.filter{$0.isActive()}
            guard let first=active.first else{return}
            floatingStatus.open(first,sequence:active,reduceMotion:reduceMotion)
        }else{
            let active=orderedStories.filter{!$0.channel && !$0.archived && !$0.isOwn}
            floatingStatus.open(story,sequence:active,reduceMotion:reduceMotion)
        }
    }
    private func isStorySeen(_ story: UpdateStory) -> Bool {
        (model.statusInbox.stories.contains(where:{$0.id==story.id}) ? (model.statusInbox.viewed[story.id]?.count ?? 0) : (viewedStorySegments[story.id]?.count ?? 0)) >= story.frames
    }
    private func openChannel(_ id: Int) {
        guard let index = channels.firstIndex(where:{$0.id==id}) else { return }
        channels[index].unread = ""
        route = .channel(id)
    }
    @ViewBuilder private var ownStatusCard:some View{
        if let own=model.ownStatuses.last(where:{$0.isActive()}){
            ZStack(alignment:.topLeading){
                Button{openStory(own)}label:{publishedOwnStatusArtwork(own)}
                    .buttonStyle(.plain)
                    .accessibilityLabel("Meu status").accessibilityValue("Publicado")
                // The + is a separate 44pt target on the avatar's lower-right
                // edge, never on the upper-right corner of the media card.
                Button{modal = .gallery}label:{
                    Circle().fill(pixelGreen)
                        .frame(width:21,height:21)
                        .overlay{PixelControlGlyph(name:"plus",size:13,color:pixelAccentActionIconInk)}
                        .padding(1.5)
                        .background(Color.black.opacity(0.90),in:Circle())
                        .frame(width:44,height:44)
                        .contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityLabel("Adicionar outro status")
                    .offset(x:24,y:23)
            }.frame(width:102,height:181)
        }else{
            Button{modal = .gallery}label:{addCard}.buttonStyle(.plain).accessibilityLabel("Adicionar status")
        }
    }

    private func publishedOwnStatusArtwork(_ story:UpdateStory)->some View{
        ZStack(alignment:.topLeading){
            storyCardMedia(story)
            // The bottom title is always white, even on a light text status.
            // Media keeps its original orientation and fills the rounded card.
            LinearGradient(stops:[.init(color:.black.opacity(0.17),location:0),
                                  .init(color:.clear,location:0.48),
                                  .init(color:.black.opacity(0.68),location:1)],
                           startPoint:.top,endPoint:.bottom)
                .allowsHitTesting(false)
            VStack(alignment:.leading,spacing:0){
                ZStack{
                    Circle().fill(.black.opacity(0.65))
                    OwnStatusAvatar(size:46)
                    Circle().strokeBorder(.white.opacity(0.80),lineWidth:2)
                }.frame(width:52,height:52).accessibilityHidden(true)
                .padding(.leading,6).padding(.top,6)
                Spacer(minLength:0)
                Text("Meu status").font(.system(size:13,weight:.semibold))
                    .foregroundStyle(.white).lineLimit(1)
                    .padding(.horizontal,9).padding(.bottom,9)
            }.frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.topLeading)
        }.frame(width:102,height:181)
            .clipShape(RoundedRectangle(cornerRadius:15,style:.continuous))
            .contentShape(RoundedRectangle(cornerRadius:15,style:.continuous))
    }
    private var addCard:some View {
        VStack {
            ZStack(alignment:.bottomTrailing){
                OwnStatusAvatar(size:58)
                Circle().fill(pixelGreen)
                    .frame(width:18,height:18)
                    .overlay { Image(systemName:"plus").font(.system(size:10,weight:.bold)).foregroundStyle(pixelAccentActionIconInk) }
                    .overlay { Circle().strokeBorder(pixelSurface(0.14),lineWidth:1.5) }
                    .offset(x:1,y:1)
                    .accessibilityHidden(true)
            }.padding(.top,16)
            Spacer()
            Text("Adicionar\nstatus").font(.system(size:13,weight:.medium)).multilineTextAlignment(.center).padding(.bottom,14)
        }.frame(width:102,height:181).background(pixelSurface(0.14),in:RoundedRectangle(cornerRadius:13))
    }
    @ViewBuilder private func storyCardMedia(_ s:UpdateStory)->some View{
        if s.isText {
            ZStack{
                statusTextColors[s.color % statusTextColors.count]
                Text(s.caption)
                    .font(.caption)
                    .foregroundStyle(statusForeground(s.color))
                    .multilineTextAlignment(.center)
                    .lineLimit(4)
                    .padding(.horizontal,8)
                    .frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.center)
            }
        }else if let data=s.photoJPEG ?? s.videoMedia?.thumbnail,let image=UIImage(data:data){
            Image(uiImage:image).resizable().scaledToFill()
                .frame(width:102,height:181).clipped()
        }else{
            DemoTile(index:s.color,symbol:s.symbol)
        }
    }
    private func storyCard(_ s: UpdateStory) -> some View {
        ZStack(alignment: .topLeading) {
            storyCardMedia(s)
            if !s.isText {
                LinearGradient(colors:[.black.opacity(0.12),.clear,.black.opacity(0.70)],startPoint:.top,endPoint:.bottom)
                    .allowsHitTesting(false)
            }
            VStack(alignment: .leading) {
                StoryAvatar(story: s, size: 46)
                    .overlay {
                        if !s.isOwn {
                            Circle().strokeBorder(isStorySeen(s) ? Color.gray : pixelGreen, lineWidth: 2)
                        }
                    }
                Spacer()
                Text(s.name)
                    .font(.system(size:13,weight:.semibold))
                    .foregroundStyle(s.isText ? statusForeground(s.color) : .white)
                    .lineLimit(2)
            }.padding(9)
        }.frame(width:102,height:181).clipShape(RoundedRectangle(cornerRadius:13))
    }
    private func channelRow(_ c:UpdateChannel)->some View{
        HStack(spacing:12){
            if selecting {Image(systemName:selected.contains(c.id) ? "checkmark.circle.fill":"circle").foregroundStyle(selected.contains(c.id) ? pixelGreen:pixelMuted).font(.title3)}
            ChannelPhotoTile(channel:c).frame(width:56,height:56).clipShape(Circle()).overlay{Circle().strokeBorder(c.unread.isEmpty ? Color.clear:pixelGreen,lineWidth:2)}
            VStack(alignment:.leading,spacing:5){Text(c.name).font(.system(size:17,weight:.semibold)).lineLimit(1);Text(c.detail).font(.system(size:14)).foregroundStyle(pixelMuted).lineLimit(1)}
            Spacer(minLength:0)
            VStack(alignment:.trailing,spacing:4){Text(c.time).font(.system(size:12)).foregroundStyle(c.unread.isEmpty ? pixelMuted:pixelGreen);if !c.unread.isEmpty{Text(c.unread).font(.system(size:11,weight:.semibold)).foregroundStyle(.black).padding(.horizontal,5).frame(minHeight:17).background(pixelGreen,in:Capsule())}}
        }.padding(.horizontal,16).frame(height:72).background(selecting && selected.contains(c.id) ? pixelCard : .clear).contentShape(Rectangle())
    }
}

private struct UpdateMenuRow: View {
    var title:String;var icon:String;var destructive:Bool;var action:()->Void
    init(_ title:String,_ icon:String,destructive:Bool=false,action:@escaping()->Void){self.title=title;self.icon=icon;self.destructive=destructive;self.action=action}
    var body:some View {Button(action:action){HStack(spacing:14){Image(systemName:icon).font(.system(size:19,weight:.medium)).frame(width:30);Text(title).font(.system(size:17)).multilineTextAlignment(.leading);Spacer(minLength:0)}.foregroundStyle(destructive ? Color(red:1,green:0.43,blue:0.45):pixelInk).padding(.horizontal,18).padding(.vertical,13).frame(minHeight:43)}.buttonStyle(.plain)}
}

private enum PixelStatusSwipeAxis:Equatable {case horizontal,vertical}
private struct PixelStatusCubeTarget:Equatable{
    let story:UpdateStory
    let segment:Int
    let forward:Bool
}
struct StatusViewerDemo: View {
    let initialStory:UpdateStory
    var initialSegment:Int=0
    var sequence:[UpdateStory] = []
    var onClose:()->Void
    var onHide:(Int)->Void
    var onPublish:(UpdateStory)->Void
    var onChannel:((Int)->Void)?=nil
    var onViewSegment: (Int,Int)->Void = {_,_ in}
    var isLiked: (Int,Int)->Bool = {_,_ in false}
    var onToggleLike: (Int,Int)->Void = {_,_ in}
    // The root host owns one viewer identity and a stable window geometry.
    // Pausing while compact never changes the segment or the player instance.
    var managedViewport:PixelStatusViewportGeometry?=nil
    var floatingPaused=false
    var floatingChromeHidden=false
    var onMinimize:(()->Void)?=nil
    var onDisplayedStory:(Int)->Void={_ in}
    @Environment(\.pixelAccent) private var accent
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var replyFocused:Bool
    @State private var currentStory:UpdateStory?
    @State private var segment=0
    @State private var statusPhoto:UIImage?
    @State private var progress=0.0
    @State private var menu=false
    @State private var reply=""
    @State private var replyExpanded=false
    @State private var replyFocusToken=UUID()
    @State private var replyChromeTransitioning=false
    @State private var statusViewport:PixelStatusViewportGeometry?
    @State private var replyCollapsedAt=Date.distantPast
    @State private var loadedOnce=false
    @State private var replyStickerMode=false
    @StateObject private var replyStickers=PixelStickerLibrary()
    @State private var replyPhotoPicker=false
    @State private var replyPhotoItem:PhotosPickerItem?
    @State private var replyCamera=false
    @State private var replyVoice=false
    @State private var replyLoading=false
    @State private var replyImportTask:Task<Void,Never>?
    @State private var replyAttachment:StatusReplyAttachment?
    private enum StatusReplyAttachment {
        case photo(Data), voice(Data,Int)
        var label:String {
            switch self {
            case .photo: return "Foto"
            case .voice(_,let seconds): return "Áudio de \(seconds)s"
            }
        }
    }
    @State private var following=true
    @State private var notice=""
    @State private var pressStarted:Date?
    @GestureState private var statusTouch=false
    @State private var closing=false
    @State private var forward=true
    @State private var swipeAxis:PixelStatusSwipeAxis?
    @State private var swipeForward:Bool?
    @State private var cubeTarget:PixelStatusCubeTarget?
    @State private var cubePhoto:UIImage?
    @State private var cubeProgress:CGFloat=0
    @State private var cubeSettling=false
    @State private var cubeToken:UUID?
    @State private var likeStates:[Int:Set<Int>] = [:]
    private var story:UpdateStory {currentStory ?? initialStory}
    private let headerHeight:CGFloat=48
    private var frameCount:Int {max(1,story.frames)}
    private var liked:Bool {likeStates[story.id]?.contains(segment) ?? isLiked(story.id,segment)}
    @State private var statusClockRevision=UUID()
    private struct StatusClockKey:Equatable{let story:Int;let segment:Int;let active:Bool}
    private var canReply:Bool{!story.channel && !story.isOwn && !story.archived}
    private var canAdvance:Bool{
        scenePhase == .active && !floatingPaused && !closing && !menu && pressStarted == nil && !replyExpanded &&
        !replyFocused && !replyChromeTransitioning && reply.isEmpty && replyAttachment == nil && notice.isEmpty && !story.archived && cubeTarget == nil && !cubeSettling
    }
    private var statusClockKey:StatusClockKey{.init(story:story.id,segment:segment,active:canAdvance)}

    var body:some View{
        GeometryReader{geo in
            let p=cubeTarget == nil ? 0:min(1,max(0,cubeProgress))
            let direction:CGFloat=cubeTarget?.forward == false ? -1:1
            ZStack{
                Color.black.ignoresSafeArea()
                if let target=cubeTarget{
                    previewFace(target,geo:geo)
                        .frame(width:geo.size.width,height:geo.size.height)
                        .rotation3DEffect(.degrees(Double(direction*(1-p)*90)),axis:(x:0,y:1,z:0),
                            anchor:direction>0 ? .leading:.trailing,perspective:0.58)
                        .offset(x:direction*geo.size.width*(1-p))
                        .allowsHitTesting(false).accessibilityHidden(true)
                }
                currentFace(geo)
                    .frame(width:geo.size.width,height:geo.size.height)
                    .rotation3DEffect(.degrees(Double(-direction*p*90)),axis:(x:0,y:1,z:0),
                        anchor:direction>0 ? .trailing:.leading,perspective:0.58)
                    .offset(x:-direction*geo.size.width*p)
                    .allowsHitTesting(!cubeSettling)
            }
        }
        .background{
            PixelStatusViewportProbe{value in
                guard managedViewport==nil else{return}
                // A keyboard transition can change the controls' visible
                // height, but never the fixed media viewport.
                var transaction=Transaction(animation:nil)
                transaction.disablesAnimations=true
                withTransaction(transaction){statusViewport=value}
            }
        }
        .preferredColorScheme(managedViewport == nil ? .dark:nil)
        .photosPicker(isPresented:$replyPhotoPicker,selection:$replyPhotoItem,matching:.images)
        .onChange(of:replyPhotoItem){_,item in
            guard let item else{return}
            importReplyPhoto(item)
        }
        .onChange(of:replyPhotoPicker){_,presented in
            if !presented && replyPhotoItem==nil{restoreReplyFocus()}
        }
        .fullScreenCover(isPresented:$replyCamera,onDismiss:restoreReplyFocus){
            PixelCameraCapture { data in
                guard canReply,story.isActive() else{return}
                replyAttachment = .photo(data)
            }
        }
        .pixelBottomSheet(isPresented:$replyVoice,onDismiss:restoreReplyFocus){
            PixelVoiceRecorderSheet { data,seconds in
                guard canReply,story.isActive() else{return}
                replyAttachment = .voice(data,seconds)
            }
        }
        .alert("Demonstração",isPresented:Binding(get:{!notice.isEmpty},set:{if !$0{notice=""}})){Button("OK"){notice=""}}message:{Text(notice)}
        .onAppear{
            guard story.isActive() else{closeViewer();return}
            if !loadedOnce{
                loadedOnce=true
                segment=min(max(0,initialSegment),max(0,frameCount-1))
                loadStory();markViewed()
            }
        }
        .onDisappear{
            resetCube();pressStarted=nil
            if !replyPhotoPicker && !replyCamera && !replyVoice{replyImportTask?.cancel();replyLoading=false}
        }
        .onChange(of:statusTouch){_,active in
            if !active{DispatchQueue.main.async{
                // System-cancelled touches have no onEnded callback.
                if !statusTouch,pressStarted != nil,!cubeSettling{pressStarted=nil;resetCube()}
            }}
        }
        .onChange(of:scenePhase){_,phase in if phase != .active{pressStarted=nil;replyFocusToken=UUID();replyChromeTransitioning=false;replyFocused=false;resetCube()}else if !story.isActive(){closeViewer()}}
        .task(id:statusClockKey){
            guard canAdvance else{return}
            let key=statusClockKey
            var last=ProcessInfo.processInfo.systemUptime
            while !Task.isCancelled && statusClockKey == key{
                do{try await Task.sleep(for:.milliseconds(50),tolerance:.milliseconds(8))}catch{return}
                guard !Task.isCancelled,statusClockKey == key,canAdvance else{return}
                if !story.isActive(){closeViewer();return}
                let now=ProcessInfo.processInfo.systemUptime
                progress=min(1,progress+max(0,now-last)/Double(max(1,story.videoMedia?.duration ?? 8)))
                last=now
                if progress>=1{next();return}
            }
        }
        .task(id:PixelDeadlineKey(deadline:story.expiresAt,active:scenePhase == .active,clockRevision:statusClockRevision)){
            guard scenePhase == .active,let expiry=story.expiresAt else{return}
            while !Task.isCancelled && story.isActive(){
                do{try await Task.sleep(for:.seconds(max(0.01,expiry.timeIntervalSinceNow)),tolerance:.milliseconds(80))}catch{return}
            }
            if !Task.isCancelled && !story.isActive(){closeViewer()}
        }
        .onReceive(NotificationCenter.default.publisher(for:UIApplication.significantTimeChangeNotification)){_ in statusClockRevision=UUID()}
    }
    private func currentFace(_ geo:GeometryProxy)->some View{
        let foreground:Color=story.isText ? statusForeground(story.color):.white
        return ZStack(alignment:.top){
                fixedMediaLayer(for:story,segmentIndex:segment,preview:false,image:statusPhoto,geo:geo)
                    .id("\(story.id)-\(segment)")
                    .transition(reduceMotion ? .identity : .asymmetric(
                        insertion:.opacity.combined(with:.offset(x:forward ? 18 : -18)),removal:.opacity))
                VStack(spacing:0){
                    progressBar(foreground,displayed:story,segmentIndex:segment,fraction:progress)
                    ZStack(alignment:.top){
                        // Taps/swipes are deliberately restricted to the media area.
                        // The header never participates in previous/next gesture recognition.
                        VStack(spacing:0){
                            Color.clear.frame(height:headerHeight).allowsHitTesting(false)
                            Color.clear.contentShape(Rectangle())
                                .frame(maxWidth:.infinity,maxHeight:.infinity)
                                .gesture(DragGesture(minimumDistance:0,coordinateSpace:.global)
                                    .updating($statusTouch){_,active,_ in active=true}
                                    .onChanged{value in statusDragChanged(value,width:geo.size.width)}
                                    .onEnded{value in statusDragEnded(value,width:geo.size.width)})
                                .accessibilityLabel("Visualização de status")
                                .accessibilityAction(named:Text("Avançar")){next()}
                                .accessibilityAction(named:Text("Voltar status")){previous()}
                                .accessibilityAction(named:Text(replyExpanded ? "Recolher resposta":"Responder")){
                                    if replyExpanded{collapseReply()}else if canReply{openReply()}
                                }
                                .accessibilityAction(named:Text("Minimizar status")){
                                    if replyExpanded{collapseReply()}
                                    else if let onMinimize,!story.channel,!story.archived{onMinimize()}
                                }
                        }
                        header(foreground,displayed:story)
                            .opacity(replyExpanded ? 0.58:1).zIndex(2)
                        VStack(spacing:8){
                            Spacer()
                            if story.archived{
                                Button{var copy=story;copy.archived=false;copy.id=0;copy.name="Meu status";onPublish(copy);closeViewer()}label:{
                                    Label("Adicionar ao status",systemImage:"plus.circle").font(.system(size:13,weight:.semibold)).foregroundStyle(.black).padding(8).background(.white,in:Capsule())
                                }.buttonStyle(.plain)
                            }
                            if !story.isText && !story.caption.isEmpty{
                                Text(story.caption).font(.system(size:20,weight:.medium)).multilineTextAlignment(.center)
                                    .foregroundStyle(.white).shadow(color:.black.opacity(0.9),radius:4,y:1)
                                    .padding(.horizontal,16).padding(.bottom,11)
                                    .opacity(replyExpanded ? 0:1)
                                    .accessibilityHidden(replyExpanded)
                            }
                        }.allowsHitTesting(story.archived)
                        if canReply{
                            // Keep the reaction layer independent of the bottom composer.
                            // This ensures that a keyboard resize cannot remount its field.
                            replyPanel
                                .opacity(replyExpanded ? 1:0)
                                .offset(y:replyExpanded || reduceMotion ? 0:16)
                                .allowsHitTesting(replyExpanded)
                                .accessibilityHidden(!replyExpanded)
                                .zIndex(3)
                        }
                    }.frame(maxWidth:.infinity,maxHeight:.infinity).clipped()
                    if canReply {
                        replyComposer(foreground)
                    } else {
                        footer(foreground)
                    }
                }.opacity(floatingChromeHidden ? 0:1)
                if menu && !floatingChromeHidden {
                    Color.black.opacity(0.002).ignoresSafeArea().onTapGesture{menu=false}.zIndex(4)
                }
                if !replyExpanded { PixelGlassMorphMenu(expanded:$menu,size:44,
                    menuWidth:min(282,geo.size.width-24),
                    menuHeight:min(menuContentHeight,max(132,geo.size.height-68)),
                    anchor:.topTrailing,glyph:23,label:"Opções do status",
                    outlineTrigger:true,triggerColor:foreground) {
                    ScrollView { VStack(spacing:0){statusMenuRows}.padding(.vertical,6) }.scrollIndicators(.hidden)
                }.padding(.trailing,4).padding(.top,14)
                    .frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.topTrailing)
                    .opacity(floatingChromeHidden ? 0:1).zIndex(5)
                }
            }
    }
    private func previewFace(_ target:PixelStatusCubeTarget,geo:GeometryProxy)->some View{
        let displayed=target.story
        let foreground:Color=displayed.isText ? statusForeground(displayed.color):.white
        return ZStack(alignment:.top){
            fixedMediaLayer(for:displayed,segmentIndex:target.segment,preview:true,image:cubePhoto,geo:geo)
            VStack(spacing:0){
                progressBar(foreground,displayed:displayed,segmentIndex:target.segment,fraction:0)
                ZStack(alignment:.top){
                    header(foreground,displayed:displayed)
                    VStack{
                        Spacer()
                        if !displayed.isText && !displayed.caption.isEmpty{
                            Text(displayed.caption).font(.system(size:20,weight:.medium)).multilineTextAlignment(.center)
                                .foregroundStyle(.white).shadow(color:.black.opacity(0.9),radius:4,y:1)
                                .padding(.horizontal,16).padding(.bottom,11)
                        }
                    }
                }.frame(maxWidth:.infinity,maxHeight:.infinity).clipped()
                previewFooter(displayed,foreground:foreground)
            }
            Image(systemName:"ellipsis.circle").font(.system(size:23)).foregroundStyle(foreground)
                .frame(width:44,height:44).padding(.trailing,4).padding(.top,14)
                .frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.topTrailing)
        }.allowsHitTesting(false).accessibilityHidden(true)
    }
    private func previewFooter(_ displayed:UpdateStory,foreground:Color)->some View{
        VStack(spacing:5){
            if !displayed.channel && !displayed.isOwn && !displayed.archived{
                Rectangle().fill(foreground.opacity(0.3)).frame(height:1).padding(.horizontal,8)
            }
            HStack(spacing:4){
                if displayed.archived || displayed.isOwn{
                    Spacer();PixelRoundButton(icon:"eye",size:38,glyph:20,label:"Visualizações"){};Spacer()
                }else if displayed.channel{
                    Spacer()
                    PixelRoundButton(icon:"arrow.triangle.2.circlepath",size:38,glyph:20,label:"Recompartilhar"){}
                    PixelRoundButton(icon:"heart",size:39,glyph:23,label:"Curtir status"){}
                }else{
                    HStack(spacing:9){
                        Text("Responder").font(.system(size:15)).foregroundStyle(pixelMuted);Spacer(minLength:0)
                        ForEach(["😍","😂","😮"],id:\.self){e in Text(e).font(.system(size:23)).frame(minHeight:44)}
                    }.padding(.horizontal,12).frame(height:40).background(.ultraThinMaterial,in:Capsule())
                        .overlay{Capsule().strokeBorder(.white.opacity(0.18),lineWidth:0.7)}
                    PixelRoundButton(icon:"heart",size:39,glyph:23,label:"Curtir status"){}
                }
            }.buttonStyle(.plain).padding(.horizontal,12)
        }.padding(.top,4).padding(.bottom,7)
    }

    private func progressBar(_ foreground:Color,displayed:UpdateStory,segmentIndex:Int,fraction:Double)->some View {
        HStack(spacing:3){ForEach(0..<max(1,displayed.frames),id:\.self){i in
            GeometryReader{g in
                Capsule().fill(foreground.opacity(0.35)).overlay(alignment:.leading){
                    Capsule().fill(foreground).frame(width:g.size.width*(i<segmentIndex ? 1:i==segmentIndex ? fraction:0))
                }
            }.frame(height:3)
        }}.padding(.horizontal,8).padding(.top,6).padding(.bottom,3).accessibilityHidden(true)
    }

    private func fixedMediaLayer(for displayed:UpdateStory,segmentIndex:Int,preview:Bool,image:UIImage?,geo:GeometryProxy)->some View{
        let frame=managedViewport?.mediaFrame ?? statusViewport?.mediaFrame ?? CGRect(
            x:-geo.safeAreaInsets.leading,y:-geo.safeAreaInsets.top,
            width:geo.size.width+geo.safeAreaInsets.leading+geo.safeAreaInsets.trailing,
            height:geo.size.height+geo.safeAreaInsets.top+geo.safeAreaInsets.bottom)
        // Overlay rather than ZStack sizing: the keyboard continues to move
        // the response controls, not the independently measured photo/video.
        return Color.clear.frame(width:geo.size.width,height:geo.size.height)
            .overlay(alignment:.topLeading){
                mediaCanvas(for:displayed,segmentIndex:segmentIndex,preview:preview,image:image)
                    .frame(width:frame.width,height:frame.height)
                    .clipped()
                    .offset(x:frame.minX,y:frame.minY)
            }
            .allowsHitTesting(false)
    }

    @ViewBuilder private func mediaCanvas(for displayed:UpdateStory,segmentIndex:Int,preview:Bool,image:UIImage?)->some View {
        GeometryReader{g in
            ZStack{
                if displayed.isText {
                    statusTextColors[displayed.color % statusTextColors.count]
                    Text(displayed.caption).font(.system(size:31,weight:.medium))
                        .foregroundStyle(statusForeground(displayed.color)).multilineTextAlignment(.center)
                        .padding(.horizontal,24).padding(.vertical,58)
                        .frame(maxWidth:.infinity,maxHeight:.infinity)
                } else {
                    Color.black
                    if !preview,let movie=displayed.videoMedia{
                        PixelStatusMovieSurface(media:movie,paused:scenePhase != .active || floatingPaused || closing || menu || pressStarted != nil || cubeTarget != nil || cubeSettling || replyExpanded || replyFocused || replyChromeTransitioning || !reply.isEmpty || replyAttachment != nil || !notice.isEmpty)
                            .id(movie.id).frame(width:g.size.width,height:g.size.height)
                    }else if let image {
                        Image(uiImage:image).resizable().scaledToFill()
                            .frame(width:g.size.width,height:g.size.height).clipped()
                    } else if displayed.mediaIndices.count>1 {
                        VStack(spacing:2){ForEach(displayed.mediaIndices,id:\.self){i in DemoTile(index:i)}}
                    }else{
                        DemoTile(index:displayed.color+segmentIndex,symbol:displayed.symbol)
                    }
                    LinearGradient(colors:[.black.opacity(0.46),.clear,.clear,.black.opacity(0.36)],startPoint:.top,endPoint:.bottom)
                }
                if !preview{
                    Color.black.opacity(replyExpanded ? 0.25:0)
                }
            }.frame(width:g.size.width,height:g.size.height).clipped()
        }.allowsHitTesting(false)
    }

    private func header(_ foreground:Color,displayed:UpdateStory)->some View {
        HStack(spacing:7){
            Button(action:closeViewer){
                Image(systemName:"chevron.left").font(.system(size:20,weight:.medium))
                    .foregroundStyle(foreground).frame(width:44,height:headerHeight).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityLabel("Fechar status").accessibilityIdentifier("status.viewer.close")
            StoryAvatar(story:displayed,size:36)
            VStack(alignment:.leading,spacing:2){
                Text(displayed.name).font(.system(size:15,weight:.semibold)).lineLimit(1)
                Text(displayed.time).font(.system(size:12)).lineLimit(1)
            }.foregroundStyle(foreground)
            Spacer(minLength:4)
            Color.clear.frame(width:44,height:44).accessibilityHidden(true)
        }.padding(.trailing,4).frame(height:headerHeight).contentShape(Rectangle())
    }

    private func footer(_ foreground:Color)->some View {
        VStack(spacing:5){
            HStack(spacing:4){
                if story.archived || story.isOwn{
                    Spacer();PixelRoundButton(icon:"eye",size:38,glyph:20,label:"Visualizações"){notice="Nenhuma visualização real nesta prévia."};Spacer()
                }else if story.channel{
                    Spacer()
                    PixelRoundButton(icon:"arrow.triangle.2.circlepath",size:38,glyph:20,label:"Recompartilhar"){notice="Compartilhamento simulado."}
                    heart
                }
            }.buttonStyle(.plain).padding(.horizontal,12)
        }.padding(.top,4).padding(.bottom,7)
    }

    private let quickReplyEmoji=["😍","😂","😮","😢","🙏","👏","🎉","💯"]
    private var replyPanel:some View{
        GeometryReader{geo in
            // Use the stable window, not the changing keyboard proposal, for
            // reaction cell dimensions. Compact windows use smaller cells.
            let window=managedViewport?.windowSize ?? statusViewport?.windowSize ?? UIScreen.main.bounds.size
            let tile=max(34,min(62,(window.height-470)/3))
            let gridGap=max(4,min(16,(window.height-510)/9))
            VStack(spacing:6){
                Text("Toque para enviar").font(.system(size:14,weight:.medium)).foregroundStyle(.white)
                    .padding(.top,headerHeight+5)
                HStack(spacing:2){
                    replyModeButton(stickers:false,icon:"face.smiling",label:"Emojis")
                    replyModeButton(stickers:true,icon:"face.smiling.inverse",label:"Figurinhas",stickerIcon:true)
                }.padding(3).background(.ultraThinMaterial,in:Capsule())
                    .overlay{Capsule().strokeBorder(.white.opacity(0.16),lineWidth:0.7)}
                if replyStickerMode{
                    let assets=Array(replyStickers.assets.prefix(6))
                    if assets.isEmpty{
                        Text("Nenhuma figurinha salva").font(.footnote).foregroundStyle(.white.opacity(0.9))
                            .frame(maxWidth:.infinity,minHeight:tile)
                    }else{
                        LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:8),count:3),spacing:gridGap){
                            ForEach(assets){asset in
                                Button{
                                    guard canReply,story.isActive() else{return}
                                    finishReply("Figurinha enviada na demonstração.")
                                }label:{
                                    PixelStickerImage(data:replyStickers.image(asset))
                                        .frame(width:tile,height:tile)
                                        .clipped()
                                }.buttonStyle(.plain).accessibilityLabel("Enviar figurinha")
                            }
                        }.padding(.horizontal,36)
                    }
                }else{
                    LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:8),count:4),spacing:gridGap){
                        ForEach(quickReplyEmoji,id:\.self){e in
                            Button{finishReply("Reação simulada: "+e)}label:{
                                Text(e).font(.system(size:min(42,tile*0.71)))
                                    .frame(maxWidth:.infinity).frame(height:tile)
                                    .contentShape(Rectangle())
                            }.buttonStyle(.plain).accessibilityLabel("Reagir "+e)
                        }
                    }.padding(.horizontal,24)
                }
            }.frame(maxWidth:.infinity,alignment:.top)
                // Only the visible reaction controls participate in hit testing.
                // The rest of the media retains the downward swipe recognizer.
                .simultaneousGesture(DragGesture(minimumDistance:20,coordinateSpace:.global).onEnded{value in
                    if PixelStatusReplyGesturePolicy.vertical(x:value.translation.width,y:value.translation.height,expanded:true,canReply:canReply) == .collapseReply{
                        collapseReply()
                    }
                })
        }
    }

    private func replyModeButton(stickers:Bool,icon:String,label:String,stickerIcon:Bool=false)->some View{
        Button{
            withAnimation(reduceMotion ? nil:.easeOut(duration:0.16)){replyStickerMode=stickers}
        }label:{
            Group{
                if stickerIcon{
                    ChatStickerGlyph().stroke(.white.opacity(replyStickerMode == stickers ? 1:0.55),style:StrokeStyle(lineWidth:1.7,lineCap:.round,lineJoin:.round))
                        .frame(width:21,height:21)
                }else{
                    Image(systemName:icon).font(.system(size:20)).foregroundStyle(.white.opacity(replyStickerMode == stickers ? 1:0.55))
                }
            }.frame(width:52,height:29)
                .background(replyStickerMode == stickers ? .white.opacity(0.16):.clear,in:Capsule())
        }.buttonStyle(.plain).accessibilityLabel(label).accessibilityAddTraits(replyStickerMode == stickers ? .isSelected:[])
    }

    private func replyComposer(_ foreground:Color)->some View{
        VStack(alignment:.leading,spacing:5){
            if let attachment=replyAttachment,replyExpanded{
                HStack(spacing:6){
                    Image(systemName:attachment.label == "Foto" ? "photo":"waveform")
                    Text(attachment.label).font(.caption)
                    if case .photo(let data)=attachment,let image=UIImage(data:data){
                        Image(uiImage:image).resizable().scaledToFill().frame(width:36,height:36).clipped().clipShape(RoundedRectangle(cornerRadius:7))
                    }
                    Button{replyAttachment=nil}label:{Image(systemName:"xmark.circle.fill")}.accessibilityLabel("Remover anexo")
                }.foregroundStyle(.white).padding(8).background(.ultraThinMaterial,in:Capsule())
                    .padding(.horizontal,12)
                    .transition(.opacity)
            }
            Rectangle().fill(foreground.opacity(0.3))
                .frame(height:replyExpanded ? 0:1).padding(.horizontal,8)
                .opacity(replyExpanded ? 0:1).accessibilityHidden(true)
            HStack(spacing:0){
                // The same TextField and glass capsule are present in both states.
                // Only sibling widths/visibility change; native keyboard safe-area
                // movement takes this one composer along without a second entrance.
                replyGlassButton("plus",label:"Escolher foto"){replyFocused=false;replyPhotoPicker=true}
                    .disabled(replyLoading)
                    .frame(width:replyExpanded ? 44:0,height:44).clipped()
                    .opacity(replyExpanded ? 1:0)
                    .allowsHitTesting(replyExpanded).accessibilityHidden(!replyExpanded)
                    .padding(.trailing,replyExpanded ? 7:0)
                HStack(spacing:6){
                    TextField("",text:$reply,prompt:Text(replyExpanded ? "":"Responder").foregroundStyle(pixelMuted))
                        .focused($replyFocused)
                        .font(.system(size:17)).foregroundStyle(.white).tint(accent)
                        .accessibilityLabel("Mensagem de resposta")
                        .submitLabel(.send).onSubmit{sendReply()}
                        .allowsHitTesting(replyExpanded)
                        .accessibilityHidden(!replyExpanded)
                        .overlay{
                            if !replyExpanded{
                                Button(action:openReply){Color.clear.contentShape(Rectangle())}
                                    .buttonStyle(.plain).accessibilityLabel("Responder ao status")
                            }
                        }
                    Button{
                        withAnimation(reduceMotion ? nil:.easeOut(duration:0.16)){replyStickerMode.toggle()}
                    }label:{
                        ChatStickerGlyph().stroke(.white,style:StrokeStyle(lineWidth:1.7,lineCap:.round,lineJoin:.round))
                            .frame(width:20,height:20).frame(width:28,height:36)
                    }.buttonStyle(.plain).accessibilityLabel("Alternar figurinhas")
                        .frame(width:replyExpanded ? 28:0).clipped()
                        .allowsHitTesting(replyExpanded).accessibilityHidden(!replyExpanded)
                        .opacity(replyExpanded ? 1:0)
                    HStack(spacing:9){
                        ForEach(["😍","😂","😮"],id:\.self){e in
                            Button(e){notice="Reação simulada: "+e}.font(.system(size:23))
                                .frame(width:28).frame(minHeight:44).accessibilityLabel("Reagir "+e)
                        }
                    }.frame(width:replyExpanded ? 0:102).clipped()
                        .allowsHitTesting(!replyExpanded).accessibilityHidden(replyExpanded)
                        .opacity(replyExpanded ? 0:1)
                }.padding(.horizontal,replyExpanded ? 9:12).frame(height:42)
                    .background(.ultraThinMaterial,in:Capsule())
                    .overlay{Capsule().strokeBorder(.white.opacity(0.23),lineWidth:0.8)}
                replyGlassButton("camera",label:"Câmera"){replyFocused=false;replyCamera=true}
                    .frame(width:replyExpanded ? 44:0,height:44).clipped()
                    .opacity(replyExpanded ? 1:0)
                    .allowsHitTesting(replyExpanded).accessibilityHidden(!replyExpanded)
                    .padding(.leading,replyExpanded ? 7:0)
                ZStack{
                    heart
                        .opacity(replyExpanded ? 0:1)
                        .allowsHitTesting(!replyExpanded).accessibilityHidden(replyExpanded)
                    PixelRoundButton(icon:canSendReply ? "paperplane.fill":"mic.fill",size:40,glyph:20,tint:accent,label:canSendReply ? "Enviar resposta":"Gravar áudio"){
                        if canSendReply{sendReply()}else{replyFocused=false;replyVoice=true}
                    }.disabled(replyLoading)
                        .opacity(replyExpanded ? 1:0)
                        .allowsHitTesting(replyExpanded).accessibilityHidden(!replyExpanded)
                }.frame(width:44,height:44).padding(.leading,replyExpanded ? 7:4)
            }.buttonStyle(.plain).padding(.horizontal,12)
        }.padding(.bottom,7)
            .simultaneousGesture(DragGesture(minimumDistance:20,coordinateSpace:.global).onEnded{value in
                switch PixelStatusReplyGesturePolicy.vertical(x:value.translation.width,y:value.translation.height,expanded:replyExpanded,canReply:canReply){
                case .openReply:openReply()
                case .collapseReply:collapseReply()
                default:break
                }
            })
    }
    private var canSendReply:Bool{!reply.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty || replyAttachment != nil}
    private func replyGlassButton(_ icon:String,label:String,action:@escaping()->Void)->some View{
        Button(action:action){
            Image(systemName:icon).font(.system(size:23,weight:.medium)).foregroundStyle(.white)
                .frame(width:40,height:40).background(.ultraThinMaterial,in:Circle())
                .overlay{Circle().strokeBorder(.white.opacity(0.23),lineWidth:0.8)}
                .frame(minWidth:44,minHeight:44).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel(label)
    }

    private func openReply(){
        guard canReply,!replyExpanded,!closing,!cubeSettling,!floatingPaused,story.isActive() else{return}
        resetCube();pressStarted=nil;menu=false
        replyFocusToken=UUID()
        replyChromeTransitioning=false
        // A persistent field can request first responder immediately. The
        // keyboard owns the vertical layout animation; the spring changes
        // only visible controls, not the media viewport or keyboard offset.
        withAnimation(reduceMotion ? nil:.smooth(duration:0.32,extraBounce:0)){replyExpanded=true;replyStickerMode=false}
        replyFocused=true
    }
    private func restoreReplyFocus(){
        let token=replyFocusToken
        DispatchQueue.main.async{
            guard replyFocusToken==token,scenePhase == .active,replyExpanded,canReply,!closing,!floatingPaused,story.isActive(),!replyPhotoPicker,!replyCamera,!replyVoice else{return}
            replyFocused=true
        }
    }
    private func collapseReply(){
        guard replyExpanded else{return}
        let token=UUID()
        replyFocusToken=token
        replyCollapsedAt=Date()
        replyChromeTransitioning=true
        replyFocused=false
        withAnimation(reduceMotion ? nil:.smooth(duration:0.28,extraBounce:0)){replyExpanded=false;replyStickerMode=false}
        // Resume only after the native keyboard and composer have settled.
        // A rapid reopen invalidates the old completion.
        DispatchQueue.main.asyncAfter(deadline:.now()+(reduceMotion ? 0.2:0.4)){
            guard replyFocusToken==token,!replyExpanded,!closing else{return}
            replyChromeTransitioning=false
        }
    }
    private func sendReply(){
        guard canSendReply,!replyLoading else{return}
        finishReply("Resposta simulada.")
    }
    private func finishReply(_ message:String){
        guard canReply,story.isActive(),!closing else{return}
        reply="";replyAttachment=nil
        collapseReply()
        notice=message
    }
    private func importReplyPhoto(_ item:PhotosPickerItem){
        replyImportTask?.cancel();replyLoading=true
        replyImportTask=Task{@MainActor in
            defer{if !Task.isCancelled{replyLoading=false;replyPhotoItem=nil;restoreReplyFocus()}}
            do{
                guard let data=try await item.loadTransferable(type:Data.self),
                      !Task.isCancelled,!closing,canReply,story.isActive(),
                      data.count<=15_000_000,let image=UIImage(data:data),
                      let jpeg=image.jpegData(compressionQuality:0.72),jpeg.count<=6_000_000 else {
                    if !Task.isCancelled{notice="Não foi possível preparar essa foto."};return
                }
                replyAttachment = .photo(jpeg)
            }catch{if !Task.isCancelled{notice="Não foi possível abrir essa foto."}}
        }
    }

    private func loadStory(){
        onDisplayedStory(story.id)
        statusPhoto=story.photoJPEG.flatMap{UIImage(data:$0)}
        if likeStates[story.id] == nil {
            likeStates[story.id]=Set((0..<frameCount).filter{isLiked(story.id,$0)})
        }
    }
    private func markViewed(){onViewSegment(story.id,segment)}
    private func closeViewer(){
        guard !closing else{return}
        closing=true
        resetCube()
        pressStarted=nil
        replyFocusToken=UUID();replyChromeTransitioning=false;replyFocused=false;replyExpanded=false;replyAttachment=nil
        replyImportTask?.cancel()
        menu=false
        onClose()
    }
    private var menuContentHeight: CGFloat {
        if story.archived { return 224 }
        if story.isOwn { return 112 }
        return story.channel ? 434 : 180
    }
    @ViewBuilder private var statusMenuRows: some View {
        if story.archived {
            UpdateMenuRow("Encaminhar","arrowshape.turn.up.right"){mock("Encaminhamento simulado.")}
            statusShareRow
            UpdateMenuRow("Salvar","square.and.arrow.down"){mock("Salvamento simulado.")}
            UpdateMenuRow("Apagar","trash",destructive:true){onHide(story.id);closeViewer()}
        } else if story.isOwn {
            statusShareRow
            UpdateMenuRow("Apagar","trash",destructive:true){onHide(story.id);closeViewer()}
        } else if story.channel {
            UpdateMenuRow("Encaminhar","arrowshape.turn.up.right"){mock("Encaminhamento simulado.")}
            UpdateMenuRow("Ver canal","bubble.left.and.bubble.right"){if let onChannel{onChannel(story.id);closeViewer()}else{mock("Canal fictício.")}}
            UpdateMenuRow("Copiar link","link"){mock("Link fictício copiado.")}
            UpdateMenuRow("Ocultar","eye.slash"){onHide(story.id);closeViewer()}
            UpdateMenuRow("Sobre as atualizações de status do canal","info.circle"){mock("Atualizações públicas de um canal fictício.")}
            UpdateMenuRow("Denunciar","exclamationmark.triangle",destructive:true){mock("Denúncia simulada.")}
            UpdateMenuRow(following ? "Deixar de seguir o canal":"Seguir canal","rectangle.portrait.and.arrow.right",destructive:following){following.toggle();mock("Preferência de demonstração atualizada.")}
        } else {
            UpdateMenuRow("Receber notificações","bell"){mock("Preferência de demonstração atualizada.")}
            UpdateMenuRow("Ocultar "+story.name,"eye.slash"){onHide(story.id);closeViewer()}
            UpdateMenuRow("Denunciar","exclamationmark.triangle",destructive:true){mock("Denúncia simulada.")}
        }
    }
    @ViewBuilder private var statusShareRow:some View{
        if let url=story.videoMedia?.url{
            ShareLink(item:url){statusShareLabel}
        }else if let data=story.photoJPEG{
            PixelFileShareButton(files:[PixelSharedFile(name:"Status-Pixel.jpg",data:data,kind:.photo)]){statusShareLabel}
        }else if story.isText{
            ShareLink(item:story.caption){statusShareLabel}
        }else{
            UpdateMenuRow("Compartilhar","square.and.arrow.up"){mock("A mídia demonstrativa não possui arquivo real para compartilhar.")}
        }
    }
    private var statusShareLabel:some View{
        HStack(spacing:14){
            Image(systemName:"square.and.arrow.up").font(.system(size:19,weight:.medium)).frame(width:30)
            Text("Compartilhar").font(.system(size:17));Spacer(minLength:0)
        }.foregroundStyle(.white).padding(.horizontal,18).padding(.vertical,13).frame(minHeight:43)
    }
    private var heart:some View{
        PixelRoundButton(icon:liked ? "heart.fill":"heart",size:39,glyph:23,color:liked ? accent:.white,label:liked ? "Remover curtida":"Curtir status"){
            if liked{likeStates[story.id]?.remove(segment)}else{_ = likeStates[story.id,default:[]].insert(segment)}
            onToggleLike(story.id,segment)
        }
    }
    private func mock(_ text:String){menu=false;notice=text}
    private func moveSegment(_ value:Int, forward direction:Bool){
        forward=direction
        withAnimation(reduceMotion ? nil : .easeOut(duration:0.16)){segment=value;progress=0}
        markViewed()
    }
    private func next(){
        guard !closing,!cubeSettling,cubeTarget==nil else{return}
        if segment+1<frameCount{moveSegment(segment+1,forward:true)}
        else{changeAuthor(forward:true)}
    }
    private func previous(){
        guard !closing,!cubeSettling,cubeTarget==nil else{return}
        if segment>0{moveSegment(segment-1,forward:false)}
        else{changeAuthor(forward:false)}
    }
    private func neighbor(forward direction:Bool)->PixelStatusCubeTarget?{
        guard let index=sequence.firstIndex(where:{$0.id==story.id}) else{return nil}
        let step=direction ? 1 : -1
        var indexTarget=index+step
        while sequence.indices.contains(indexTarget){
            let adjacent=sequence[indexTarget]
            if adjacent.isActive(){return .init(story:adjacent,segment:direction ? 0:max(0,adjacent.frames-1),forward:direction)}
            indexTarget+=step
        }
        return nil
    }
    private func prepareCube(_ target:PixelStatusCubeTarget){
        cubeTarget=target
        cubePhoto=(target.story.photoJPEG ?? target.story.videoMedia?.thumbnail).flatMap{UIImage(data:$0)}
        cubeProgress=0
    }
    private func statusDragChanged(_ value:DragGesture.Value,width:CGFloat){
        guard !closing,!cubeSettling,!menu else{return}
        if pressStarted==nil{pressStarted=Date()}
        let x=value.translation.width,y=value.translation.height
        if swipeAxis==nil,max(abs(x),abs(y))>12{
            swipeAxis=abs(x)>abs(y)*1.1 ? .horizontal:.vertical
            if swipeAxis == .horizontal && !replyExpanded{
                swipeForward=x<0
                if !reduceMotion,let target=neighbor(forward:x<0){prepareCube(target)}
            }
        }
        if swipeAxis == .horizontal,let target=cubeTarget{
            let signed=(target.forward ? -x:x)
            var t=Transaction(animation:nil);t.disablesAnimations=true
            withTransaction(t){cubeProgress=min(1,max(0,signed/max(1,width)))}
        }
    }
    private func statusDragEnded(_ value:DragGesture.Value,width:CGFloat){
        let duration=Date().timeIntervalSince(pressStarted ?? Date())
        pressStarted=nil
        let axis=swipeAxis,direction=swipeForward
        swipeAxis=nil;swipeForward=nil
        guard !closing,!cubeSettling else{return}
        let x=value.translation.width,y=value.translation.height
        if axis == .horizontal,let direction{
            let distance=direction ? -x:x
            let predicted=direction ? -value.predictedEndTranslation.width:value.predictedEndTranslation.width
            let commit=distance>=max(65,width*0.20) || (distance>=24 && predicted>=width*0.42)
            if cubeTarget != nil{settleCube(commit:commit)}
            else if commit{changeAuthor(forward:direction)}
        }else if axis == .vertical{
            switch PixelStatusReplyGesturePolicy.vertical(x:x,y:y,expanded:replyExpanded,canReply:canReply){
            case .openReply:openReply()
            case .collapseReply:collapseReply()
            case .closeStatus:
                // A gesture crossing the overlay and media recognizers must
                // not collapse the reply AND dismiss the status.
                if Date().timeIntervalSince(replyCollapsedAt)>0.3{
                    if let onMinimize,!story.channel,!story.archived{
                        resetCube();pressStarted=nil;menu=false;replyFocused=false
                        onMinimize()
                    }else{closeViewer()}
                }
            case .none:break
            }
        }else if !replyExpanded && axis==nil && abs(x)<12 && abs(y)<12 && duration<0.32{
            if value.startLocation.x<width*0.38{previous()}else{next()}
        }
    }
    private func changeAuthor(forward direction:Bool){
        guard !closing,!cubeSettling,cubeTarget==nil else{return}
        guard let target=neighbor(forward:direction) else{
            if direction{closeViewer()}else{progress=0};return
        }
        if reduceMotion{applyAuthor(target);return}
        prepareCube(target)
        // Let the incoming face mount at its edge before the timed rotation.
        let token=UUID();cubeToken=token;cubeSettling=true
        DispatchQueue.main.async{
            guard cubeToken==token,!closing else{return}
            cubeSettling=false
            settleCube(commit:true)
        }
    }
    private func settleCube(commit:Bool){
        guard let target=cubeTarget,!cubeSettling else{return}
        let token=UUID();cubeToken=token;cubeSettling=true
        let duration=reduceMotion ? 0: (commit ? 0.24:0.20)
        withAnimation(reduceMotion ? nil:.easeOut(duration:duration)){cubeProgress=commit ? 1:0}
        DispatchQueue.main.asyncAfter(deadline:.now()+duration){
            guard cubeToken==token,!closing else{return}
            if commit{applyAuthor(target)}else{resetCube()}
        }
    }
    private func applyAuthor(_ target:PixelStatusCubeTarget){
        guard target.story.isActive() else{closeViewer();return}
        var t=Transaction(animation:nil);t.disablesAnimations=true
        withTransaction(t){
            forward=target.forward
            currentStory=target.story;segment=target.segment
            progress=0;reply="";replyFocusToken=UUID();replyChromeTransitioning=false;replyExpanded=false;replyFocused=false;replyAttachment=nil;menu=false;following=true
            loadStory();resetCube()
        }
        // Previewed and cancelled faces are never marked as viewed.
        markViewed()
    }
    private func resetCube(){
        var t=Transaction(animation:nil);t.disablesAnimations=true
        withTransaction(t){cubeToken=nil;cubeTarget=nil;cubePhoto=nil;cubeProgress=0;cubeSettling=false;swipeAxis=nil;swipeForward=nil}
    }

}

private struct StatusArchiveDemo:View {
    @Environment(\.pixelAccent) private var pixelGreen
    
    var onPublish:(UpdateStory)->Void
    @State private var archiveViewer:UpdateStory?
    @Environment(\.dismiss) private var dismiss
    @AppStorage("pixel.storage.statusArchive") private var saveArchive=true
    @State private var items=Array(0..<15)
    @State private var selected=Set<Int>()
    @State private var mode=0
    @State private var menu=false
    @State private var settings=false
    @State private var backup=false
    @State private var confirm=false
    var body:some View{
        GeometryReader{geo in ZStack(alignment:.top){
            pixelBackground.ignoresSafeArea()
            ScrollView{
                LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:2),count:3),spacing:2){
                    ForEach(items,id:\.self){i in Button{
                        if mode==2{if selected.contains(i){selected.remove(i)}else{selected.insert(i)}}
                        else{archiveViewer=UpdateStory(id:i+100,name:"Meu status",time:"21 de dez., 10:12",symbol:demoMedia[i%15],color:i,archived:true,caption:"❤️")}
                    }label:{
                        DemoTile(index:i).frame(height:geo.size.width/3).overlay(alignment:.topTrailing){if mode>0{Text(String(format:"%.1f MB",max(0.1,4.7-Double(i)*0.3))).font(.system(size:12,weight:.medium)).padding(5)}}
                        .overlay(alignment:.topLeading){if mode==0 && i%3==0{VStack(spacing:0){Text("\(18+i/3)").font(.system(size:12,weight:.bold));Text("dez.").font(.system(size:10))}.foregroundStyle(.black).padding(5).background(.white,in:RoundedRectangle(cornerRadius:5)).padding(4)}}
                        .overlay(alignment:.bottomTrailing){if mode==2{Image(systemName:selected.contains(i) ? "checkmark.circle.fill":"circle").font(.system(size:25)).foregroundStyle(selected.contains(i) ? pixelGreen:.white).padding(5)}else{Text("0:\(String(format:"%02d",6+i%10))").font(.system(size:10)).padding(5)}}
                    }.buttonStyle(.plain)}
                }.padding(.top,58)
                if mode==0{AccountNote(text:"Apenas você pode acessar suas atualizações de status arquivadas. Elas são exibidas para outras pessoas se você optar por compartilhá-las.",centered:true)}
            }.scrollIndicators(.hidden)
            AccountHeader(title:mode==2 ? "Selecionar itens":mode==1 ? "Status arquivados":"Arquivo de status",action:{if mode>0{mode-=1;selected.removeAll()}else{dismiss()}}){
                if mode==0{Color.clear.frame(width:44,height:44).accessibilityHidden(true)}
                else if mode==1{AccountPill(text:"Selecionar"){mode=2}}
                else{AccountCircleButton(icon:.close,label:"Cancelar"){mode=1;selected.removeAll()}}
            }.background{PixelHeaderBackdropSurface()}
            if mode==2{VStack{Spacer();HStack{Spacer();AccountPill(text:selected.count==items.count ? "Desmarcar todos":"Selecionar todos",color:pixelGreen){selected=selected.count==items.count ? []:Set(items)};Spacer();PixelRoundButton(icon:"trash",color:selected.isEmpty ? pixelMuted:.red,label:"Apagar selecionados"){if !selected.isEmpty{confirm=true}}}.padding(16).background(.ultraThinMaterial)}}
            if menu { Color.black.opacity(0.002).ignoresSafeArea().onTapGesture{menu=false} }
            if mode==0{
                PixelGlassMorphMenu(expanded:$menu,menuWidth:250,menuHeight:204,anchor:.topTrailing) {
                    VStack(spacing:0){UpdateMenuRow("Gerenciar armazenamento","arrow.up.arrow.down"){mode=1;menu=false};UpdateMenuRow("Configurações de arquivamento de status","gearshape"){settings=true;menu=false};UpdateMenuRow("Backup","icloud"){backup=true;menu=false}}.padding(.vertical,6)
                }.padding(.trailing,16).frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.topTrailing)
            }
        }}.toolbar(.hidden,for:.navigationBar).toolbar(.hidden,for:.tabBar)
            .fullScreenCover(item:$archiveViewer){s in StatusViewerDemo(initialStory:s,onClose:{archiveViewer=nil},onHide:{id in items.removeAll{$0==id-100}},onPublish:onPublish)}
            .pixelBottomSheet(isPresented:$settings){VStack{AccountHeader(title:"Configurações de arquivamento",left:.close,action:{settings=false}){EmptyView()};AccountCard(sheet:true){AccountToggle(title:"Arquivo de status",value:$saveArchive)};AccountNote(text:"Preferência fictícia de arquivamento automático.");Spacer()}.padding(16).background(accountSheetBackground).presentationDetents([.height(260),.large]).pixelBottomSheetLayout([.height(260),.large]).presentationCornerRadius(38)}
            .pixelBottomSheet(isPresented:$backup){VStack(spacing:16){AccountHeader(title:"Backup",left:.close,action:{backup=false}){EmptyView()};Image(systemName:"icloud").font(.system(size:60));Text("Backup de status").font(.title2.bold());AccountNote(text:"Demonstração. Nenhuma mídia será enviada para a nuvem.",centered:true);Spacer()}.padding(16).presentationDetents([.medium]).pixelBottomSheetLayout([.medium])}
            .confirmationDialog("Apagar itens de demonstração?",isPresented:$confirm,titleVisibility:.visible){Button("Apagar",role:.destructive){items.removeAll{selected.contains($0)};selected.removeAll();mode=1};Button("Cancelar",role:.cancel){}}
    }
}
private struct ChannelPhotoTile:View{
    let channel:UpdateChannel
    var body:some View{
        GeometryReader{geo in
            if let data=channel.photoJPEG,let image=UIImage(data:data){
                Image(uiImage:image).resizable().scaledToFill().frame(width:geo.size.width,height:geo.size.height).clipped()
            }else{DemoTile(index:channel.color,symbol:channel.symbol)}
        }
    }
}
private struct ChannelDemo:View{
    @Environment(\.pixelAccent) private var pixelGreen
    
    var channel:UpdateChannel
    var story:UpdateStory?
    var onStatus:(UpdateStory)->Void
    @State private var following=true
    @State private var liked=false
    var body:some View{AccountPage(channel.name,right:{AccountCircleButton(icon:.bell,label:"Notificações"){following.toggle()}}){
        VStack(spacing:12){ChannelPhotoTile(channel:channel).frame(width:90,height:90).clipShape(Circle());Text(channel.name).font(.title2.bold());Text("Canal de demonstração").foregroundStyle(pixelMuted);AccountPill(text:following ? "Seguindo":"Seguir",color:pixelGreen){following.toggle()};if let story{Button{onStatus(story)}label:{Label("Ver atualização de status",systemImage:"circle.dashed")}.foregroundStyle(pixelGreen)}}.frame(maxWidth:.infinity).padding(.vertical,18)
        AccountCard{DemoTile(index:channel.color,symbol:channel.symbol).frame(height:210).clipShape(RoundedRectangle(cornerRadius:18)).padding(10);Text("Confira as novidades desta semana!").padding(.horizontal,16);HStack{Button{liked.toggle()}label:{Label(liked ? "1":"0",systemImage:liked ? "heart.fill":"heart")};Spacer();Text("15:00").foregroundStyle(pixelMuted).font(.caption)}.padding(16)}.buttonStyle(.plain)
    }}
}
private struct ChannelCreationDemo:View{
    @Environment(\.pixelAccent) private var pixelGreen
    
    let onCreate:(String,String,String,Data?)->Void
    @Environment(\.dismiss) private var dismiss
    @State private var step=false
    @State private var name=""
    @State private var description=""
    @State private var imageChoice=false
    @State private var icon="bubble.left.and.bubble.right.fill"
    @State private var channelPhoto:Data?
    var body:some View{
        ZStack{pixelBackground.ignoresSafeArea();VStack(spacing:16){
            HStack{if step{PixelRoundButton(icon:"xmark",label:"Fechar"){dismiss()};Spacer();Text("Novo canal").font(.headline);Spacer();Color.clear.frame(width:44,height:44)}else{Spacer();PixelRoundButton(icon:"xmark",label:"Fechar"){dismiss()}}}.padding(.horizontal,12)
            if !step{
                ScrollView{VStack(spacing:22){Image(systemName:"antenna.radiowaves.left.and.right").font(.system(size:75,weight:.light)).foregroundStyle(pixelGreen).padding(.top,10);Text("Crie um canal para alcançar um número ilimitado de pessoas").font(.system(size:27,weight:.bold)).multilineTextAlignment(.center).padding(.horizontal,16)
                    intro("globe","Qualquer pessoa pode encontrar seu canal","Os canais são públicos na interface de demonstração.")
                    intro("eye.slash","As pessoas têm acesso apenas ao canal","Seu perfil não é exibido aos seguidores.")
                    intro("shield","Você é responsável pelo seu canal","Este protótipo não publica conteúdo real.")
                }.padding(16)}.scrollIndicators(.hidden)
                AccountPrimaryButton(title:"Continuar"){withAnimation(.snappy){step=true}}.padding(16)
            }else{
                ScrollView {
                    VStack(spacing:16) {
                        Button{imageChoice=true}label:{VStack(spacing:8){Group{if let channelPhoto,let img=UIImage(data:channelPhoto){Image(uiImage:img).resizable().scaledToFill().frame(width:90,height:90).clipShape(Circle())}else{Image(systemName:icon).font(.system(size:38)).frame(width:90,height:90).background(Color(white:0.45),in:Circle())}};Text("Adicionar foto").font(.system(size:14)).foregroundStyle(pixelGreen)}}.buttonStyle(.plain).padding(.vertical,18)
                        TextField("Nome do canal",text:$name).padding(16).background(pixelCard,in:Capsule())
                        TextField("Insira uma descrição para o canal e inclua informações que ajudem as pessoas a entender melhor o tipo de conteúdo compartilhado nele.",text:$description,axis:.vertical).lineLimit(4...6).padding(16).background(pixelCard,in:RoundedRectangle(cornerRadius:24))
                    }.padding(.horizontal,16).padding(.bottom,12)
                }.scrollIndicators(.hidden).scrollDismissesKeyboard(.interactively)
                let cleanName = name.trimmingCharacters(in:.whitespacesAndNewlines)
                AccountPrimaryButton(title:"Criar canal"){
                    onCreate(cleanName,description.trimmingCharacters(in:.whitespacesAndNewlines),icon,channelPhoto)
                    dismiss()
                }.disabled(cleanName.isEmpty).opacity(cleanName.isEmpty ? 0.45:1).padding(16)
            }
        }.padding(.top,12).background(accountSheetBackground,in:UnevenRoundedRectangle(topLeadingRadius:38,topTrailingRadius:38))}
        .pixelBottomSheet(isPresented:$imageChoice){
            PixelPhotoSourceMenu(title:"Adicionar foto do perfil",onPhoto:{data in channelPhoto=data;imageChoice=false},onSymbol:{symbol in icon=symbol;channelPhoto=nil;imageChoice=false})
        }
    }
    private func intro(_ icon:String,_ title:String,_ description:String)->some View{HStack(alignment:.top,spacing:20){Image(systemName:icon).font(.title2).frame(width:25);VStack(alignment:.leading,spacing:5){Text(title).font(.headline);Text(description).foregroundStyle(pixelMuted).font(.system(size:16))};Spacer(minLength:0)}}
}

// Reuse the same media/status picker for group details. This prototype has
// no status delivery service: saving creates an explicit local entry in the
// intended group conversation, not a public/personal Status or a real upload.
struct GroupStatusGallery: View {
    @EnvironmentObject private var model: PixelStore
    @Environment(\.dismiss) private var dismiss
    let groupID: UUID

    var body: some View {
        if let group = model.chat(groupID), group.group {
            StatusGalleryDemo(onPublish: saveGroupStatus, groupDestination: group.title)
                .presentationDetents([.large])
                .presentationCornerRadius(38)
                .presentationDragIndicator(.hidden)
        } else {
            VStack(spacing:16) {
                ContentUnavailableView("Grupo indisponível",systemImage:"person.2")
                Button("Fechar"){dismiss()}
            }.padding(16)
        }
    }

    private func saveGroupStatus(_ story: UpdateStory) {
        guard let group = model.chat(groupID), group.group else { return }
        if let movie=story.videoMedia{
            if !model.sendVideo(movie,text:story.caption,to:groupID){PixelVideoFiles.removeDraft(movie)}
            return
        }
        if let data=story.photoJPEG {
            let clean=story.caption.trimmingCharacters(in:.whitespacesAndNewlines).replacingOccurrences(of:"\0",with:"")
            let caption=clean.isEmpty ? "Status do grupo (prévia local)" : "Status do grupo (prévia local) · "+clean
            _ = model.sendPhoto(data,text:String(caption.unicodeScalars.prefix(4000)),to:groupID)
            return
        }
        let kind: String
        if story.isText { kind = "Texto" }
        else if story.symbol == "waveform" { kind = "Voz simulada" }
        else if story.mediaIndices.count > 1 { kind = "Layout demonstrativo" }
        else { kind = "Mídia demonstrativa" }
        let caption = story.caption.trimmingCharacters(in:.whitespacesAndNewlines)
            .replacingOccurrences(of:"\0",with:"")
        let text = "Status do grupo (prévia local) · " + kind + ": " + caption
        let bounded = String(text.unicodeScalars.prefix(4000))
        _ = model.send(bounded,to:groupID)
    }
}

private struct StatusGalleryDemo:View {
    @Environment(\.pixelAccent) private var pixelGreen
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    let onPublish:(UpdateStory)->Void
    var groupDestination: String? = nil

    @StateObject private var library=StatusPhotoLibrary()
    @State private var albums=false
    @State private var mode:String?
    @State private var layout=false
    @State private var layoutAssets:[PHAsset]=[]
    @State private var music=false
    @State private var song:String?
    @State private var capturing=false
    @State private var pendingPhoto:Data?
    @State private var chosenPhoto:Data?
    @State private var chosenMovie:PixelVideoMedia?
    @State private var pendingMovie:PixelVideoMedia?
    @State private var photoPicker:PhotosPickerItem?
    @State private var importingPhoto=false
    @State private var photoError=false

    var body:some View {
        GeometryReader { geo in
            let side=max(1,(geo.size.width-4)/3)
            // Header and scroll content participate in the same regular vertical
            // layout. No assumed spacer height or overlay can cover the tools.
            ZStack {
                Color.black.ignoresSafeArea()
                VStack(spacing:0) {
                    header
                    ScrollView {
                        VStack(spacing:0) {
                            if layout {
                                Text("Layout • selecione 2 a 6 fotos")
                                    .font(.subheadline.weight(.semibold))
                                    .padding(.horizontal,16).padding(.bottom,12)
                                Text("\(layoutAssets.count) selecionada(s)")
                                    .font(.caption).foregroundStyle(pixelMuted).padding(.bottom,10)
                            } else if !albums && library.selectedAlbum==nil {
                                toolsRow.padding(.bottom,16)
                            }
                            if !albums && library.selectedAlbum==nil {
                                Text("Fotos e vídeos do iPhone")
                                    .font(.footnote).foregroundStyle(pixelMuted)
                                    .padding(.horizontal,12).padding(.bottom,10)
                            }
                            if library.limited { limitedAccess }
                            if !library.allowed {
                                permissionContent(side:side)
                            } else if albums && library.selectedAlbum==nil {
                                albumList
                            } else {
                                photoGrid(side:side)
                            }
                        }.padding(.top,12).padding(.bottom,20)
                    }.scrollIndicators(.hidden)
                }.background(accountSheetBackground,in:UnevenRoundedRectangle(topLeadingRadius:38,topTrailingRadius:38))
                    .padding(.top,8)
            }
        }
        .task{library.open()}
        .onChange(of:scenePhase){_,phase in if phase == .active{library.refresh()}}
        .onChange(of:library.allowed){_,allowed in if !allowed{layout=false;layoutAssets.removeAll()}}
        .onDisappear{library.stop()}
        .overlay {
            if library.loading || importingPhoto {
                ZStack {
                    Color.black.opacity(0.42).ignoresSafeArea()
                    VStack(spacing:14){
                        ProgressView().tint(pixelInk)
                        Text(layout ? "Preparando layout…":"Abrindo mídia…").font(.subheadline)
                        if library.loading {Button("Cancelar"){library.cancel()}}
                    }.padding(22).background(.regularMaterial,in:RoundedRectangle(cornerRadius:22))
                }
            }
        }
        .fullScreenCover(isPresented:$capturing,onDismiss:{
            if let movie=pendingMovie{pendingMovie=nil;openMovie(movie)}
            else if let data=pendingPhoto {pendingPhoto=nil;openPhoto(data)}
        }){
            PixelCameraCapture(onVideo:{pendingMovie=$0},onPhoto:{data in pendingPhoto=data})
        }
        .task(id:photoPicker) {
            guard let item=photoPicker else{return}
            importingPhoto=true
            defer{importingPhoto=false}
            do {
                if item.supportedContentTypes.contains(where:{$0.conforms(to:.movie)}){
                    guard let picked=try await item.loadTransferable(type:PixelPickedMovie.self) else{throw PixelVideoFiles.ImportError.unavailable}
                    defer{try? FileManager.default.removeItem(at:picked.url)}
                    let movie=try await PixelVideoFiles.importMovie(picked.url)
                    guard !Task.isCancelled else{PixelVideoFiles.removeDraft(movie);return}
                    openMovie(movie);return
                }
                guard let bytes=try await item.loadTransferable(type:Data.self),
                      let jpeg=PixelPhotoJPEG.decode(bytes) else{if !Task.isCancelled{photoError=true};return}
                try await Task.sleep(for:.milliseconds(250))
                guard !Task.isCancelled else{return}
                openPhoto(jpeg)
            }catch{if !Task.isCancelled{photoError=true}}
        }
        .alert("Não foi possível abrir a mídia",isPresented:$photoError){
            Button("OK",role:.cancel){photoPicker=nil}
        }message:{Text("Vídeos devem ter até 2 minutos e 100 MB após processamento.")}
        .alert("Não foi possível carregar a foto",isPresented:$library.failed){
            Button("OK",role:.cancel){}
        }message:{Text("Verifique a conexão se a foto estiver no iCloud, ou selecione outra imagem.")}
        .fullScreenCover(isPresented:Binding(get:{mode != nil},set:{if !$0{mode=nil;chosenPhoto=nil;chosenMovie=nil;photoPicker=nil}})){
            if let mode {
                StatusComposerDemo(initialMode:mode,song:song,photo:chosenPhoto,video:chosenMovie,groupDestination:groupDestination,onPublish:{story in onPublish(story);dismiss()})
            }
        }
        .sheet(isPresented:$music){StatusMusicDemo{song=$0;music=false;mode="TEXTO"}.presentationCornerRadius(38).presentationDragIndicator(.visible)}
    }

    private var header:some View {
        ZStack {
            HStack(spacing:0){
                ForEach(["Fotos","Álbuns"],id:\.self){tab in
                    let active=albums==(tab=="Álbuns")
                    Button{
                        albums=tab=="Álbuns";library.selectAlbum(nil)
                    }label:{
                        Text(tab).font(.system(size:15,weight:active ? .semibold:.regular))
                            .padding(.horizontal,12).frame(minHeight:44)
                            .background(active ? Color.primary.opacity(0.14):.clear,in:Capsule())
                    }.buttonStyle(.plain).accessibilityAddTraits(active ? .isSelected:[])
                }
            }.padding(3).pixelGlass(Capsule())
            HStack {
                PixelRoundButton(icon:library.selectedAlbum==nil ? "xmark":"chevron.left",
                                 label:library.selectedAlbum==nil ? "Fechar":"Voltar"){
                    if library.selectedAlbum != nil{library.selectAlbum(nil)}
                    else if layout{layout=false;layoutAssets.removeAll()}
                    else{dismiss()}
                }
                Spacer()
                if layout {
                    Button("OK"){prepareLayout(layoutAssets,photos:[])}
                        .foregroundStyle(pixelGreen).frame(width:44,height:44)
                        .disabled(layoutAssets.count<2 || library.loading)
                        .opacity(layoutAssets.count<2 ? 0.45:1)
                }else{Color.clear.frame(width:44,height:44).accessibilityHidden(true)}
            }
        }.padding(.horizontal,16).padding(.top,12).padding(.bottom,10)
    }
    private var toolsRow:some View {
        HStack(spacing:8) {
            tool("Texto","textformat"){chosenPhoto=nil;song=nil;mode="TEXTO"}
            tool("Música","music.note"){music=true}
            tool("Layout","rectangle.split.2x2"){layout=true;layoutAssets.removeAll()}
                .disabled(!library.allowed).opacity(library.allowed ? 1:0.45)
            tool("Voz","mic"){chosenPhoto=nil;song=nil;mode="VOZ"}
        }.padding(.horizontal,16)
    }
    private var limitedAccess:some View {
        Button{library.openSettings()}label:{
            HStack(spacing:8){Text("Acesso limitado às fotos");Spacer(minLength:5);Text("Gerenciar").fontWeight(.semibold)}
                .font(.footnote).foregroundStyle(pixelMuted).padding(.horizontal,16).padding(.vertical,10)
        }.buttonStyle(.plain)
    }
    private func permissionContent(side:CGFloat)->some View {
        VStack(spacing:14) {
            if !albums, !layout {
                LazyVGrid(columns:Array(repeating:GridItem(.fixed(side),spacing:2),count:3),spacing:2){
                    cameraTile(side:side)
                    realPhotoPicker(height:side)
                }
            }
            if library.status == .notDetermined {ProgressView("Aguardando acesso às fotos…").padding(16)}
            else{
                Image(systemName:"photo.on.rectangle").font(.system(size:36)).foregroundStyle(pixelMuted)
                Text(library.status == .restricted ? "Acesso às fotos restrito":"Permita o acesso à biblioteca")
                    .font(.headline).multilineTextAlignment(.center)
                Text("Você pode autorizar as fotos nos Ajustes ou escolher uma imagem pelo seletor do iPhone.")
                    .font(.subheadline).foregroundStyle(pixelMuted).multilineTextAlignment(.center)
                if library.status != .restricted {
                    AccountPill(text:"Abrir Ajustes"){library.openSettings()}
                }
                if albums {realPhotoPicker(height:76)}
            }
        }.padding(.vertical,14).padding(.horizontal,8)
    }
    private func photoGrid(side:CGFloat)->some View {
        VStack(spacing:0) {
            if let album=library.selectedAlbum {
                Text(album.localizedTitle ?? "Álbum").font(.headline)
                    .frame(maxWidth:.infinity,alignment:.leading).padding(.horizontal,16).padding(.bottom,12)
            }
            LazyVGrid(columns:Array(repeating:GridItem(.fixed(side),spacing:2),count:3),spacing:2) {
                if library.selectedAlbum==nil && !layout{cameraTile(side:side)}
                if let result=library.assets {
                    ForEach(PixelPhotoAssets(result),id:\.localIdentifier){asset in
                        if !layout || asset.mediaType == .image {
                            let selected=layoutAssets.contains{$0.localIdentifier==asset.localIdentifier}
                            Button {
                                if layout {
                                    if selected{layoutAssets.removeAll{$0.localIdentifier==asset.localIdentifier}}
                                    else if layoutAssets.count<6{layoutAssets.append(asset)}
                                }else if asset.mediaType == .video {
                                    library.pickVideo(asset){video in
                                        importingPhoto=true
                                        Task{@MainActor in
                                            defer{importingPhoto=false}
                                            do{openMovie(try await PixelVideoFiles.importAsset(video))}
                                            catch{photoError=true}
                                        }
                                    }
                                }else{library.pick(asset){openPhoto($0)}}
                            }label:{
                                PixelPhotoGridCell(side:side){
                                StatusPhotoThumbnail(asset:asset,manager:library.manager,side:side)
                                    .overlay(alignment:.bottomTrailing) {
                                        if layout {
                                            Image(systemName:selected ? "checkmark.circle.fill":"circle")
                                                .font(.system(size:25,weight:.semibold))
                                                .foregroundStyle(selected ? pixelGreen:.white)
                                                .shadow(radius:2).padding(6)
                                        }
                                    }
                                    .frame(width:side,height:side)
                                }
                            }.buttonStyle(.plain)
                            .frame(width:side,height:side).contentShape(.interaction,Rectangle())
                            .accessibilityLabel(pixelPhotoAccessibilityLabel(asset))
                            .accessibilityAddTraits(selected ? .isSelected:[])
                        }
                    }
                }
            }.id(library.selectedAlbum?.localIdentifier ?? "all-status-photos")
            if (library.assets?.count ?? 0)==0 {
                Text("Nenhuma mídia autorizada neste álbum.").font(.subheadline)
                    .foregroundStyle(pixelMuted).padding(18)
            }
            if !layout && library.selectedAlbum==nil {
                realPhotoPicker(height:76).padding(.top,12)
            }
        }
    }
    private var albumList:some View {
        VStack(spacing:12) {
            if library.albums.isEmpty {
                ContentUnavailableView("Nenhum álbum disponível",systemImage:"photo.on.rectangle",
                    description:Text("Os álbuns com fotos autorizadas aparecerão aqui."))
            }else{
                LazyVStack(spacing:0) {
                    ForEach(library.albums){album in
                        Button{library.selectAlbum(album.collection)}label:{
                            HStack(spacing:14){
                                StatusPhotoThumbnail(asset:album.cover,manager:library.manager,side:64).clipShape(RoundedRectangle(cornerRadius:9)).allowsHitTesting(false)
                                VStack(alignment:.leading,spacing:4){
                                    Text(album.collection.localizedTitle ?? "Álbum").font(.body.weight(.medium)).lineLimit(1)
                                    Text("\(album.count) itens").font(.caption).foregroundStyle(pixelMuted)
                                }
                                Spacer(minLength:0)
                                Image(systemName:"chevron.right").foregroundStyle(pixelMuted)
                            }.padding(.horizontal,16).padding(.vertical,8)
                        }.buttonStyle(.plain)
                        Divider().padding(.leading,94)
                    }
                }.background(accountSheetCard,in:RoundedRectangle(cornerRadius:22))
            }
            if !layout{realPhotoPicker(height:76)}
        }.padding(.horizontal,16)
    }
    private func cameraTile(side:CGFloat)->some View {
        Button{pendingPhoto=nil;capturing=true}label:{
            VStack(spacing:8) {
                Image(systemName:"camera.fill").font(.system(size:26))
                    .frame(width:min(58,side*0.53),height:min(58,side*0.53)).background(pixelSurface(0.13),in:Circle())
                Text("Câmera").font(.system(size:15))
            }.frame(width:side,height:side)
        }.buttonStyle(.plain).accessibilityLabel("Abrir câmera real do iPhone")
    }
    private func realPhotoPicker(height:CGFloat)->some View {
        PhotosPicker(selection:$photoPicker,matching:.any(of:[.images,.videos])) {
            ViewThatFits(in:.vertical) {
                VStack(spacing:8) {
                    Image(systemName:"photo.on.rectangle").font(.system(size:24)).frame(width:42,height:42)
                        .background(pixelSurface(0.13),in:Circle())
                    Text("Fotos do iPhone").font(.system(size:13,weight:.medium)).multilineTextAlignment(.center)
                }
                HStack(spacing:8){Image(systemName:"photo.on.rectangle").font(.system(size:21));Text("Fotos do iPhone").font(.system(size:13,weight:.medium))}
            }.frame(maxWidth:.infinity).frame(height:height)
        }.buttonStyle(.plain).disabled(importingPhoto).accessibilityLabel("Escolher foto pelo seletor do iPhone")
    }
    private func tool(_ name:String,_ symbol:String,action:@escaping()->Void)->some View {
        Button(action:action){
            VStack(spacing:8){
                Image(systemName:symbol).font(.system(size:23)).frame(width:60,height:47).pixelGlass(Capsule())
                Text(name).font(.system(size:15)).lineLimit(1)
            }.frame(maxWidth:.infinity)
        }.buttonStyle(.plain)
    }
    private func openMovie(_ movie:PixelVideoMedia){
        chosenPhoto=nil;chosenMovie=movie;mode="MÍDIA"
    }
    private func openPhoto(_ data:Data) {
        chosenPhoto=data;song=nil;layout=false;layoutAssets.removeAll();mode="MÍDIA"
    }
    private func prepareLayout(_ assets:[PHAsset],photos:[Data]) {
        guard layout else{return}
        if let asset=assets.first {
            library.pick(asset){data in prepareLayout(Array(assets.dropFirst()),photos:photos+[data])}
        }else if let jpeg=StatusPhotoLayout.compose(photos) {openPhoto(jpeg)}
        else{photoError=true}
    }
}

private struct DemoTrack:Identifiable {
    var id:Int;var title:String;var artist:String;var duration:String;var mood:String
}
private let demoTracks=[DemoTrack(id:0,title:"Luzes da cidade",artist:"Estúdio Pixel",duration:"3:32",mood:"Calmo"),DemoTrack(id:1,title:"Noite de verão",artist:"Luna fictícia",duration:"4:29",mood:"Animado"),DemoTrack(id:2,title:"Caminho ao sol",artist:"Estúdio Pixel",duration:"1:53",mood:"Alegre"),DemoTrack(id:3,title:"Vento leve",artist:"Aurora fictícia",duration:"2:37",mood:"Calmo"),DemoTrack(id:4,title:"Dias dourados",artist:"Estúdio Pixel",duration:"0:59",mood:"Alegre"),DemoTrack(id:5,title:"Chuva na janela",artist:"Luna fictícia",duration:"3:25",mood:"Calmo"),DemoTrack(id:6,title:"Pequenas estrelas",artist:"Aurora fictícia",duration:"1:45",mood:"Animado"),DemoTrack(id:7,title:"Horizonte",artist:"Estúdio Pixel",duration:"3:19",mood:"Alegre")]
private struct StatusMusicDemo:View{
    @Environment(\.pixelAccent) private var pixelGreen
    
    let onChoose:(String)->Void
    @State private var query=""
    @State private var category="Sugestões"
    @State private var favorites=Set<Int>()
    @State private var playing:Int?
    @State private var page=0
    @State private var mood="Todos"
    private var shown:[DemoTrack]{demoTracks.filter{t in (query.isEmpty || t.title.localizedCaseInsensitiveContains(query) || t.artist.localizedCaseInsensitiveContains(query)) && (category != "Favoritas" || favorites.contains(t.id)) && (mood=="Todos" || t.mood==mood)}}
    var body:some View{
        ScrollView{
            VStack(spacing:16){
                PixelSearchField(text:$query,placeholder:"Pesquisar músicas ou artistas",glass:true)
                ScrollView(.horizontal){HStack(spacing:8){ForEach(["Sugestões","Astral","Gênero","Favoritas"],id:\.self){c in Button{category=c;mood="Todos"}label:{Text(c).font(.system(size:15,weight:.semibold)).foregroundStyle(category==c ? Color.green.opacity(0.8):pixelMuted).padding(.horizontal,12).padding(.vertical,9).background(category==c ? Color.green.opacity(0.17):pixelCard,in:Capsule()).overlay{Capsule().strokeBorder(pixelInk.opacity(0.12))}}.buttonStyle(.plain)}}}.scrollIndicators(.hidden)
                if category=="Astral" || category=="Gênero"{HStack{ForEach(["Todos","Calmo","Animado","Alegre"],id:\.self){m in Button(m){mood=m}.foregroundStyle(mood==m ? pixelGreen:pixelMuted).font(.caption)}}}
                if category=="Sugestões" && query.isEmpty{TabView(selection:$page){ForEach(0..<5,id:\.self){i in row(demoTracks[i],featured:true).padding(12).background(storyColors[i].opacity(0.35),in:RoundedRectangle(cornerRadius:20)).tag(i)}}.tabViewStyle(.page(indexDisplayMode:.never)).frame(height:90);HStack(spacing:4){ForEach(0..<5,id:\.self){i in Circle().fill(page==i ? pixelGreen:pixelMuted).frame(width:6,height:6)}}}
                ForEach(shown){t in row(t,featured:false)}
                if shown.isEmpty{ContentUnavailableView("Nenhuma música",systemImage:"music.note")}
                Text("Catálogo ilustrativo • reprodução visual, sem áudio").font(.caption).foregroundStyle(pixelMuted)
            }.padding(16)
        }.scrollIndicators(.hidden).background(accountSheetBackground)
    }
    private func row(_ t:DemoTrack,featured:Bool)->some View{
        HStack(spacing:12){
            Button{playing=playing==t.id ? nil:t.id}label:{DemoTile(index:t.id,symbol:"music.note").frame(width:52,height:52).clipShape(RoundedRectangle(cornerRadius:7)).overlay{Image(systemName:playing==t.id ? "pause.fill":"play.fill").font(.system(size:20)).shadow(radius:4)}}.buttonStyle(.plain).accessibilityLabel(playing==t.id ? "Pausar prévia visual":"Prévia visual")
            VStack(alignment:.leading,spacing:3){Text(t.title).font(.system(size:16,weight:featured ? .semibold:.regular)).lineLimit(1);Text(t.artist+(featured ? "":" · "+t.duration)).font(.system(size:14)).foregroundStyle(pixelMuted).lineLimit(1)}
            Spacer(minLength:0)
            Button{if favorites.contains(t.id){favorites.remove(t.id)}else{favorites.insert(t.id)}}label:{Image(systemName:favorites.contains(t.id) ? "star.fill":"star").font(.system(size:22)).foregroundStyle(favorites.contains(t.id) ? .yellow:.white)}.buttonStyle(.plain)
            Button{onChoose(t.title)}label:{Image(systemName:"arrow.right").font(.system(size:22)).frame(width:39,height:39).background(pixelInk.opacity(0.10),in:Circle())}.buttonStyle(.plain)
        }.padding(.vertical,6)
    }
}

private struct StatusCameraFlow: View {
    let onPublish:(UpdateStory)->Void
    @State private var photo:Data?
    @State private var movie:PixelVideoMedia?
    var body:some View {
        if let movie{
            StatusComposerDemo(initialMode:"MÍDIA",video:movie,onPublish:onPublish)
        }else if let photo {
            StatusComposerDemo(initialMode:"MÍDIA",photo:photo,onPublish:onPublish)
        } else {
            PixelCameraCapture(dismissOnCapture:false,onVideo:{movie=$0},onPhoto:{photo=$0})
        }
    }
}

private struct StatusComposerDemo:View{
    @Environment(\.pixelAccent) private var pixelGreen
    
    @Environment(\.dismiss) private var dismiss
    let onPublish:(UpdateStory)->Void
    let media:Int?
    let mediaList:[Int]
    let layoutIndex:Int
    let groupDestination:String?
    @State private var mode:String
    @State private var realPhoto:Data?
    @State private var realMovie:PixelVideoMedia?
    @State private var pendingMovie:PixelVideoMedia?
    @State private var startVideo=false
    @State private var takingPhoto=false
    @State private var pendingPhoto:Data?
    @State private var text=""
    @State private var colorIndex=5
    @State private var fontIndex=0
    @State private var pickingColor=false
    @State private var pickingFont=false
    @State private var recording=false
    @State private var recorded=false
    @State private var seconds=0
    @State private var song:String?
    @State private var showMusic=false
    @State private var gallery=false
    @State private var cameraFlip=false
    @State private var flash=false
    @State private var editing=false
    @FocusState private var focused:Bool
    @Environment(\.scenePhase) private var composerScenePhase
    private var demoVoiceClockActive:Bool{recording && composerScenePhase == .active}
    init(initialMode:String,media:Int?=nil,mediaList:[Int]=[],layoutIndex:Int=0,song:String?=nil,photo:Data?=nil,video:PixelVideoMedia?=nil,groupDestination:String?=nil,onPublish:@escaping(UpdateStory)->Void){_mode=State(initialValue:initialMode);_realPhoto=State(initialValue:photo);_realMovie=State(initialValue:video);_editing=State(initialValue:photo != nil || video != nil);self.media=media;self.mediaList=mediaList;self.layoutIndex=layoutIndex;self.groupDestination=groupDestination;_song=State(initialValue:song);self.onPublish=onPublish}
    private var color:Color{statusTextColors[colorIndex%statusTextColors.count]}
    private var camera:Bool{mode=="VÍDEO"}
    private var controlForeground: Color { camera || mode=="MÍDIA" ? .white : statusForeground(colorIndex) }
    var body:some View{
        GeometryReader{g in ZStack(alignment:.top){
            if camera || mode=="MÍDIA"{
                Color.black.ignoresSafeArea()
                if mode=="MÍDIA"{mediaPreview.padding(.bottom,70)}else{ContentUnavailableView("Gravar vídeo",systemImage:"video.fill",description:Text("Abra a câmera para gravar um vídeo de até 2 minutos."))}
            }else{color.ignoresSafeArea()}
            VStack(spacing:14){
                HStack{
                    if pickingColor || pickingFont {Button("OK"){pickingColor=false;pickingFont=false}.foregroundStyle(.black).padding(.horizontal,13).padding(.vertical,9).background(.white,in:Capsule())}
                    else{PixelRoundButton(icon:"xmark",size:44,color:controlForeground,label:"Fechar"){if let realMovie{PixelVideoFiles.removeDraft(realMovie)};dismiss()}}
                    Spacer()
                    if mode=="TEXTO"{PixelRoundButton(icon:"textformat",size:44,glyph:18,color:controlForeground,label:"Fonte"){pickingFont.toggle();pickingColor=false;focused=false};PixelRoundButton(icon:"paintpalette",size:44,glyph:20,color:controlForeground,label:"Cor"){pickingColor.toggle();pickingFont=false;focused=false}}
                    else if mode=="VOZ"{PixelRoundButton(icon:"paintpalette",size:44,glyph:20,color:controlForeground,label:"Cor"){pickingColor.toggle()}}
                    else if camera{Color.clear.frame(width:44,height:44)}
                    else{PixelRoundButton(icon:"music.note",size:38,glyph:20,label:"Música"){showMusic=true};PixelRoundButton(icon:"textformat",size:38,glyph:20,label:"Legenda"){editing.toggle();focused=editing}}
                }.padding(.horizontal,16).padding(.top,6)
                Spacer(minLength:10)
                if mode=="TEXTO"{TextField("Digite seu status",text:$text,prompt:Text("Digite seu status").foregroundColor(statusForeground(colorIndex).opacity(0.85)),axis:.vertical).font(.system(size:29,weight:fontIndex%2==0 ? .medium:.bold,design:fontIndex%3==0 ? .default:fontIndex%3==1 ? .serif:.monospaced)).multilineTextAlignment(.center).lineLimit(3...8).foregroundStyle(statusForeground(colorIndex)).focused($focused).padding(22).frame(maxWidth:.infinity)}
                if mode=="VOZ"{HStack(spacing:10){OwnStatusAvatar(size:40);HStack(alignment:.center,spacing:2){ForEach(0..<32,id:\.self){n in Capsule().fill(statusForeground(colorIndex).opacity(recorded || recording ? 0.85:0.55)).frame(width:2,height:recorded || recording ? CGFloat(4+(n*7)%24):3)}};if recorded || recording{Text(String(format:"%d:%02d",seconds/60,seconds%60)).font(.caption).foregroundStyle(statusForeground(colorIndex))}}.padding(12).background(color,in:RoundedRectangle(cornerRadius:12)).overlay{RoundedRectangle(cornerRadius:12).strokeBorder(statusForeground(colorIndex).opacity(0.35))}}
                Spacer(minLength:10)
                if camera || mode=="VOZ" || song != nil {
                    Text(camera ? "Grave um vídeo pela câmera do iPhone":mode=="VOZ" ? "Voz demonstrativa • sem acesso ao microfone":"Música demonstrativa • sem áudio")
                        .font(.caption.weight(.medium)).foregroundStyle(.white)
                        .padding(.horizontal,12).padding(.vertical,7).background(.black.opacity(0.65),in:Capsule())
                }
                if let groupDestination {
                    Label("Status para "+groupDestination+" • prévia local",systemImage:"person.2")
                        .font(.caption.weight(.medium)).lineLimit(2)
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.white).padding(.horizontal,12).padding(.vertical,7)
                        .background(.black.opacity(0.65),in:Capsule())
                        .padding(.horizontal,16)
                }
                if let song{Label(song,systemImage:"music.note").font(.caption).foregroundStyle(controlForeground).padding(8).pixelGlass(Capsule())}
                if pickingColor{ScrollView(.horizontal){HStack(spacing:8){ForEach(statusTextColors.indices,id:\.self){i in Button{colorIndex=i}label:{Circle().fill(statusTextColors[i]).frame(width:34,height:34).overlay{Circle().strokeBorder(.white.opacity(0.35),lineWidth:1);if colorIndex==i{Image(systemName:"checkmark").foregroundStyle(statusForeground(i))}}.frame(width:44,height:44).contentShape(Rectangle())}.buttonStyle(.plain).accessibilityLabel("Cor \(i+1)").accessibilityAddTraits(colorIndex==i ? .isSelected : [])}}.padding(.horizontal,16)}.scrollIndicators(.hidden)}
                if pickingFont{ScrollView(.horizontal){HStack(spacing:8){ForEach(0..<9,id:\.self){i in Button{fontIndex=i}label:{Text("Aa").font(.system(size:17,weight:i%2==0 ? .bold:.regular,design:i%3==0 ? .default:i%3==1 ? .serif:.monospaced)).foregroundStyle(i==fontIndex ? .black:.white).frame(width:34,height:34).background(i==fontIndex ? .white:.black.opacity(0.15),in:Circle())}.buttonStyle(.plain)}}.padding(.horizontal,16)}.scrollIndicators(.hidden)}
                if camera {
                    AccountPill(text:"Gravar vídeo"){pendingPhoto=nil;pendingMovie=nil;startVideo=true;takingPhoto=true}
                    AccountPill(text:"Escolher foto ou vídeo"){gallery=true}
                }
                if mode=="MÍDIA" && editing{TextField("Adicionar legenda",text:$text).focused($focused).padding(12).pixelGlass(Capsule()).padding(.horizontal,16)}
                HStack(spacing:15){
                    ForEach(["VÍDEO","FOTO","TEXTO","VOZ"],id:\.self){m in Button{
                        focused=false;pickingColor=false;pickingFont=false
                        if m=="FOTO" || m=="VÍDEO"{pendingPhoto=nil;pendingMovie=nil;startVideo=m=="VÍDEO";takingPhoto=true}
                        else{if let realMovie{PixelVideoFiles.removeDraft(realMovie)};realMovie=nil;mode=m;recording=false;realPhoto=nil}
                    }label:{Text(m).font(.system(size:12,weight:.semibold)).foregroundStyle(mode==m || (m=="FOTO" && mode=="MÍDIA" && realPhoto != nil) ? .yellow:.white)}.buttonStyle(.plain)}
                    Spacer(minLength:0)
                    if mode=="VOZ"{PixelRoundButton(icon:recording ? "stop.fill":recorded ? "paperplane.fill":"mic.fill",size:38,glyph:19,color:pixelAccentActionIconInk,tint:pixelGreen,label:recording ? "Parar gravação fictícia":recorded ? (groupDestination == nil ? "Publicar status fictício" : "Salvar status local do grupo"):"Gravar voz fictícia"){if recorded{publish()}else if recording{recording=false;recorded=true}else{seconds=0;recording=true}}}
                    else if mode=="TEXTO" || mode=="MÍDIA"{PixelRoundButton(icon:"paperplane.fill",size:38,glyph:19,color:pixelAccentActionIconInk,tint:pixelGreen,label:groupDestination == nil ? "Salvar status local" : "Salvar status local do grupo"){publish()}.disabled(mode=="TEXTO" && text.isEmpty && song==nil)}
                }.padding(.horizontal,18).frame(minHeight:52).background(.black.opacity(0.65))
            }
        }}.sheet(isPresented:$showMusic){StatusMusicDemo{song=$0;showMusic=false}.presentationCornerRadius(38).presentationDragIndicator(.visible)}
        .fullScreenCover(isPresented:$takingPhoto,onDismiss:{
            if let movie=pendingMovie{
                if let realMovie{PixelVideoFiles.removeDraft(realMovie)}
                realMovie=movie;pendingMovie=nil;realPhoto=nil;mode="MÍDIA";editing=true
            }else if let data=pendingPhoto{
                if let realMovie{PixelVideoFiles.removeDraft(realMovie)}
                realMovie=nil;realPhoto=data;pendingPhoto=nil;mode="MÍDIA";editing=true
            }
        }){
            PixelCameraCapture(startVideo:startVideo,onVideo:{pendingMovie=$0},onPhoto:{pendingPhoto=$0})
        }
        .fullScreenCover(isPresented:$gallery){AnyView(StatusGalleryDemo(onPublish:{s in onPublish(s);dismiss()},groupDestination:groupDestination))}
        .task(id:demoVoiceClockActive){
            while !Task.isCancelled && demoVoiceClockActive{
                do{try await Task.sleep(for:.seconds(1),tolerance:.milliseconds(50))}catch{return}
                guard !Task.isCancelled,demoVoiceClockActive else{return}
                seconds+=1
            }
        }
    }
    @ViewBuilder private var mediaPreview:some View{
        if let movie=realMovie{PixelMoviePlayer(media:movie)}
        else if let data=realPhoto,let image=UIImage(data:data) {
            Image(uiImage:image).resizable().scaledToFit().frame(maxWidth:.infinity,maxHeight:.infinity)
        } else if mediaList.count>1{
            if layoutIndex==2 && mediaList.count>=3{VStack(spacing:2){DemoTile(index:mediaList[0]);HStack(spacing:2){DemoTile(index:mediaList[1]);DemoTile(index:mediaList[2])}}}
            else if layoutIndex==1 || layoutIndex==3{VStack(spacing:2){ForEach(mediaList.prefix(layoutIndex==1 ? 3:2),id:\.self){DemoTile(index:$0)}}}
            else{GeometryReader{g in LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:2),count:2),spacing:2){ForEach(mediaList,id:\.self){i in DemoTile(index:i).frame(height:g.size.height/CGFloat(max(1,(mediaList.count+1)/2)))}}}
            }
        }else{DemoTile(index:media ?? 0)}
    }
    private func publish(){
        let movie=mode=="MÍDIA" ? realMovie:nil
        let photo = mode=="MÍDIA" ? realPhoto ?? movie?.thumbnail : nil
        let caption = photo != nil || movie != nil ? text.trimmingCharacters(in:.whitespacesAndNewlines) : mode=="VOZ" ? "Áudio de demonstração":text.isEmpty ? song ?? "Minha atualização":text
        onPublish(UpdateStory(id:0,name:"Meu status",time:"agora",symbol:mode=="VOZ" ? "waveform":mode=="TEXTO" ? "textformat":movie != nil ? "video.fill":photo != nil ? "camera.fill":demoMedia[(media ?? 0)%demoMedia.count],color:colorIndex,caption:caption,isText:mode=="TEXTO",mediaIndices:photo == nil && movie == nil ? mediaList : [],photoJPEG:photo,videoMedia:movie))
        dismiss()
    }
}
