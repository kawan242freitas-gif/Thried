import SwiftUI
import UIKit

// Shared native sizes; scale once at the outside of the passive preview.
enum PixelChatPresentationGeometry {
    static func bubbleWidth(screenWidth:CGFloat)->CGFloat{min(292,max(150,screenWidth*0.82))}
    static let rowMargin:CGFloat=10
    static let tail:CGFloat=6
    static let messageTop:CGFloat=34
    static let messageBottom:CGFloat=10
    static let sameSenderGap:CGFloat=4
    static let newSenderGap:CGFloat=10
}
struct PixelChatPeekGeometry {
    let sourceWidth:CGFloat
    let cardWidth:CGFloat
    let cardHeight:CGFloat
    let scale:CGFloat
    let sourceHeight:CGFloat
    init(screenWidth:CGFloat){
        sourceWidth=max(1,screenWidth)
        cardWidth=min(410,sourceWidth*651/709)
        cardHeight=cardWidth*929/651
        scale=cardWidth/sourceWidth
        sourceHeight=cardHeight/scale
    }
}
private struct ChatPeekMetrics {
    let width:CGFloat
    let height:CGFloat
    let text:CGFloat
    let time:CGFloat
    var spacing:CGFloat=4
    var scale:CGFloat{1}
    var header:CGFloat{44}
    var maxBubble:CGFloat{PixelChatPresentationGeometry.bubbleWidth(screenWidth:width)}
    var margin:CGFloat{PixelChatPresentationGeometry.rowMargin}
    var tail:CGFloat{PixelChatPresentationGeometry.tail}
    var horizontalPadding:CGFloat{12}
    var verticalPadding:CGFloat{8}
    var sameSenderGap:CGFloat{spacing}
    var newSenderGap:CGFloat{spacing+6}
    var media:CGFloat{138}
}
private struct PixelChatPeekScaleLayout:Layout{
    let sourceWidth:CGFloat
    let scale:CGFloat
    var sourceHeight:CGFloat?=nil
    func sizeThatFits(proposal:ProposedViewSize,subviews:Subviews,cache:inout ())->CGSize{
        let measured=sourceHeight ?? subviews.first?.sizeThatFits(.init(width:sourceWidth,height:nil)).height ?? 0
        return CGSize(width:sourceWidth*scale,height:measured*scale)
    }
    func placeSubviews(in bounds:CGRect,proposal:ProposedViewSize,subviews:Subviews,cache:inout ()){
        guard let child=subviews.first else{return}
        child.place(at:bounds.origin,anchor:.topLeading,proposal:.init(width:sourceWidth,height:sourceHeight))
    }
}

// Lay out the message and its timestamp at their intrinsic widths. The timestamp
// is placed on the last text line when there is room, or on its own short line.
// No Spacer or expanding frame is used inside a text bubble.
struct ChatPeekTextLayout: Layout {
    var text: String
    var font: CGFloat
    var maxContent: CGFloat
    var gap: CGFloat
    var fillsProposal:Bool=false
    var design:String="standard"

    private struct Plan {
        var size: CGSize
        var textWidth: CGFloat
        var stamp: CGSize
    }

    private func lines(at width: CGFloat) -> [CGFloat] {
        guard !text.isEmpty else { return [0] }
        let storage = NSTextStorage(string: text, attributes: [.font: PixelTheme.uiFont(font,design:design)])
        let manager = NSLayoutManager()
        let container = NSTextContainer(size: CGSize(width: max(1, width), height: .greatestFiniteMagnitude))
        container.lineFragmentPadding = 0
        container.lineBreakMode = .byWordWrapping
        storage.addLayoutManager(manager)
        manager.addTextContainer(container)
        manager.ensureLayout(for: container)
        var widths: [CGFloat] = []
        manager.enumerateLineFragments(forGlyphRange: NSRange(location: 0, length: manager.numberOfGlyphs)) { _, used, _, _, _ in
            widths.append(ceil(used.width))
        }
        if text.hasSuffix("\n") { widths.append(0) }
        return widths.isEmpty ? [0] : widths
    }

    private func plan(_ subviews: Subviews, proposal: ProposedViewSize) -> Plan {
        let limit=max(1,min(maxContent,proposal.width ?? maxContent))
        guard subviews.count==2 else{return Plan(size:.zero,textWidth:0,stamp:.zero)}
        let stamp=subviews[1].sizeThatFits(.unspecified)
        let single=subviews[0].sizeThatFits(.unspecified)
        let fill=fillsProposal && proposal.width != nil
        // The timestamp sits a few points lower than the body text, as in
        // the reference. A separate line is used only when there is no room.
        let drop=max(0,font*0.22)
        if !text.contains("\n"),single.width+gap+stamp.width<=limit{
            let width=fill ? limit:ceil(single.width+gap+stamp.width)
            return Plan(size:CGSize(width:min(limit,width),height:max(single.height+drop,stamp.height)),
                        textWidth:single.width,stamp:stamp)
        }
        let fragments=lines(at:limit)
        let longest=fragments.max() ?? 0
        let last=fragments.last ?? 0
        let wrapped=single.width>limit
        let natural=max(longest,min(limit,last+gap+stamp.width+2))
        let width=fill || wrapped ? limit:min(limit,max(stamp.width,ceil(natural)))
        let textSize=subviews[0].sizeThatFits(.init(width:max(1,width),height:nil))
        let lastLine=lines(at:width).last ?? width
        let fitsLastLine=lastLine+gap+stamp.width+2<=width
        let extra=fitsLastLine ? drop : stamp.height+1
        return Plan(size:CGSize(width:width,height:max(stamp.height,textSize.height+extra)),textWidth:width,stamp:stamp)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        plan(subviews, proposal: proposal).size
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count == 2 else { return }
        let p = plan(subviews, proposal: .init(width: bounds.width, height: nil))
        subviews[0].place(at: CGPoint(x: bounds.minX, y: bounds.minY), anchor: .topLeading,
                          proposal: .init(width: p.textWidth, height: nil))
        subviews[1].place(at: CGPoint(x: bounds.maxX, y: bounds.maxY), anchor: .bottomTrailing,
                          proposal: .init(width: p.stamp.width, height: p.stamp.height))
    }
}

struct ChatQuotedMessageLayout:Layout{
    let maxContent:CGFloat
    let bodyInset:CGFloat
    let gap:CGFloat
    let bodyBottom:CGFloat
    private struct Plan{let size:CGSize;let quoteHeight:CGFloat;let bodyWidth:CGFloat;let bodyHeight:CGFloat}
    private func plan(_ subviews:Subviews,proposal:ProposedViewSize)->Plan{
        guard subviews.count==2 else{return .init(size:.zero,quoteHeight:0,bodyWidth:0,bodyHeight:0)}
        let limit=max(1,min(maxContent,proposal.width ?? maxContent))
        let quoteIdeal=subviews[0].sizeThatFits(.unspecified)
        let bodyIdeal=subviews[1].sizeThatFits(.unspecified)
        let width=min(limit,max(quoteIdeal.width,bodyIdeal.width+2*bodyInset))
        let inner=max(1,width-2*bodyInset)
        let q=subviews[0].sizeThatFits(.init(width:width,height:nil))
        let b=subviews[1].sizeThatFits(.init(width:inner,height:nil))
        return .init(size:CGSize(width:width,height:q.height+gap+b.height+bodyBottom),
                     quoteHeight:q.height,bodyWidth:inner,bodyHeight:b.height)
    }
    func sizeThatFits(proposal:ProposedViewSize,subviews:Subviews,cache:inout ())->CGSize{
        plan(subviews,proposal:proposal).size
    }
    func placeSubviews(in bounds:CGRect,proposal:ProposedViewSize,subviews:Subviews,cache:inout ()){
        guard subviews.count==2 else{return}
        let p=plan(subviews,proposal:.init(width:bounds.width,height:nil))
        subviews[0].place(at:CGPoint(x:bounds.minX,y:bounds.minY),anchor:.topLeading,
                          proposal:.init(width:bounds.width,height:p.quoteHeight))
        subviews[1].place(at:CGPoint(x:bounds.minX+bodyInset,y:bounds.minY+p.quoteHeight+gap),anchor:.topLeading,
                          proposal:.init(width:p.bodyWidth,height:p.bodyHeight))
    }
}


// Short histories keep their date and notice, and align to the top.
struct PixelChatPeekHistoryPlan {
    let first:Int
    let startY:CGFloat
    init(heights:[CGFloat],height:CGFloat,top:CGFloat,bottom:CGFloat,includesBeginning:Bool){
        guard !heights.isEmpty else{first=0;startY=top;return}
        let total=heights.reduce(0,+)
        if total<=height,includesBeginning{
            first=0;startY=min(top,max(0,height-total-bottom));return
        }
        let available=max(0,height-bottom)
        var index=heights.count-1
        var used=heights[index]
        while index>0,used+heights[index-1]<=available{index-=1;used+=heights[index]}
        first=index;startY=height-bottom-used
    }
}
private struct ChatPeekHistoryLayout:Layout{
    let width:CGFloat
    let height:CGFloat
    let topPadding:CGFloat
    let bottomPadding:CGFloat
    let includesBeginning:Bool
    func sizeThatFits(proposal:ProposedViewSize,subviews:Subviews,cache:inout ())->CGSize{CGSize(width:width,height:height)}
    func placeSubviews(in bounds:CGRect,proposal:ProposedViewSize,subviews:Subviews,cache:inout ()){
        guard !subviews.isEmpty else{return}
        let rowProposal=ProposedViewSize(width:bounds.width,height:nil)
        let heights=subviews.map{$0.sizeThatFits(rowProposal).height}
        let plan=PixelChatPeekHistoryPlan(heights:heights,height:bounds.height,top:topPadding,bottom:bottomPadding,includesBeginning:includesBeginning)
        var y=bounds.minY+plan.startY
        for index in subviews.indices{
            let included=index>=plan.first
            subviews[index].place(at:CGPoint(x:bounds.midX,y:included ? y:bounds.maxY+1),anchor:.top,proposal:rowProposal)
            if included{y+=heights[index]}
        }
    }
}

struct ChatPeekDemo: View {
    let chat: Conversation
    @AppStorage("pixel.profile.v1") private var profileData=Data()
    @AppStorage("pixel.demo.avatar") private var avatarIndex=0
    @AppStorage("pixel.theme.wallpaper") private var wallpaperChoice = 0
    @AppStorage("pixel.theme.photo") private var wallpaperPhoto = Data()
    @AppStorage("pixel.theme.brightness") private var wallpaperBrightness = 0.15
    @AppStorage("pixel.theme.pattern") private var wallpaperPattern = false
    @AppStorage("pixel.theme.bubble") private var bubbleColor = 0x783c27

    @ScaledMetric(relativeTo:.body) private var scaledMessageFont:CGFloat=17
    @AppStorage("pixel.theme.received") private var themeReceived = -1
    @AppStorage("pixel.theme.radius") private var themeRadius = 20.0
    @AppStorage("pixel.theme.spacing") private var themeSpacing = 4.0
    @AppStorage("pixel.theme.fontSize") private var themeFontSize = 17.0
    @AppStorage("pixel.theme.fontDesign") private var themeFontDesign = "standard"
    private var messageFont:CGFloat{scaledMessageFont*CGFloat(themeFontSize)/17}
    private var receivedHex:Int{themeReceived >= 0 ? themeReceived:ChatColors.receivedHex}
    @ScaledMetric(relativeTo:.caption2) private var timeFont:CGFloat=12
    private var previewGeometry:PixelChatPeekGeometry{PixelChatPeekGeometry(screenWidth:UIScreen.main.bounds.width)}
    private var metrics:ChatPeekMetrics{
        let g=previewGeometry
        return ChatPeekMetrics(width:g.sourceWidth,height:g.sourceHeight,text:messageFont,time:timeFont,spacing:CGFloat(themeSpacing))
    }
    private var pinned:Message?{
        guard let id=chat.pinnedMessageID else{return nil}
        return chat.messages.first{$0.id==id}
    }
    private var safeTop:CGFloat{
        UIApplication.shared.connectedScenes.compactMap{$0 as? UIWindowScene}
            .flatMap{$0.windows}.first{$0.isKeyWindow}?.safeAreaInsets.top ?? 0
    }
    private var received: Color { themeReceived >= 0 ? appearanceColor(themeReceived):receivedColor }
    private var effectiveBubble:Int{chat.groupPreferences?.themeBubble ?? bubbleColor}
    private var sent: Color { appearanceColor(effectiveBubble) }
    private func primary(_ msg:Message)->Color { msg.mine ? ChatColors.foreground(for:effectiveBubble):themeReceived >= 0 ? ChatColors.foreground(for:themeReceived):pixelInk }
    private func secondary(_ msg:Message)->Color { msg.mine ? ChatColors.metadata(for:effectiveBubble):themeReceived >= 0 ? ChatColors.metadata(for:themeReceived):receivedMetadataColor }
    private var profile:PixelProfile{(try? JSONDecoder().decode(PixelProfile.self,from:profileData)) ?? PixelProfile()}
    private var initials:String {
        let value=profile.name.split(separator:" ").prefix(2).map{String($0.prefix(1))}.joined().uppercased()
        return value.isEmpty ? "P":value
    }

    private var chatRestricted:Bool{chat.groupPreferences?.restricted==true}
    var body:some View{
        let g=previewGeometry
        let m=metrics
        PixelChatPeekScaleLayout(sourceWidth:g.sourceWidth,scale:g.scale,sourceHeight:g.sourceHeight){
            previewCanvas(m).scaleEffect(g.scale,anchor:.topLeading)
        }
        .frame(width:g.cardWidth,height:g.cardHeight)
        .clipped().clipShape(RoundedRectangle(cornerRadius:26*g.scale,style:.continuous))
        .accessibilityElement(children:.ignore)
        .accessibilityLabel("Prévia da conversa com "+chat.title)
    }
    private func previewCanvas(_ m:ChatPeekMetrics)->some View{
        VStack(spacing:0){
            Text(chat.title).font(.system(size:16,weight:.semibold)).lineLimit(1)
                .frame(maxWidth:.infinity).frame(height:m.header).background{PixelHeaderBackdropSurface()}
            if let pinned{
                HStack(spacing:8){
                    Image(systemName:"pin.fill").font(.system(size:18))
                    Text(chatMessageSnippet(pinned)).font(.system(size:14)).lineLimit(1)
                    Spacer(minLength:0)
                }.foregroundStyle(pixelInk).padding(.horizontal,14).frame(height:40)
                    .pixelGlass(Capsule()).padding(.horizontal,12).padding(.bottom,6)
            }
            messageHistory(m,height:m.height-m.header-(pinned == nil ? 0:46))
        }.frame(width:m.width,height:m.height,alignment:.top)
            .background{
                PixelWallpaper(choice:chat.groupPreferences?.themeWallpaper ?? wallpaperChoice,
                    imageData:chat.groupPreferences?.themeWallpaper != nil ? (chat.groupPreferences?.themePhoto ?? Data()):wallpaperPhoto,
                    brightness:chat.groupPreferences?.themeBrightness ?? wallpaperBrightness,pattern:chat.groupPreferences?.themePattern ?? wallpaperPattern)
                    .frame(width:m.width,height:max(m.height+safeTop,UIScreen.main.bounds.height))
                    .offset(y:-safeTop).frame(width:m.width,height:m.height,alignment:.top).clipped()
            }.clipped().allowsHitTesting(false)
    }
    private func messageHistory(_ m:ChatPeekMetrics,height:CGFloat)->some View{
        let messages=Array(chat.messages.suffix(16))
        let beginning=chat.messages.count<=messages.count
        return Group{
            if beginning && messages.count<=8{
                ViewThatFits(in:.vertical){
                    completeHistory(m,messages:messages,top:PixelChatPresentationGeometry.messageTop,bottom:10)
                    completeHistory(m,messages:messages,top:6,bottom:4)
                    PixelChatPeekScaleLayout(sourceWidth:m.width,scale:0.90){
                        completeHistory(m,messages:messages,top:6,bottom:4).scaleEffect(0.90,anchor:.topLeading)
                    }
                    fittedHistory(m,messages:messages,beginning:beginning,height:height)
                }
            }else{fittedHistory(m,messages:messages,beginning:beginning,height:height)}
        }.frame(width:m.width,height:max(0,height),alignment:.top).clipped()
    }
    private func completeHistory(_ m:ChatPeekMetrics,messages:[Message],top:CGFloat,bottom:CGFloat)->some View{
        VStack(spacing:0){historyRows(m,messages:messages,includesBeginning:true)}
            .padding(.top,top).padding(.bottom,bottom).frame(width:m.width).fixedSize(horizontal:false,vertical:true)
    }
    private func fittedHistory(_ m:ChatPeekMetrics,messages:[Message],beginning:Bool,height:CGFloat)->some View{
        ChatPeekHistoryLayout(width:m.width,height:max(0,height),topPadding:PixelChatPresentationGeometry.messageTop,bottomPadding:10,includesBeginning:beginning){
            historyRows(m,messages:messages,includesBeginning:beginning)
        }
    }
    @ViewBuilder private func historyRows(_ m:ChatPeekMetrics,messages:[Message],includesBeginning:Bool)->some View{
        if includesBeginning{
            if chat.isBroadcast{
                Text("Lista de transmissão · mensagens registradas somente neste dispositivo. Não há entrega real aos destinatários.")
                    .font(.caption).foregroundStyle(.white.opacity(0.9)).multilineTextAlignment(.center)
                    .padding(10).background(.black.opacity(0.55),in:RoundedRectangle(cornerRadius:13))
                    .padding(.horizontal,32).padding(.vertical,12)
            }
            PixelEmptyConversationNotice(scale:1,interactive:false,date:messages.first?.date ?? Date()).padding(.bottom,10)
        }
                ForEach(Array(messages.enumerated()), id:\.element.id) { index, message in
                    let calendar=Calendar.current
                    let newDay=index>0 && !calendar.isDate(messages[index-1].date,inSameDayAs:message.date) || index==0 && !includesBeginning
                    let tail = index == messages.count-1 || messages[index+1].mine != message.mine || !calendar.isDate(messages[index+1].date,inSameDayAs:message.date)
                    let previousSame = index > 0 && messages[index-1].mine == message.mine && !newDay
                    VStack(spacing:0){
                    if newDay {
                        Text(chatDayTitle(message.date)).font(.system(size:13,weight:.semibold)).foregroundStyle(pixelInk)
                            .padding(.horizontal,20).padding(.vertical,4)
                            .background(pixelCard,in:Capsule()).padding(.vertical,10)
                    }
                    HStack(spacing:0) {
                        if message.mine { Spacer(minLength:0) }
                        if message.mine && !chatRestricted && ["document","file"].contains(message.kind ?? ""){shareGlyph(m)}
                        VStack(alignment:message.mine ? .trailing:.leading,spacing:message.reaction == nil ? 0:-12.5) {
                            if message.isMediaAlbum,let items=message.albumMedia{
                                let screenWidth=max(1,UIScreen.main.bounds.width)
                                let mediaScale=min(1,m.width/screenWidth)
                                let forward=chat.groupPreferences?.restricted != true
                                let albumWidth=(PixelChatPresentationGeometry.bubbleWidth(screenWidth:m.width)-(forward ? 4:0))*mediaScale
                                HStack(spacing:0){
                                    if message.mine && forward{shareGlyph(m)}
                                    VStack(alignment:.trailing,spacing:0){
                                        PixelAlbumGrid(items:items,width:albumWidth)
                                        if !message.text.isEmpty{Text(message.text).font(.system(size:15*mediaScale)).padding(8*mediaScale)}
                                        stamp(message,m,scale:mediaScale).padding(.horizontal,10*mediaScale).frame(height:26*mediaScale)
                                    }.background(message.mine ? sent:received,in:RoundedRectangle(cornerRadius:20*mediaScale))
                                        .clipShape(RoundedRectangle(cornerRadius:20*mediaScale))
                                    if !message.mine && forward{shareGlyph(m)}
                                }
                            }else if message.kind == "sticker" || message.kind == "photo" || message.kind == "image" || message.kind == "gif" || message.kind == "video" {
                                mediaPreview(message,m)
                            } else {
                                bubble(message,tail:tail,m)
                            }
                            if let reaction=message.reaction {
                                PixelMessageReactionBadge(emoji:reaction,scale:1)
                                    .frame(width:44,height:44)
                                    .padding(message.mine ? .trailing:.leading,tail ? 11:5)
                            }
                        }
                        if !message.mine && !chatRestricted && ["document","file"].contains(message.kind ?? ""){shareGlyph(m)}
                        if !message.mine { Spacer(minLength:0) }
                    }
                    .padding(.horizontal,m.margin)
                    .padding(message.mine ? .trailing : .leading,(message.isMediaAlbum || ["photo","image","gif","video"].contains(message.kind ?? "")) ? m.tail : (tail ? 0:m.tail))
                    .padding(.top,index == 0 || newDay ? 0 : previousSame ? m.sameSenderGap : m.newSenderGap)
                    }
                }
    }

    private func stamp(_ msg: Message, _ m:ChatPeekMetrics, scale customScale:CGFloat?=nil,mediaOverlay:Bool=false) -> some View {
        let scale=customScale ?? m.scale
        let ink=mediaOverlay ? Color.white:secondary(msg)
        return HStack(spacing:3*scale) {
            if msg.starred == true { Image(systemName:"star.fill").font(.system(size:10*scale,weight:.regular)).foregroundStyle(ink) }
            Text(msg.date,style:.time).font(.system(size:m.time*scale))
            if msg.mine && (chat.isBroadcast || msg.isMediaAlbum || msg.photoJPEG != nil || msg.videoMedia != nil || msg.recordedAudio != nil || msg.locationLatitude != nil || msg.kind=="locationRequest" || ["document","file"].contains(msg.kind ?? "")){
                Text("Local").font(.system(size:m.time*scale))
            }else if msg.mine {
                PixelDoubleCheck().stroke(ink,style:StrokeStyle(lineWidth:1.25*scale,lineCap:.round,lineJoin:.round))
                    .frame(width:15*scale,height:10*scale)
            }
        }.foregroundStyle(ink).fixedSize(horizontal:true,vertical:false)
    }

    @ViewBuilder private func bubble(_ msg: Message, tail:Bool, _ m: ChatPeekMetrics) -> some View {
        let voice=msg.kind=="voice"
        let document=["document","file"].contains(msg.kind ?? "")
        let locationRequest=msg.kind=="locationRequest" && msg.locationRequestMetadata != nil
        let locationCard=msg.kind=="location" && msg.locationLatitude != nil && msg.locationLongitude != nil
        let liveLocation=msg.kind=="liveLocation" && msg.liveLocationMetadata != nil
        let shared=voice || document || locationRequest || locationCard || liveLocation
        let scale=shared ? m.width/max(1,UIScreen.main.bounds.width):m.scale
        let fullWidth=PixelChatPresentationGeometry.bubbleWidth(screenWidth:m.width)
        let maxBubble=shared ? (document && !chatRestricted ? max(120,fullWidth-30):fullWidth)*scale:m.maxBubble
        let shape = ChatBubbleShape(mine:msg.mine,tail:tail,cornerRadius:CGFloat(themeRadius)*scale,tailWidth:6*scale,heightRadiusFactor:0.5)
        let quoted=chatQuote(msg) != nil && !["deleted","voice","call","sticker","photo","image","gif","video","album","document","file","location","locationRequest","liveLocation","poll","link"].contains(msg.kind ?? "")
        let outer=locationRequest || locationCard || liveLocation ? 0:quoted || document ? 4*scale:voice ? 12*scale:m.horizontalPadding
        let innerWidth=max(100,maxBubble-2*outer-(tail ? 6*scale:0))
        VStack(alignment:.leading,spacing:6){
        Group {
            if msg.kind=="deleted"{
                HStack(spacing:6){Image(systemName:"nosign").font(.system(size:14));Text(msg.text).italic().font(.system(size:15));stamp(msg,m)}.foregroundStyle(secondary(msg))
            }else if voice {
                VStack(alignment:.leading,spacing:3*scale) {
                    if let quote=chatQuote(msg){previewQuote(msg,quote:quote,m).frame(width:innerWidth)}
                    PixelVoiceMessageContent(message:msg,initials:msg.mine ? initials:chat.initials,
                        avatarColor:msg.mine ? avatarIndex%5:chat.color,
                        photo:msg.mine ? profile.photoJPEG:chat.groupPreferences?.photoJPEG,
                        ink:primary(msg),secondary:secondary(msg),accent:appearanceColor(ChatColors.accent(for:effectiveBubble)),
                        width:innerWidth,scale:scale,timeFont:m.time*scale){
                            if msg.transcript == nil || msg.recordedAudio == nil{stamp(msg,m,scale:scale)}
                        }
                    if let transcript=msg.transcript,msg.recordedAudio != nil {
                        Text("\"\(transcript)\"").font(.system(size:max(13,m.text-2))).foregroundStyle(secondary(msg))
                        HStack{Spacer(minLength:0);stamp(msg,m,scale:scale)}
                    }
                }.frame(width:innerWidth)
            } else if msg.kind=="call" {
                VStack(alignment:.leading,spacing:4){
                    HStack(spacing:9){
                        Image(systemName:"phone.arrow.up.right").font(.system(size:21)).frame(width:39,height:39).background(primary(msg).opacity(0.14),in:Circle())
                        VStack(alignment:.leading,spacing:2){Text(chatMessageSnippet(msg)).font(.system(size:m.text,weight:.semibold));Text("Ligação de demonstração").font(.caption).foregroundStyle(secondary(msg))}
                    }
                    HStack{Spacer(minLength:0);stamp(msg,m)}
                }.frame(maxWidth:innerWidth,alignment:.leading)
            } else if let live=msg.liveLocationMetadata,liveLocation{
                PixelLiveLocationBubble(message:msg,live:live,width:innerWidth,scale:scale,ink:primary(msg),secondary:secondary(msg),
                    initials:msg.mine ? initials:chat.initials,photo:msg.mine ? profile.photoJPEG:chat.groupPreferences?.photoJPEG,onStop:nil){active in
                    stamp(msg,m,scale:scale,mediaOverlay:active)
                }
            } else if locationCard{
                PixelLocationMapBubble(message:msg,width:innerWidth,scale:scale,onLoad:nil){
                    stamp(msg,m,scale:scale,mediaOverlay:true)
                }
            } else if let request=msg.locationRequestMetadata,locationRequest{
                PixelLocationRequestBubble(request:request,mine:msg.mine,width:innerWidth,
                    scale:scale,ink:primary(msg),secondary:secondary(msg),
                    cardFill:ChatColors.quoteTint(for:msg.mine ? effectiveBubble:receivedHex),onCancel:nil){
                    stamp(msg,m,scale:scale)
                }
            } else if document{
                PixelChatDocumentContent(message:msg,maximumWidth:innerWidth,
                    ink:primary(msg),secondary:secondary(msg),
                    fill:ChatColors.quoteTint(for:msg.mine ? effectiveBubble:receivedHex),
                    scale:scale,captionFont:15*scale){
                    stamp(msg,m,scale:scale)
                }
            } else if ["poll","contact","event","link"].contains(msg.kind ?? ""){
                richCard(msg,m,innerWidth:innerWidth)
            } else if quoted,let quote=chatQuote(msg){
                ChatQuotedMessageLayout(maxContent:innerWidth,bodyInset:8,gap:6,bodyBottom:4){
                    previewQuote(msg,quote:quote,m)
                    inlineMessage(quote.body,msg,m,innerWidth:max(1,innerWidth-16),fillsProposal:true)
                }
            } else {
                inlineMessage(msg.text,msg,m,innerWidth:innerWidth)
            }
        }
            if !document,!locationRequest,!locationCard,!liveLocation,let translated=msg.translatedText,!translated.isEmpty,translated != msg.text{
                VStack(alignment:.leading,spacing:5){
                    Rectangle().fill(primary(msg).opacity(0.23)).frame(height:0.7)
                    Text(translated).font(.system(size:m.text)).fixedSize(horizontal:false,vertical:true)
                    Text("Traduzida"+(msg.translationLanguage.map{" · "+$0} ?? "")).font(.system(size:11)).foregroundStyle(secondary(msg))
                }.frame(maxWidth:innerWidth,alignment:.leading)
            }
        }
        .foregroundStyle(primary(msg))
        .padding(.horizontal,outer)
        .padding(.vertical,locationRequest || locationCard || liveLocation ? 0:quoted || document ? 4*scale:voice ? 8*scale:m.verticalPadding)
        .padding(msg.mine ? .trailing : .leading,tail ? 6*scale : 0)
        .background(locationCard ? Color(red:0.22,green:0.29,blue:0.36):(msg.mine ? sent:received),in:shape)
        .clipShape(shape)
        .frame(maxWidth:shared ? nil:maxBubble,alignment:msg.mine ? .trailing:.leading)
    }

    @ViewBuilder private func richCard(_ msg:Message,_ m:ChatPeekMetrics,innerWidth:CGFloat)->some View{
        if msg.kind=="poll",let poll=msg.pollMetadata{
            PixelPollBubble(poll:poll,width:innerWidth,ink:primary(msg),secondary:secondary(msg),fill:msg.mine ? sent:received,
                profileInitials:initials,profilePhoto:profile.photoJPEG,avatarIndex:avatarIndex,
                canVote:chat.blocked != true && chat.groupPreferences?.leftGroup != true,canInspect:true,
                onVote:{_ in},onShowVotes:{},passive:true){stamp(msg,m)}
        }else if msg.kind=="contact"{
            let cards=msg.sharedContacts ?? msg.text.split(separator:"\n").map{PixelSharedContactCard(name:String($0))}
            PixelSharedContactBubble(cards:cards,width:innerWidth,ink:primary(msg),secondary:secondary(msg),onOpen:{_ in},onChat:{_ in}){stamp(msg,m)}
        }else if msg.kind=="event"{
            VStack(alignment:.leading,spacing:8){
                Label(msg.eventMetadata?.title ?? msg.text,systemImage:"calendar").font(.headline)
                if let event=msg.eventMetadata{
                    Text(event.start.formatted(date:.abbreviated,time:.shortened)).font(.subheadline)
                    if let location=event.location,!location.isEmpty{Text(location).font(.caption)}
                }
                stamp(msg,m).frame(maxWidth:.infinity,alignment:.trailing)
            }.frame(width:innerWidth,alignment:.leading)
        }else if msg.kind=="link",let url=pixelMessageLinks(msg).first{
            VStack(alignment:.trailing,spacing:6){
                if !msg.text.isEmpty{Text(msg.text).font(.subheadline).frame(maxWidth:innerWidth,alignment:.leading)}
                SearchLinkCard(message:msg,url:url).frame(width:innerWidth);stamp(msg,m)
            }
        }else{inlineMessage(msg.text,msg,m,innerWidth:innerWidth)}
    }
    private func previewQuote(_ msg:Message,quote:(quote:String,body:String,mine:Bool?),_ m:ChatPeekMetrics)->some View{
        let shape=RoundedRectangle(cornerRadius:16,style:.continuous)
        let quoteColor=quote.mine==true && !msg.mine ? pixelAdaptiveColor(dark:0x3BC2B8,light:0x177A72):primary(msg)
        let original=msg.replyToID.flatMap{id in chat.messages.first{$0.id==id}}
        return HStack(spacing:8){
            VStack(alignment:.leading,spacing:5){
                Text(quote.mine.map{$0 ? "Você":chat.title} ?? "Mensagem respondida").font(.system(size:max(12,m.text-2),weight:.semibold)).foregroundStyle(quoteColor)
                Text(original.map{chatReplySnippet($0)} ?? quote.quote).font(.system(size:max(11,m.text-4))).lineLimit(3).foregroundStyle(primary(msg).opacity(0.84))
            }.padding(.vertical,11).padding(.leading,15).padding(.trailing,10)
            Spacer(minLength:0)
        }.fixedSize(horizontal:false,vertical:true)
            .background(ChatColors.quoteTint(for:msg.mine ? effectiveBubble:receivedHex),in:shape)
            .overlay(alignment:.leading){Rectangle().fill(quoteColor).frame(width:4)}.clipShape(shape)
    }
    private func inlineMessage(_ text:String,_ msg:Message,_ m:ChatPeekMetrics,innerWidth:CGFloat,fillsProposal:Bool=false)->some View {
        ChatPeekTextLayout(text:text,font:m.text,maxContent:innerWidth,gap:10*m.scale,fillsProposal:fillsProposal,design:themeFontDesign) {
            Text(text).font(.system(size:m.text,design:PixelTheme.fontDesign(themeFontDesign))).lineSpacing(1.5*m.scale).fixedSize(horizontal:false,vertical:true)
            stamp(msg,m)
        }
    }

    @ViewBuilder private func mediaPreview(_ msg:Message,_ m:ChatPeekMetrics) -> some View {
        let screenWidth=max(1,UIScreen.main.bounds.width)
        let scale=min(1,m.width/screenWidth)
        let forward=chat.groupPreferences?.restricted != true && msg.kind != "sticker"
        let available=PixelChatMediaGeometry.rowWidth(screenWidth:screenWidth,quickForward:forward)*scale
        let hasThumbnail=msg.demoMediaIndex != nil || msg.photoJPEG != nil || msg.videoMedia?.thumbnail != nil
        let corner=20*scale
        if msg.kind=="video",msg.videoNote==true,let movie=msg.videoMedia{
            HStack(spacing:0){
                if msg.mine && forward{shareGlyph(m)}
                VStack(alignment:.trailing,spacing:4){
                    ZStack{
                        Circle().fill(.black)
                        if let data=movie.thumbnail,let ui=PixelImageCache.image(data){Image(uiImage:ui).resizable().scaledToFill()}
                        Image(systemName:"play.fill").font(.system(size:34,weight:.semibold)).foregroundStyle(.white).frame(width:56,height:56).background(.black.opacity(0.38),in:Circle())
                    }.frame(width:min(available,232),height:min(available,232)).clipShape(Circle())
                    HStack(spacing:8){Text(chatDuration(movie.duration)).font(.caption);stamp(msg,m)}
                        .padding(.horizontal,10).padding(.vertical,5).background(msg.mine ? sent:received,in:Capsule())
                }
                if !msg.mine && forward{shareGlyph(m)}
            }
        }else if msg.kind=="gif",hasThumbnail{
            let size=PixelGIFGeometry.bubble(msg,maximumWidth:available,scale:scale)
            HStack(spacing:0){
                if msg.mine && forward{shareGlyph(m)}
                VStack(alignment:.trailing,spacing:0){
                    PixelGIFBubbleContent(message:msg,size:size,scale:scale){stamp(msg,m,scale:scale,mediaOverlay:true)}
                    if !msg.text.isEmpty{Text(msg.text).font(.system(size:15*scale)).frame(maxWidth:max(1,size.width-16*scale),alignment:.leading).padding(8*scale)}
                }
                if !msg.mine && forward{shareGlyph(m)}
            }
        }else if msg.kind != "sticker",hasThumbnail{
            let size=PixelChatMediaGeometry.size(msg,maximumWidth:available,scale:scale)
            HStack(spacing:0){
                if msg.mine && forward{shareGlyph(m)}
                VStack(alignment:.trailing,spacing:0){
                    PixelChatMediaContent(message:msg,size:size,scale:scale,hasThumbnail:true,visual:true,ink:primary(msg)){
                        stamp(msg,m,scale:scale,mediaOverlay:true)
                    }
                    if !msg.text.isEmpty{
                        Text(msg.text).font(.system(size:15*scale)).foregroundStyle(primary(msg))
                            .frame(maxWidth:max(1,size.width-16*scale),alignment:.leading).padding(8*scale)
                    }
                }
                .background(msg.mine ? sent:received,in:RoundedRectangle(cornerRadius:corner))
                .clipShape(RoundedRectangle(cornerRadius:corner,style:.continuous))
                if !msg.mine && forward{shareGlyph(m)}
            }
        }else{
            // Stickers retain their transparent format and timestamp pill.
            VStack(alignment:msg.mine ? .trailing:.leading,spacing:4*m.scale){
                ZStack{
                    if msg.kind=="sticker",let data=msg.photoJPEG{PixelStickerImage(data:data).overlay(alignment:.topLeading){if msg.recordedAudio != nil{Image(systemName:"waveform").font(.system(size:15)).foregroundStyle(.white).frame(width:27,height:27).background(.black.opacity(0.55),in:Circle())}}}
                    else{
                        RoundedRectangle(cornerRadius:4*m.scale).fill(Color(white:0.18))
                        Image(systemName:msg.kind=="sticker" ? "face.smiling.fill":"photo.fill")
                            .font(.system(size:54*m.scale)).foregroundStyle(msg.kind=="sticker" ? .yellow:.white.opacity(0.72))
                    }
                }.frame(width:m.media,height:m.media)
                stamp(msg,m).padding(.horizontal,10*m.scale).padding(.vertical,5*m.scale)
                    .background(msg.mine ? sent:received,in:Capsule())
                    .padding(msg.mine ? .trailing:.leading,m.tail)
            }
        }
    }
    private func shareGlyph(_ m:ChatPeekMetrics) -> some View {
        Image(systemName:"arrowshape.turn.up.right.fill").font(.system(size:16))
            .foregroundStyle(.white).frame(width:32,height:32).background(.gray.opacity(0.75),in:Circle()).frame(width:40,height:44)
    }
}

struct ContextListsDemo:View{
    @Environment(\.pixelAccent) private var pixelGreen
    
    @EnvironmentObject private var model:PixelStore
    @Environment(\.dismiss) private var dismiss
    let chat:Conversation
    @State private var chosen=Set<String>()
    var body:some View{VStack(spacing:15){AccountHeader(title:"Adicionar à lista",left:.close,action:{dismiss()}){AccountPill(text:"Concluir",color:pixelGreen){for list in model.chatLists where !list.standard{var members=Set(list.members);if chosen.contains(list.id){members.insert(chat.id)}else{members.remove(chat.id)};model.updateListMembers(list.id,members:members)};dismiss()}}
        AccountCard(sheet:true){ForEach(model.chatLists.filter{!$0.standard}){list in Button{if chosen.contains(list.id){chosen.remove(list.id)}else{chosen.insert(list.id)}}label:{AccountChoiceRow(title:list.title,selected:chosen.contains(list.id))}.buttonStyle(.plain);AccountDivider()}}
        if model.chatLists.allSatisfy(\.standard){AccountNote(text:"Crie uma lista personalizada em Conta → Listas para adicionar contatos.")}
        Spacer()
    }.padding(16).background(accountSheetBackground).presentationDetents([.medium,.large]).pixelBottomSheetLayout([.medium,.large]).presentationCornerRadius(38).onAppear{chosen=Set(model.chatLists.filter{$0.members.contains(chat.id)}.map(\.id))}}
}
