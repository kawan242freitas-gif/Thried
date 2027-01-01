import SwiftUI
import UIKit
import Combine
import AVFoundation

// General search also provides the secret-folder entry. A valid secret takes
// precedence over every other result; ordinary lookup never includes locked data.
private enum SearchMediaKind:String,CaseIterable,Identifiable,Hashable {
    case image,gif,link,video,document,voice,poll,event
    var id:String{rawValue}
    var isGallery:Bool{self == .image || self == .gif || self == .video}
    var title:String{
        switch self{
        case .image:return "Fotos"
        case .gif:return "GIFs"
        case .link:return "Links"
        case .video:return "Vídeos"
        case .document:return "Documentos"
        case .voice:return "Áudio"
        case .poll:return "Enquetes"
        case .event:return "Eventos"
        }
    }
    func includes(_ message:Message)->Bool{
        let type=message.kind ?? ""
        switch self{
        case .image:return ["image","photo"].contains(type) || (message.albumMedia ?? []).contains(where:{!$0.isVideo})
        case .video:return type=="video" || (message.albumMedia ?? []).contains(where:{$0.isVideo})
        case .link:return !pixelMessageLinks(message).isEmpty
        case .document:return ["document","file"].contains(type)
        case .voice:return ["voice","audio"].contains(type)
        default:return type==rawValue
        }
    }
}

// Eight original vector outlines, drawn at the reference's approximately 26pt
// size. No photographs or identifiers from the supplied print are embedded.
private struct SearchMediaGlyph:View {
    let kind:SearchMediaKind
    var color:Color
    var size:CGFloat=26
    var body:some View{
        Canvas{context,bounds in
            var g=context;g.scaleBy(x:bounds.width/28,y:bounds.height/28)
            let style=StrokeStyle(lineWidth:1.55,lineCap:.round,lineJoin:.round)
            func stroke(_ p:Path){g.stroke(p,with:.color(color),style:style)}
            func rounded(_ x:CGFloat,_ y:CGFloat,_ w:CGFloat,_ h:CGFloat,_ r:CGFloat){stroke(Path(roundedRect:CGRect(x:x,y:y,width:w,height:h),cornerRadius:r))}
            func line(_ points:[CGPoint],closed:Bool=false){guard let first=points.first else{return};var p=Path();p.move(to:first);for point in points.dropFirst(){p.addLine(to:point)};if closed{p.closeSubpath()};stroke(p)}
            func point(_ x:CGFloat,_ y:CGFloat)->CGPoint{CGPoint(x:x,y:y)}
            func ellipse(_ x:CGFloat,_ y:CGFloat,_ w:CGFloat,_ h:CGFloat){stroke(Path(ellipseIn:CGRect(x:x,y:y,width:w,height:h)))}
            switch kind{
            case .image:
                var p=Path();p.move(to:point(5,6));p.addLine(to:point(7,6));p.addLine(to:point(9,3.5));p.addQuadCurve(to:point(19,3.5),control:point(14,0));p.addLine(to:point(21,6));p.addLine(to:point(23,6));p.addQuadCurve(to:point(27,10),control:point(27,6));p.addLine(to:point(27,21));p.addQuadCurve(to:point(23,25),control:point(27,25));p.addLine(to:point(5,25));p.addQuadCurve(to:point(1,21),control:point(1,25));p.addLine(to:point(1,10));p.addQuadCurve(to:point(5,6),control:point(1,6));p.closeSubpath();stroke(p);ellipse(8,8.5,12,12)
            case .gif:
                rounded(1,4,26,20,4);g.draw(Text("GIF").font(.system(size:10,weight:.bold)).foregroundColor(color),at:point(14,14))
            case .link:
                ellipse(1.5,1.5,25,25);line([point(8,20),point(12,11),point(21,7),point(17,16)],closed:true);line([point(12,11),point(17,16)])
            case .video:
                rounded(1,5,18,18,4.5);var p=Path();p.move(to:point(19,11));p.addLine(to:point(24,7));p.addQuadCurve(to:point(27,8),control:point(27,5));p.addLine(to:point(27,20));p.addQuadCurve(to:point(24,21),control:point(27,23));p.addLine(to:point(19,17));stroke(p)
            case .document:
                var p=Path();p.move(to:point(7,2));p.addLine(to:point(16,2));p.addLine(to:point(24,10));p.addLine(to:point(24,23));p.addQuadCurve(to:point(21,26),control:point(24,26));p.addLine(to:point(7,26));p.addQuadCurve(to:point(4,23),control:point(4,26));p.addLine(to:point(4,5));p.addQuadCurve(to:point(7,2),control:point(4,2));p.closeSubpath();stroke(p);line([point(16,2),point(16,10),point(24,10)])
            case .voice:
                var p=Path();p.move(to:point(8,22));p.addLine(to:point(8,6));p.addQuadCurve(to:point(10,4),control:point(8,4));p.addLine(to:point(23,1.5));p.addQuadCurve(to:point(24,3),control:point(24,1));p.addLine(to:point(24,19));stroke(p)
                line([point(8,11),point(24,7.5)]);ellipse(2,19,6,6);ellipse(18,16,6,6)
            case .poll:
                rounded(4,4,18,4,1);rounded(4,11,22,4,1);rounded(4,18,13,4,1)
            case .event:
                let box=Path(roundedRect:CGRect(x:3.5,y:4,width:21,height:20),cornerRadius:3.3);g.fill(box,with:.color(color))
                g.fill(Path(roundedRect:CGRect(x:7,y:9,width:14,height:11),cornerRadius:1.5),with:.color(.black))
                for row in 0..<3{for col in 0..<3{
                    let dot=Path(ellipseIn:CGRect(x:8.5+CGFloat(col)*4,y:10.5+CGFloat(row)*3,width:1.6,height:1.6));g.fill(dot,with:.color(color))
                }}
            }
        }.frame(width:size,height:size).accessibilityHidden(true)
    }
}
private struct SearchInsertArrow:View {
    var color:Color
    var body:some View{
        Canvas{g,b in
            let sx=b.width/18,sy=b.height/18
            func p(_ x:CGFloat,_ y:CGFloat)->CGPoint{CGPoint(x:x*sx,y:y*sy)}
            var arrow=Path();arrow.move(to:p(12,12));arrow.addLine(to:p(6,6));arrow.addLine(to:p(6,11));arrow.move(to:p(6,6));arrow.addLine(to:p(11,6))
            let line=StrokeStyle(lineWidth:1.3,lineCap:.round,lineJoin:.round)
            g.stroke(Path(ellipseIn:CGRect(x:0.8*sx,y:0.8*sy,width:16.4*sx,height:16.4*sy)),with:.color(color),style:line)
            g.stroke(arrow,with:.color(color),style:line)
        }.frame(width:18,height:18).accessibilityHidden(true)
    }
}
private struct GlobalSearchRoute:Hashable,Identifiable{
    let conversationID:UUID
    var messageID:UUID?=nil
    var id:UUID{messageID ?? conversationID}
}

struct LockedChatSearchView:View {
    @EnvironmentObject private var model:PixelStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.pixelAccent) private var accent
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var focused:Bool
    @AppStorage("pixel.search.recentChats") private var recentData=Data()
    @AppStorage("pixel.search.recentInitialized") private var recentInitialized=false
    @State private var query=""
    @State private var openLocked=false
    @State private var selected:GlobalSearchRoute?
    @State private var mediaKind:SearchMediaKind?
    @State private var assistant=false
    @State private var openedOnce=false
    @State private var galleryCaptions=false
    @State private var mediaViewer:Hit?
    @State private var galleryTop:UUID?
    @State private var restoreGalleryID:UUID?
    @State private var playingVoice:UUID?
    @State private var voiceProgress:[UUID:Double]=[:]
    @State private var voicePlayer:AVAudioPlayer?
    @State private var voiceSessionActive=false
    @State private var voicePlaybackError=false
    private var voiceClockActive:Bool{scenePhase == .active && playingVoice != nil}
    private var richFilter:Bool{mediaKind == .link || mediaKind == .document || mediaKind == .voice || mediaKind == .poll || mediaKind == .event}
    private var filterEmpty:Bool{mediaKind != nil && messages.isEmpty && !secretMatches}
    private var galleryActive:Bool{mediaKind?.isGallery==true && !secretMatches}
    private var accessible:[Conversation]{model.pinnedFirst(model.conversations.filter{$0.locked != true})}
    private var secretMatches:Bool{!query.isEmpty && PixelLockSecret.matches(query)}
    private var recent:[Conversation]{
        let ids=(try? JSONDecoder().decode([UUID].self,from:recentData)) ?? []
        return ids.compactMap{model.chat($0)}.filter{$0.locked != true}
    }
    private var searchText:String{query.trimmingCharacters(in:.whitespacesAndNewlines)}
    private var matched:[Conversation]{
        guard !searchText.isEmpty else{return []}
        let digits=searchText.filter(\.isNumber)
        return accessible.filter{c in
            c.title.localizedCaseInsensitiveContains(searchText) ||
            (c.phone?.localizedCaseInsensitiveContains(searchText) ?? false) ||
            (c.username?.localizedCaseInsensitiveContains(searchText) ?? false) ||
            (!digits.isEmpty && searchText.allSatisfy({$0.isNumber || "+-() ".contains($0)}) && (c.phone?.filter(\.isNumber).contains(digits) ?? false))
        }
    }
    private struct Hit:Identifiable{
        let conversation:Conversation
        let message:Message
        var id:UUID{message.id}
    }
    /// One query and history revision at a time. The cache is private to this
    /// screen; a conversation lock/edit immediately invalidates all hits.
    private final class ResultCache {
        private var query:String?
        private var revision:UUID?
        private var all:[Hit]=[]
        private var buckets:[SearchMediaKind:[Hit]]=[:]
        func clear(){query=nil;revision=nil;all=[];buckets=[:]}
        func prepare(needle:String,revision newRevision:UUID,chats: @autoclosure ()->[Conversation]){
            guard query != needle || revision != newRevision else{return}
            clear();query=needle;revision=newRevision
            for c in chats() where c.locked != true{
                for m in c.messages{
                    let textMatches=needle.isEmpty || m.text.localizedCaseInsensitiveContains(needle) || (m.transcript?.localizedCaseInsensitiveContains(needle) ?? false) || (m.quotedText?.localizedCaseInsensitiveContains(needle) ?? false) || (m.linkMetadata?.title?.localizedCaseInsensitiveContains(needle) ?? false) || (m.linkMetadata?.summary?.localizedCaseInsensitiveContains(needle) ?? false) || (m.documentMetadata?.fileName.localizedCaseInsensitiveContains(needle) ?? false) || (m.pollMetadata?.question.localizedCaseInsensitiveContains(needle) ?? false) || (m.pollMetadata?.options.contains(where:{$0.localizedCaseInsensitiveContains(needle)}) ?? false) || (m.eventMetadata?.title.localizedCaseInsensitiveContains(needle) ?? false)
                    if textMatches{all.append(Hit(conversation:c,message:m))}
                }
            }
            all.sort{$0.message.date>$1.message.date}
        }
        func hits(_ kind:SearchMediaKind?)->[Hit]{
            guard let kind else{return query?.isEmpty == false ? all:[]}
            if let saved=buckets[kind]{return saved}
            let result=all.filter{kind.includes($0.message)}
            buckets[kind]=result;return result
        }
    }
    @State private var resultCache=ResultCache()
    private func hits(kind:SearchMediaKind?)->[Hit]{
        guard !secretMatches else{resultCache.clear();return []}
        if searchText.isEmpty && kind==nil{return []}
        resultCache.prepare(needle:searchText,revision:model.historyRevision,chats:accessible)
        return resultCache.hits(kind)
    }
    private var messages:[Hit]{hits(kind:mediaKind)}
    private var visibleMedia:[SearchMediaKind]{
        if searchText.isEmpty{return SearchMediaKind.allCases}
        return SearchMediaKind.allCases.filter{!hits(kind:$0).isEmpty}
    }
    private var headerColor:Color{accountSheetCard}
    var body:some View {
        VStack(spacing:0){
            header
            ScrollViewReader{reader in
            ScrollView{
                LazyVStack(alignment:.leading,spacing:0,pinnedViews:[.sectionHeaders]){
                    if secretMatches {secretResult}
                    else{
                        if searchText.isEmpty && mediaKind==nil && !recent.isEmpty{recentSection}
                        if mediaKind==nil {
                            if !visibleMedia.isEmpty {
                                if searchText.isEmpty{Text("Mídia").font(.title2.weight(.semibold)).padding(.horizontal,16).padding(.top,recent.isEmpty ? 20:29).padding(.bottom,10)}
                                ForEach(visibleMedia){item in
                                    mediaRow(item)
                                    if item != visibleMedia.last{Rectangle().fill(pixelDivider).frame(height:1/UIScreen.main.scale).padding(.horizontal,16)}
                                }
                            }
                        }
                        if mediaKind==nil && !matched.isEmpty{
                            Text("Conversas").font(.title3.weight(.semibold)).padding(16)
                            ForEach(matched){c in Button{open(c)}label:{ConversationRow(chat:c)}.buttonStyle(.plain);Rectangle().fill(pixelDivider).frame(height:0.5).padding(.leading,84).padding(.trailing,16)}
                        }
                        if filterEmpty { EmptyView() }
                        else if galleryActive { galleryResults }
                        else if richFilter { richResults }
                        else if !searchText.isEmpty || mediaKind != nil{resultSection}
                    }
                }.padding(.bottom,galleryActive && !focused ? 58:18)
            }.coordinateSpace(name:"global-search-scroll").scrollIndicators(.hidden).scrollDismissesKeyboard(.interactively)
                .onPreferenceChange(GalleryTopPreference.self){values in
                    if let top=values.filter({$0.y >= -80}).min(by:{abs($0.y)<abs($1.y)}){galleryTop=top.id}
                }
                .overlay{if filterEmpty{Text("Nenhum resultado").font(.body.weight(.semibold)).foregroundStyle(pixelMuted).frame(maxWidth:.infinity,maxHeight:.infinity).offset(y:-12).allowsHitTesting(false)}}
                .overlay(alignment:.bottom){if galleryActive && !focused && !filterEmpty{galleryFooter}}
                .onChange(of:galleryCaptions){_,_ in
                    if let id=restoreGalleryID{
                        DispatchQueue.main.async{reader.scrollTo(id,anchor:.top);restoreGalleryID=nil}
                    }
                }
            }
        }.background(pixelBackground.ignoresSafeArea()).toolbar(.hidden,for:.navigationBar).toolbar(.hidden,for:.tabBar)
            .navigationDestination(isPresented:$openLocked){LockedChatsView(authorized:true)}
            .navigationDestination(item:$selected){route in ChatView(id:route.conversationID,initialMessageID:route.messageID)}
            .sheet(item:$mediaViewer){hit in
                SearchMediaPreview(conversation:hit.conversation,message:hit.message){
                    mediaViewer=nil
                    DispatchQueue.main.asyncAfter(deadline:.now()+0.25){open(hit.conversation,messageID:hit.message.id)}
                }
            }
            .onAppear{
                if !recentInitialized {
                    if recentData.isEmpty {
                        // Representative local demo history only once; clear stays cleared.
                        let demo=accessible.filter{$0.isPerson && !$0.title.hasPrefix("Minhas notas")}.prefix(4).map(\.id)
                        recentData=(try? JSONEncoder().encode(demo)) ?? Data()
                    }
                    recentInitialized=true
                }
                if !openedOnce{openedOnce=true;DispatchQueue.main.asyncAfter(deadline:.now()+0.1){focused=true}}
            }
            .task(id:voiceClockActive){
                guard voiceClockActive else{return}
                while !Task.isCancelled && voiceClockActive{
                    do{try await Task.sleep(for:.milliseconds(200),tolerance:.milliseconds(20))}catch{return}
                    guard !Task.isCancelled,voiceClockActive else{return}
                    advanceVoice()
                }
            }
            .onChange(of:mediaKind){_,_ in stopVoice()}
            .onChange(of:query){_,_ in stopVoice()}
            .onDisappear{stopVoice();resultCache.clear()}
            .onChange(of:scenePhase){_,phase in if phase != .active{stopVoice();resultCache.clear()};if phase == .background && secretMatches{query="";focused=false}}
            .onReceive(NotificationCenter.default.publisher(for:AVAudioSession.interruptionNotification)){notification in
                if let raw=notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                   AVAudioSession.InterruptionType(rawValue:raw) == .began {stopVoice()}
            }
            .alert("Áudio indisponível",isPresented:$voicePlaybackError){Button("OK",role:.cancel){}}message:{Text("Não foi possível reproduzir esta gravação local.")}
            .alert("Pixel AI",isPresented:$assistant){Button("OK",role:.cancel){}}message:{Text("Assistente ainda não conectado nesta versão local.")}
    }
    private var header:some View{
        HStack(spacing:12){
            Button{stopVoice();query="";focused=false;dismiss()}label:{
                PixelControlGlyph(name:"chevron.left",size:22,color:pixelInk).frame(width:36,height:44)
            }.buttonStyle(.plain).accessibilityLabel("Voltar")
            HStack(spacing:10){
                PixelControlGlyph(name:"magnifyingglass",size:19,color:pixelMuted)
                if let mediaKind{
                    HStack(spacing:4){
                        if mediaKind == .image{Image(systemName:"camera.fill").font(.system(size:13,weight:.semibold))}
                        else if mediaKind == .gif{PixelGIFBadge(fill:.black,ink:.white,size:7)}
                        else if mediaKind == .video{Image(systemName:"video.fill").font(.system(size:13,weight:.semibold))}
                        else if mediaKind == .document{Image(systemName:"doc.fill").font(.system(size:13,weight:.semibold))}
                        else if mediaKind == .voice{SelectedAudioGlyph().frame(width:15,height:15)}
                        else if mediaKind == .link{Image(systemName:"safari.fill").font(.system(size:15,weight:.semibold))}
                        else if mediaKind == .poll{SelectedPollGlyph().frame(width:15,height:15)}
                        else{SelectedEventGlyph().frame(width:15,height:15)}
                        Text(mediaKind.title).font(.system(size:16,weight:.semibold)).lineLimit(1)
                    }.foregroundStyle(.black).padding(.horizontal,8).frame(height:24).background(.white,in:Capsule())
                        .accessibilityLabel("Filtro "+mediaKind.title)
                }
                TextField(mediaKind==nil ? "Pergunte à Pixel AI ou pesquise":"",text:$query).font(.system(size:17,weight:.medium)).focused($focused).textInputAutocapitalization(.never).autocorrectionDisabled().submitLabel(.search)
                    .onSubmit{focused=false}
                if !query.isEmpty && !secretMatches && mediaKind==nil{
                    Button{assistant=true}label:{HStack(spacing:4){PixelFlower().scaleEffect(0.45).frame(width:16,height:16);Text("Perguntar").font(.caption.weight(.medium)).foregroundStyle(.white)}.padding(.horizontal,8).padding(.vertical,6).background(.black,in:Capsule())}.buttonStyle(.plain)
                }
                if !query.isEmpty || mediaKind != nil{
                    Button{
                        if !query.isEmpty{query=""}
                        else{mediaKind=nil;galleryCaptions=false;galleryTop=nil}
                        focused=false
                    }label:{Image(systemName:"xmark.circle.fill").foregroundStyle(pixelMuted).frame(width:24,height:44)}
                        .buttonStyle(.plain).accessibilityLabel("Limpar pesquisa ou filtro")
                }
            }.padding(.horizontal,13).frame(minHeight:44).background(pixelSurface(0.22),in:Capsule())
        }.padding(.leading,8).padding(.trailing,16).padding(.bottom,10).background(headerColor.ignoresSafeArea(edges:.top))
    }
    private var recentSection:some View {
        VStack(alignment:.leading,spacing:16){
            HStack{
                Text("Pesquisas recentes").font(.title3.weight(.semibold))
                Spacer(minLength:8)
                Button("Limpar tudo"){recentData=Data()}.font(.subheadline.weight(.semibold))
                    .padding(.horizontal,12).frame(minHeight:30).background(pixelSurface(0.13),in:Capsule()).buttonStyle(.plain)
            }
            GeometryReader{geo in
                ScrollView(.horizontal){
                    HStack(alignment:.top,spacing:8){
                        ForEach(recent){c in Button{open(c)}label:{
                            VStack(spacing:8){
                                Avatar(initials:c.initials,color:c.color,size:64,photoJPEG:c.groupPreferences?.photoJPEG)
                                Text(c.title).font(.subheadline).lineLimit(2).multilineTextAlignment(.center)
                                    .frame(maxWidth:.infinity,alignment:.top)
                            }.frame(width:max(76,(geo.size.width-24)/4),alignment:.top)
                        }.buttonStyle(.plain)}
                    }
                }.scrollIndicators(.hidden)
            }.frame(height:typeSize.isAccessibilitySize ? 142:112)
        }.padding(.horizontal,16).padding(.top,10)
    }
    private func mediaRow(_ item:SearchMediaKind)->some View{
        Button{
            mediaKind=item;galleryCaptions=false;galleryTop=nil;focused=false
        }label:{
            HStack(spacing:17){
                SearchMediaGlyph(kind:item,color:accent)
                Text(item.title).font(.body)
                Spacer()
                SearchInsertArrow(color:pixelMuted)
            }.padding(.horizontal,16).frame(minHeight:45).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel("Pesquisar "+item.title)
    }
    private var secretResult:some View{
        Button{
            stopVoice();query="";mediaKind=nil;focused=false;openLocked=true
        }label:{
            HStack(spacing:16){LockChatGlyph().stroke(pixelMuted,style:StrokeStyle(lineWidth:1.5,lineCap:.round,lineJoin:.round)).frame(width:20,height:20).frame(width:44);Text("Conversas trancadas").font(.body.weight(.semibold));Spacer()}.foregroundStyle(pixelMuted).padding(.horizontal,16).frame(minHeight:51).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
    private struct MediaMonth:Identifiable{
        let month:Date
        let hits:[Hit]
        var id:Date{month}
    }
    private var mediaMonths:[MediaMonth]{
        let groups=Dictionary(grouping:messages){hit in Calendar.current.dateInterval(of:.month,for:hit.message.date)?.start ?? hit.message.date}
        return groups.keys.sorted(by:>).map{month in MediaMonth(month:month,hits:groups[month] ?? [])}
    }
    private func monthTitle(_ month:Date)->String{
        let formatter=DateFormatter();formatter.locale=Locale(identifier:"pt_BR");formatter.dateFormat="MMM 'de' yyyy"
        return formatter.string(from:month)
    }
    private var galleryResults:some View{
        VStack(alignment:.leading,spacing:0){
            if messages.isEmpty {
                VStack(spacing:10){
                    Image(systemName:"photo.on.rectangle").font(.system(size:42,weight:.light)).foregroundStyle(pixelMuted)
                    Text("Nenhum resultado").font(.headline)
                    Text("As mídias das conversas locais aparecem aqui.").font(.subheadline).foregroundStyle(pixelMuted)
                }.frame(maxWidth:.infinity).padding(.vertical,64).padding(.horizontal,20)
            }else if mediaKind == .gif {
                // GIFs are an ungrouped result stream; the grid starts directly
                // below the search header and uses landscape 3:2 tiles.
                if galleryCaptions{
                    Text("Resultados").font(.title2.weight(.semibold)).padding(.horizontal,16).padding(.top,26).padding(.bottom,10)
                }
                galleryItems(messages,columns:2,ratio:3.0/2.0,showGridBadge:false)
            }else{
                ForEach(mediaMonths){section in
                    Text(monthTitle(section.month)).font(.title2.weight(.semibold)).padding(.horizontal,16).padding(.top,22).padding(.bottom,13)
                    galleryItems(section.hits,columns:3,ratio:1,showGridBadge:true)
                }
            }
        }
    }
    @ViewBuilder private func galleryItems(_ items:[Hit],columns:Int,ratio:CGFloat,showGridBadge:Bool)->some View{
        if galleryCaptions{
            LazyVStack(spacing:0){
                ForEach(items){hit in
                    Button{mediaViewer=hit}label:{galleryCaptionRow(hit)}.buttonStyle(.plain)
                        .id(hit.id).background(GalleryPositionReader(id:hit.id))
                    Rectangle().fill(pixelDivider).frame(height:1/UIScreen.main.scale).padding(.horizontal,16)
                }
            }
        }else{
            LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:2),count:columns),spacing:2){
                ForEach(items){hit in
                    Button{mediaViewer=hit}label:{
                        GalleryThumbnail(message:hit.message,cornerRadius:0,showTypeBadge:showGridBadge).aspectRatio(ratio,contentMode:.fit)
                    }.buttonStyle(.plain).id(hit.id).background(GalleryPositionReader(id:hit.id))
                        .accessibilityLabel(hit.conversation.title+", "+chatMessageSnippet(hit.message))
                }
            }
        }
    }
    private func galleryCaptionRow(_ hit:Hit)->some View{
        HStack(alignment:.top,spacing:12){
            VStack(alignment:.leading,spacing:4){
                Text(hit.conversation.title).font(.body.weight(.semibold)).lineLimit(2)
                HStack(spacing:4){
                    if hit.message.mine{Text("Você:")}
                    if hit.message.kind=="gif"{PixelGIFBadge(fill:pixelMuted,ink:.black,size:9)}
                    else{Image(systemName:hit.message.kind=="video" ? "video.fill":"camera.fill").font(.system(size:14,weight:.medium))}
                    Text(chatMessageSnippet(hit.message))
                }.font(.subheadline).foregroundStyle(pixelMuted)
                if !hit.message.text.isEmpty{Text(hit.message.text).font(.subheadline).foregroundStyle(pixelMuted).lineLimit(2)}
            }.frame(maxWidth:.infinity,alignment:.leading)
            GalleryThumbnail(message:hit.message,cornerRadius:7).frame(width:73,height:73)
        }.padding(.horizontal,16).padding(.vertical,12).frame(minHeight:100).contentShape(Rectangle())
    }
    private var galleryFooter:some View{
        VStack(spacing:0){
            Rectangle().fill(pixelDivider).frame(height:0.5)
            Button{
                restoreGalleryID=galleryTop == messages.first?.id ? nil:galleryTop
                withAnimation(reduceMotion ? nil:.easeInOut(duration:0.20)){galleryCaptions.toggle()}
            }label:{
                Text(galleryCaptions ? "Visualizar em grade":"Exibir legendas")
                    .font(.body.weight(.medium)).foregroundStyle(accent).frame(maxWidth:.infinity,minHeight:48)
            }.buttonStyle(.plain)
        }.background{Rectangle().fill(.ultraThinMaterial).ignoresSafeArea(edges:.bottom)}
    }
    // Rich results use the parent LazyVStack's pinned Section headers.
    // The translucent month header naturally overlays rows during scrolling.
    @ViewBuilder private var richResults:some View{
        if mediaKind == .poll || mediaKind == .event{
            Text("Resultados").font(.title2.weight(.semibold)).padding(.horizontal,16).padding(.top,24).padding(.bottom,12)
            ForEach(messages){hit in richRow(hit);if hit.id != messages.last?.id{richDivider}}
        }else{
            ForEach(mediaMonths){month in
                Section{
                    ForEach(month.hits){hit in richRow(hit);if hit.id != month.hits.last?.id{richDivider}}
                }header:{
                    Text(monthTitle(month.month)).font(.title2.weight(.semibold))
                        .frame(maxWidth:.infinity,alignment:.leading)
                        .padding(.horizontal,16).padding(.top,24).padding(.bottom,14)
                        .background{PixelHeaderBackdropSurface()}
                }
            }
        }
    }
    private var richDivider:some View{Rectangle().fill(pixelDivider).frame(height:1/UIScreen.main.scale).padding(.horizontal,16)}
    private func dateLabel(_ date:Date)->String{
        let cal=Calendar.current
        let formatter=DateFormatter();formatter.locale=Locale(identifier:"pt_BR")
        if cal.isDateInToday(date){formatter.dateFormat="HH:mm";return formatter.string(from:date)}
        if cal.isDateInYesterday(date){return "Ontem"}
        if let days=cal.dateComponents([.day],from:cal.startOfDay(for:date),to:cal.startOfDay(for:Date())).day,days>=0 && days<7{formatter.dateFormat="EEEE";return formatter.string(from:date)}
        formatter.dateFormat="dd/MM/yyyy";return formatter.string(from:date)
    }
    private func richRow(_ hit:Hit)->some View{
        VStack(alignment:.leading,spacing:9){
            Button{open(hit.conversation,messageID:hit.message.id)}label:{
                VStack(alignment:.leading,spacing:3){
                    HStack(alignment:.firstTextBaseline){
                        Text(hit.conversation.title.hasPrefix("Minhas notas") ? "Você":hit.conversation.title).font(.body.weight(.semibold)).lineLimit(1)
                        Spacer(minLength:10)
                        Text(dateLabel(hit.message.date)).font(.subheadline).foregroundStyle(pixelMuted).lineLimit(1)
                    }
                    if mediaKind == .link{
                        Text((hit.message.mine ? "Você: ":"")+hit.message.text).font(.subheadline).foregroundStyle(pixelMuted).lineLimit(2)
                    }else if hit.message.mine || !hit.message.text.isEmpty{
                        HStack(spacing:4){
                            if hit.message.mine{Text("Você:")}
                            if mediaKind == .document{Image(systemName:"doc.fill");Text("Documento")}
                            else if mediaKind == .voice{Image(systemName:"mic.fill");Text("Mensagem de voz ("+chatDuration(hit.message.duration)+")")}
                            else if mediaKind == .poll{SelectedPollGlyph().frame(width:14,height:14);Text("Enquete")}
                            else if mediaKind == .event{Image(systemName:"calendar");Text("Evento")}
                        }.font(.subheadline).foregroundStyle(pixelMuted).lineLimit(1)
                    }
                }.frame(maxWidth:.infinity,alignment:.leading).contentShape(Rectangle())
            }.buttonStyle(.plain)
            if mediaKind == .link{
                ForEach(pixelMessageLinks(hit.message),id:\.absoluteString){url in
                    Button{open(hit.conversation,messageID:hit.message.id)}label:{SearchLinkCard(message:hit.message,url:url)}.buttonStyle(.plain)
                }
            }else if mediaKind == .document{
                Button{open(hit.conversation,messageID:hit.message.id)}label:{SearchDocumentCard(message:hit.message)}.buttonStyle(.plain)
            }else if mediaKind == .voice{
                SearchVoiceCard(message:hit.message,conversation:hit.conversation,isPlaying:playingVoice==hit.id,progress:voiceProgress[hit.id] ?? 0,onToggle:{toggleVoice(hit)},onScrub:{value in scrubVoice(hit,value:value)})
            }else if mediaKind == .poll{
                Button{open(hit.conversation,messageID:hit.message.id)}label:{
                    VStack(alignment:.leading,spacing:6){Text(hit.message.pollMetadata?.question ?? hit.message.text).font(.body.weight(.semibold));Text(hit.message.pollMetadata?.options.joined(separator:", ") ?? "").font(.body).foregroundStyle(pixelMuted).lineLimit(3)}
                        .frame(maxWidth:.infinity,alignment:.leading).padding(13).frame(minHeight:74,alignment:.leading)
                        .background(headerColor,in:RoundedRectangle(cornerRadius:8))
                }.buttonStyle(.plain)
            }else if mediaKind == .event{
                Button{open(hit.conversation,messageID:hit.message.id)}label:{VStack(alignment:.leading,spacing:6){Text(hit.message.eventMetadata?.title ?? hit.message.text).font(.body.weight(.semibold));if let event=hit.message.eventMetadata{Text(event.start.formatted(date:.abbreviated,time:.shortened)).font(.subheadline).foregroundStyle(pixelMuted);if let location=event.location{Text(location).font(.subheadline).foregroundStyle(pixelMuted)}}}.frame(maxWidth:.infinity,alignment:.leading).padding(14).background(headerColor,in:RoundedRectangle(cornerRadius:12))}.buttonStyle(.plain)
            }
        }.padding(.horizontal,16).padding(.vertical,12)
    }
    // Saved recordings are user-provided audio, decoded locally by AVAudioPlayer.
    // Existing fictional examples keep the silent, explicitly labeled progress demo.
    private func toggleVoice(_ hit:Hit){
        guard mediaKind == .voice, !secretMatches,
              let live=model.chat(hit.conversation.id),live.locked != true,
              let source=live.messages.first(where:{$0.id==hit.id}) else{return}
        if playingVoice==hit.id {stopVoice();return}
        stopVoice()
        if let data=source.recordedAudio {
            do {
                guard !data.isEmpty else{voicePlaybackError=true;return}
                let player=try AVAudioPlayer(data:data)
                guard player.duration.isFinite,player.duration>0 else{voicePlaybackError=true;return}
                let session=AVAudioSession.sharedInstance()
                try session.setCategory(.playback,mode:.default)
                try session.setActive(true)
                voiceSessionActive=true
                voicePlayer=player
                let old=voiceProgress[hit.id] ?? 0
                let fraction=old>=1 ? 0:min(1,max(0,old))
                player.currentTime=fraction * player.duration
                player.prepareToPlay()
                guard player.play() else{stopVoice(preserveProgress:false);voicePlaybackError=true;return}
                voiceProgress[hit.id]=fraction
                playingVoice=hit.id
            } catch {
                stopVoice(preserveProgress:false)
                voicePlaybackError=true
            }
        } else {
            guard (source.duration ?? 0)>0 else{return}
            if (voiceProgress[hit.id] ?? 0)>=1{voiceProgress[hit.id]=0}
            playingVoice=hit.id
        }
    }
    private func scrubVoice(_ hit:Hit,value:Double){
        guard value.isFinite, mediaKind == .voice, !secretMatches,
              let live=model.chat(hit.conversation.id),live.locked != true,live.messages.contains(where:{$0.id==hit.id}) else{return}
        let position=min(1,max(0,value))
        voiceProgress[hit.id]=position
        guard playingVoice==hit.id else{return}
        if position>=1 {stopVoice(preserveProgress:false);return}
        if let player=voicePlayer {
            player.currentTime=position * player.duration
        }
    }
    private func advanceVoice(){
        guard let id=playingVoice else{return}
        guard mediaKind == .voice,!secretMatches,
              let hit=messages.first(where:{$0.id==id}),
              model.chat(hit.conversation.id)?.locked != true else{stopVoice();return}
        if let player=voicePlayer {
            guard player.duration>0 else{stopVoice();return}
            if player.isPlaying {
                voiceProgress[id]=min(1,max(0,player.currentTime/player.duration))
            } else {
                voiceProgress[id]=1
                stopVoice(preserveProgress:false)
            }
        } else {
            guard hit.message.recordedAudio==nil,let duration=hit.message.duration,duration>0 else{stopVoice();return}
            let next=min(1,(voiceProgress[id] ?? 0)+0.2/Double(duration))
            voiceProgress[id]=next
            if next>=1{stopVoice(preserveProgress:false)}
        }
    }
    private func stopVoice(preserveProgress:Bool=true){
        if preserveProgress,let id=playingVoice,let player=voicePlayer,player.duration>0 {
            voiceProgress[id]=min(1,max(0,player.currentTime/player.duration))
        }
        voicePlayer?.stop()
        voicePlayer=nil
        playingVoice=nil
        if voiceSessionActive {
            try? AVAudioSession.sharedInstance().setActive(false,options:.notifyOthersOnDeactivation)
            voiceSessionActive=false
        }
    }
    private var resultSection:some View{
        VStack(alignment:.leading,spacing:0){
            Text(mediaKind?.title ?? "Mensagens").font(.title3.weight(.semibold)).padding(.horizontal,16).padding(.top,18).padding(.bottom,14)
            if messages.isEmpty && (mediaKind != nil || matched.isEmpty){
                VStack(spacing:10){
                    Image(systemName:"magnifyingglass").font(.system(size:36,weight:.light)).foregroundStyle(pixelMuted)
                    Text("Nenhum resultado").font(.headline)
                    Text("Tente pesquisar outro termo ou filtro.").font(.subheadline).foregroundStyle(pixelMuted).multilineTextAlignment(.center)
                }.frame(maxWidth:.infinity).padding(.vertical,50).padding(.horizontal,20)
            }
            ForEach(messages){item in
                Button{open(item.conversation,messageID:item.message.id)}label:{
                    VStack(alignment:.leading,spacing:5){
                        HStack{Text(item.conversation.title).font(.subheadline.weight(.semibold)).lineLimit(1);Spacer();Text(item.message.date.formatted(date:.numeric,time:.omitted)).font(.caption).foregroundStyle(pixelMuted)}
                        Text(chatMessageSnippet(item.message)).font(.subheadline).foregroundStyle(pixelMuted).lineLimit(3)
                    }.padding(.horizontal,16).padding(.vertical,12).frame(maxWidth:.infinity,alignment:.leading)
                }.buttonStyle(.plain)
                Rectangle().fill(pixelDivider).frame(height:0.5).padding(.horizontal,16)
            }
        }
    }
    private func open(_ chat:Conversation,messageID:UUID?=nil){
        guard model.chat(chat.id)?.locked != true else{return}
        stopVoice()
        var ids=(try? JSONDecoder().decode([UUID].self,from:recentData)) ?? []
        ids.removeAll{$0==chat.id};ids.insert(chat.id,at:0);recentData=(try? JSONEncoder().encode(Array(ids.prefix(12)))) ?? Data()
        focused=false;selected=GlobalSearchRoute(conversationID:chat.id,messageID:messageID)
    }
}

private struct GalleryTopPosition:Equatable{let id:UUID;let y:CGFloat}
private struct GalleryTopPreference:PreferenceKey{
    static var defaultValue:[GalleryTopPosition]=[]
    static func reduce(value:inout [GalleryTopPosition],nextValue:()->[GalleryTopPosition]){value.append(contentsOf:nextValue())}
}
private struct GalleryPositionReader:View{
    let id:UUID
    var body:some View{GeometryReader{g in Color.clear.preference(key:GalleryTopPreference.self,value:[GalleryTopPosition(id:id,y:g.frame(in:.named("global-search-scroll")).minY)])}}
}
private struct GalleryThumbnail:View{
    let message:Message
    let cornerRadius:CGFloat
    var showTypeBadge=true
    var body:some View{
        ZStack(alignment:.topLeading){
            if message.isMediaAlbum || message.photoJPEG != nil || message.demoMediaIndex != nil{DemoMediaThumbnail(message:message)}
            else{
                ZStack{Color(white:0.15);Image(systemName:message.kind=="video" ? "video.fill":"photo.fill").font(.title2).foregroundStyle(pixelMuted)}
            }
            if message.isLivePhoto{DemoLivePhotoBadge().padding(4)}
            if showTypeBadge && message.kind=="gif"{
                VStack{Spacer();HStack{PixelGIFBadge();Spacer()}}.padding(4)
            }else if showTypeBadge && message.kind=="video" {
                VStack(spacing:0){Spacer();ZStack(alignment:.bottom){LinearGradient(colors:[.clear,.black.opacity(0.62)],startPoint:.top,endPoint:.bottom).frame(height:31)
                    HStack{Image(systemName:"video.fill").font(.system(size:12,weight:.semibold));Spacer();Text(chatDuration(message.duration)).font(.system(size:12,weight:.medium)).monospacedDigit()}.foregroundStyle(.white).padding(.horizontal,4).padding(.bottom,3)}}.allowsHitTesting(false)
            }
        }.clipShape(RoundedRectangle(cornerRadius:cornerRadius)).contentShape(Rectangle())
    }
}
private struct SearchMediaPreview:View{
    @Environment(\.dismiss) private var dismiss
    @Environment(\.pixelAccent) private var accent
    let conversation:Conversation
    let message:Message
    @State private var showAlbum=false
    var onShow:()->Void
    var body:some View{
        VStack(spacing:16){
            AccountHeader(title:conversation.title,left:.close,leftLabel:"Fechar",action:{dismiss()}){EmptyView()}.padding(.top,14)
            Text(message.date.formatted(date:.numeric,time:.shortened)).font(.footnote).foregroundStyle(pixelMuted)
            Spacer(minLength:0)
            if message.isMediaAlbum{
                Button{showAlbum=true}label:{GalleryThumbnail(message:message,cornerRadius:6).aspectRatio(1,contentMode:.fit).padding(.horizontal,10)}.buttonStyle(.plain)
                Button("Ver álbum (\(message.albumMedia?.count ?? 0))"){showAlbum=true}.foregroundStyle(accent)
            }else if let movie=message.videoMedia{PixelMoviePlayer(media:movie,autoplay:true)}
            else{GalleryThumbnail(message:message,cornerRadius:4).aspectRatio(message.kind=="gif" ? 1.5:1,contentMode:.fit).padding(.horizontal,10)}
            Spacer(minLength:0)
            if !message.text.isEmpty{Text(message.text).font(.body).multilineTextAlignment(.center).padding(.horizontal,16)}
            Text(message.isMediaAlbum ? "Álbum armazenado localmente":message.videoMedia != nil ? "Vídeo armazenado localmente":message.photoJPEG != nil ? "Foto armazenada localmente":"Mídia ilustrativa da demonstração local").font(.caption).foregroundStyle(pixelMuted)
            Button(action:onShow){Text("Mostrar na conversa").foregroundStyle(accent).font(.body.weight(.semibold)).frame(maxWidth:.infinity,minHeight:44).pixelGlass(Capsule(),interactive:true)}.buttonStyle(.plain).padding(.horizontal,16).padding(.bottom,20)
        }.background(pixelBackground.ignoresSafeArea()).presentationDetents([.large]).presentationCornerRadius(28).presentationDragIndicator(.hidden)
            .sheet(isPresented:$showAlbum){PixelAlbumViewer(message:message)}
    }
}

private struct SelectedPollGlyph:View{
    var body:some View{
        VStack(alignment:.leading,spacing:2){
            Capsule().frame(width:9,height:3)
            Capsule().frame(width:13,height:3)
            Capsule().frame(width:6,height:3)
        }.frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.center).accessibilityHidden(true)
    }
}
private struct SelectedAudioGlyph:View{
    var body:some View{
        GeometryReader{g in
            let w=g.size.width,h=g.size.height
            ZStack{
                Path{p in
                    p.move(to:CGPoint(x:w*0.31,y:h*0.77));p.addLine(to:CGPoint(x:w*0.31,y:h*0.24));p.addLine(to:CGPoint(x:w*0.90,y:h*0.10));p.addLine(to:CGPoint(x:w*0.90,y:h*0.68))
                    p.move(to:CGPoint(x:w*0.31,y:h*0.39));p.addLine(to:CGPoint(x:w*0.90,y:h*0.24))
                }.stroke(style:StrokeStyle(lineWidth:1.7,lineCap:.round,lineJoin:.round))
                Ellipse().frame(width:w*0.36,height:h*0.27).position(x:w*0.18,y:h*0.80)
                Ellipse().frame(width:w*0.36,height:h*0.27).position(x:w*0.77,y:h*0.68)
            }
        }.accessibilityHidden(true)
    }
}

// Calendar mark in the selected Events capsule: solid black frame, white
// calendar panel with black day dots, matching the empty-state reference.
private struct SelectedEventGlyph:View {
    var body:some View{
        Canvas{context,size in
            var g=context;g.scaleBy(x:size.width/16,y:size.height/16)
            g.fill(Path(roundedRect:CGRect(x:1,y:1,width:14,height:14),cornerRadius:2),with:.color(.black))
            g.fill(Path(roundedRect:CGRect(x:2.5,y:4.5,width:11,height:9),cornerRadius:0.8),with:.color(.white))
            for row in 0..<3{for column in 0..<3{
                g.fill(Path(ellipseIn:CGRect(x:4+CGFloat(column)*3,y:6+CGFloat(row)*2.5,width:1.4,height:1.4)),with:.color(.black))
            }}
        }.accessibilityHidden(true)
    }
}
