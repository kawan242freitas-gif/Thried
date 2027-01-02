import SwiftUI
import UniformTypeIdentifiers
import UIKit
import PhotosUI
import Photos
import AVFoundation
import Combine
import ImageIO
import QuickLook

let receivedColor=pixelAdaptiveColor(dark:0x222625,light:0xFFFFFF)
let receivedMetadataColor=pixelAdaptiveColor(dark:0xA2A4A3,light:0x606060)
struct ChatBubbleShape: Shape {
    let mine: Bool
    let tail: Bool
    var cornerRadius: CGFloat = 20
    var tailWidth: CGFloat = 6
    var heightRadiusFactor: CGFloat = 0.50

    func path(in rect: CGRect) -> Path {
        guard rect.width > 0, rect.height > 0 else { return Path() }
        let h = rect.height
        let w = rect.width
        let extensionWidth = tail ? min(tailWidth, w * 0.15) : 0
        let bodyWidth = w - extensionWidth
        let radius = min(cornerRadius, h * heightRadiusFactor, bodyWidth * 0.5)
        guard tail else {
            return Path(roundedRect: rect, cornerRadius: radius)
        }

        // Draw a single, closed silhouette, mirrored for incoming messages.
        // The lower outer corner transitions directly into the tail, instead
        // of overlaying a second path with the opposite winding direction.
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + (mine ? x : w - x), y: rect.minY + y)
        }

        // Circular corners, and a single smoothly curved lower tail.
        let k:CGFloat=0.55228475
        var p = Path()
        p.move(to: point(radius,0))
        p.addLine(to:point(bodyWidth-radius,0))
        p.addCurve(to:point(bodyWidth,radius),control1:point(bodyWidth-radius+k*radius,0),control2:point(bodyWidth,radius-k*radius))
        // Calibrated against the mirrored received/sent contours. At full
        // size (r=20, tail=6) the notch sits about 7.2 pt inside the side and
        // 4.3 pt above the bottom, rather than 13.2 pt inside and 2.8 pt up.
        // The outside wall stays straight longer before curling into the tip.
        p.addLine(to:point(bodyWidth,h-radius*0.735))
        p.addCurve(to:point(w,h),
                   control1:point(bodyWidth,h-radius*0.329),
                   control2:point(bodyWidth+extensionWidth*0.798,h-extensionWidth*0.455))
        p.addCurve(to:point(bodyWidth-radius*0.3615,h-radius*0.2155),
                   control1:point(bodyWidth+extensionWidth*0.5533,h),
                   control2:point(bodyWidth-radius*0.231,h-radius*0.0875))
        p.addCurve(to:point(bodyWidth-radius,h),
                   control1:point(bodyWidth-radius*0.558,h-radius*0.0539),
                   control2:point(bodyWidth-radius*0.80,h))
        p.addLine(to:point(radius,h))
        p.addCurve(to:point(0,h-radius),control1:point(radius-k*radius,h),control2:point(0,h-radius+k*radius))
        p.addLine(to:point(0,radius))
        p.addCurve(to:point(radius,0),control1:point(0,radius-k*radius),control2:point(radius-k*radius,0))
        p.closeSubpath()
        return p
    }
}
struct ChatStickerGlyph:Shape {
    func path(in rect:CGRect)->Path {
        let x=rect.width/20,y=rect.height/20
        func point(_ a:CGFloat,_ b:CGFloat)->CGPoint{CGPoint(x:a*x,y:b*y)}
        var p=Path()
        p.move(to:point(13,19));p.addLine(to:point(7,19));p.addQuadCurve(to:point(1,13),control:point(1,19));p.addLine(to:point(1,7));p.addQuadCurve(to:point(7,1),control:point(1,1));p.addLine(to:point(13,1));p.addQuadCurve(to:point(19,7),control:point(19,1));p.addLine(to:point(19,12));p.addQuadCurve(to:point(13,19),control:point(19,16));p.closeSubpath()
        p.move(to:point(13,19));p.addLine(to:point(13,15));p.addQuadCurve(to:point(19,12),control:point(13,12));return p
    }
}
// Keep the selected bubble hue intact. Pick its foreground by WCAG
// contrast; use a contrasting solid timestamp when dimming would be illegible.
enum ChatColors {
    static let receivedHex=0x222625
    private static func rgb(_ hex: Int) -> [Double] {
        [Double((hex >> 16) & 255)/255,Double((hex >> 8) & 255)/255,Double(hex & 255)/255]
    }
    private static func luminance(_ values: [Double]) -> Double {
        let linear = values.map { $0 <= 0.04045 ? $0 / 12.92 : pow(($0 + 0.055)/1.055,2.4) }
        return linear[0]*0.2126 + linear[1]*0.7152 + linear[2]*0.0722
    }
    private static func ratio(_ a: Double, _ b: Double) -> Double {
        (max(a,b)+0.05)/(min(a,b)+0.05)
    }
    static func foreground(for hex: Int) -> Color {
        let l = luminance(rgb(hex))
        return ratio(l,0) > ratio(l,1) ? .black : .white
    }
    static func metadata(for hex: Int) -> Color {
        let values=rgb(hex), l=luminance(values)
        let target=ratio(l,0)>ratio(l,1) ? 0.0:1.0
        let base: Color = target==0 ? .black:.white
        for alpha in [0.58,0.64,0.70,0.78,0.9,1.0] {
            if ratio(l,luminance(values.map{$0*(1-alpha)+target*alpha})) >= 4.5 {
                return base.opacity(alpha)
            }
        }
        return base
    }
    static func quoteTint(for hex:Int)->Color {
        if hex==receivedHex{return pixelAdaptiveColor(dark:0x1E1E1E,light:0xEAEAEA)}
        let l=luminance(rgb(hex))
        return ratio(l,0)>ratio(l,1) ? Color.white.opacity(0.16):Color.black.opacity(0.20)
    }
    static func accent(for hex:Int) -> Int {
        // A bright variant of the same theme, not a fixed coral for all themes.
        let c=rgb(hex)
        let maxChannel=max(c[0],max(c[1],c[2]))
        let factor=0.90/max(maxChannel,0.01)
        var channels=c.map{min(1,$0*factor*0.77+0.18)}
        let dark=luminance(rgb(receivedHex))
        while ratio(luminance(channels),dark)<4.65 {
            channels=channels.map{$0*0.92+0.08}
        }
        let units=channels.map{Int($0*255)}
        return (units[0]<<16)|(units[1]<<8)|units[2]
    }
}

func chatDayTitle(_ date:Date) -> String {
    let cal=Calendar.current
    if cal.isDateInToday(date) { return "Hoje" }
    if cal.isDateInYesterday(date) { return "Ontem" }
    let formatter=DateFormatter()
    formatter.locale=Locale(identifier:"pt_BR")
    formatter.dateFormat="d 'de' MMMM 'de' yyyy"
    return formatter.string(from:date)
}

func chatDuration(_ seconds:Int?)->String {
    let value=max(0,seconds ?? 0)
    return "\(value/60):"+String(format:"%02d",value%60)
}

func chatMessageSnippet(_ message:Message)->String {
    switch message.kind {
    case "deleted": return "Mensagem apagada"
    case "voice": return "Mensagem de voz"
    case "call": return message.text.isEmpty ? "Ligação de voz":message.text
    case "sticker": return "Figurinha"
    case "photo","image": return "Foto"
    case "album":return "\(message.albumMedia?.count ?? 0) mídias"
    case "gif": return "GIF"
    case "video": return "Vídeo"
    case "document","file":return message.documentMetadata?.fileName ?? "Documento"
    case "poll":return "Enquete"
    case "event":return "Evento"
    case "contact":return "Contato"
    case "location":return "Localização"
    case "locationRequest":return message.locationRequestMetadata?.isCancelled == true ? "Pedido de localização cancelado":"Pedido de localização"
    case "liveLocation":return message.liveLocationMetadata?.isActive() == true ? "Localização em tempo real":"Localização em tempo real terminou"
    default: return message.text
    }
}

func chatReplySnippet(_ message:Message)->String {
    if message.kind=="voice" { return "Mensagem de voz ("+chatDuration(message.duration)+")" }
    return chatMessageSnippet(message)
}
// Recognize a reply from earlier local builds without changing the archived
// message. New replies use structured fields instead of a text prefix.
func chatQuote(_ message:Message)->(quote:String, body:String, mine:Bool?)? {
    if let quote=message.quotedText { return (quote,message.text,message.quotedMine) }
    if message.text.hasPrefix("↪ "),let end=message.text.firstIndex(of:"\n") {
        return (String(message.text[message.text.index(message.text.startIndex,offsetBy:2)..<end]),
                String(message.text[message.text.index(after:end)...]),nil)
    }
    return nil
}

// The prototype has no encryption or delivery service. Match the layout of
// the reference notice while accurately describing the local-only experience.
struct PixelEmptyConversationNotice:View {
    var scale:CGFloat=1
    var interactive=true
    var date:Date=Date()
    @State private var info=false
    var body:some View {
        VStack(spacing:13*scale){
            Text(chatDayTitle(date)).font(.system(size:13*scale,weight:.semibold))
                .foregroundStyle(pixelInk)
                .lineLimit(1).minimumScaleFactor(0.75)
                // Measure the full date plus real side insets before drawing
                // the capsule. Keep the original minimum for Hoje/Ontem.
                .padding(.horizontal,14*scale)
                .frame(minWidth:76*scale)
                .padding(.vertical,3*scale)
                .background(pixelCard,in:Capsule())
                .padding(.horizontal,8*scale)
                .accessibilityAddTraits(.isHeader)
            if interactive {
                Button{info=true}label:{noticeContent}.buttonStyle(.plain)
            }else{
                // A passive preview must not inherit the disabled-button
                // opacity treatment: the card retains normal contrast.
                noticeContent
            }
        }.alert("Conversa local",isPresented:$info){Button("OK",role:.cancel){}}message:{
            Text("As mensagens ficam armazenadas no aplicativo. O Pixel ainda não oferece entrega remota nem criptografia de ponta a ponta para as conversas comuns.")
        }
    }
    private var noticeContent:some View {
        (Text(Image(systemName:"lock.fill")) + Text(" As mensagens e ligações desta conversa são registradas apenas neste dispositivo. Não há entrega real nem criptografia de ponta a ponta nesta versão. ") + Text("Saiba mais").bold())
            .font(.system(size:13*scale)).foregroundStyle(pixelAdaptiveColor(dark:0xFFD178,light:0x775000))
            .multilineTextAlignment(.center).lineSpacing(2*scale)
            .padding(.horizontal,12*scale).padding(.vertical,9*scale)
            .frame(maxWidth:278*scale)
            .background(pixelCard,in:RoundedRectangle(cornerRadius:8*scale))
    }
}

struct ChatView:View {
    @EnvironmentObject private var model:PixelStore
    let id:UUID
    var authorized=false
    var initialMessageID:UUID?=nil
    var body:some View {
        PixelLockGate(required:model.chat(id)?.locked==true,authorized:authorized){
            ChatSession(id:id,initialMessageID:initialMessageID)
        }
    }
}

// Both hosts use one session container. A passive menu still needs all
// environment objects, but it must not query Photos or load the sticker index.
struct ChatSession:View{
    let id:UUID
    let initialMessageID:UUID?
    let peek:PixelChatPeekGeometry?
    @StateObject private var attachmentLibrary:StatusPhotoLibrary
    @StateObject private var stickerLibrary:PixelStickerLibrary
    init(id:UUID,initialMessageID:UUID?,peek:PixelChatPeekGeometry?=nil){
        self.id=id;self.initialMessageID=initialMessageID;self.peek=peek
        _attachmentLibrary=StateObject(wrappedValue:StatusPhotoLibrary(passive:peek != nil))
        _stickerLibrary=StateObject(wrappedValue:PixelStickerLibrary(loadIndex:peek == nil))
    }
    var body:some View{
        ChatContentView(id:id,initialMessageID:initialMessageID,peek:peek)
            .environmentObject(attachmentLibrary)
            .environmentObject(stickerLibrary)
    }
}
private struct ChatFooterHeightKey:PreferenceKey {
    static var defaultValue:CGFloat=0
    static func reduce(value:inout CGFloat,nextValue:()->CGFloat){value=max(value,nextValue())}
}

// Both measurements describe the same visual layout pass. The reservation is
// their overlap, not the outgoing panel height plus a keyboard-safe-area inset.
private struct ChatHistoryOcclusion:Equatable {
    var scrollBottom:CGFloat?=nil
    var footerTop:CGFloat?=nil
    var composerFocused:Bool?=nil
    var overlap:CGFloat?{
        guard let scrollBottom,let footerTop,scrollBottom.isFinite,footerTop.isFinite else{return nil}
        return max(0,scrollBottom-footerTop)
    }
}
private struct ChatHistoryOcclusionKey:PreferenceKey {
    static var defaultValue=ChatHistoryOcclusion()
    static func reduce(value:inout ChatHistoryOcclusion,nextValue:()->ChatHistoryOcclusion){
        let next=nextValue()
        if let bottom=next.scrollBottom{value.scrollBottom=bottom}
        if let top=next.footerTop{value.footerTop=top}
        if let focused=next.composerFocused{value.composerFocused=focused}
    }
}
// Only the actual interactive message/toolbar regions exclude a blank
// history tap. The scroll view keeps its own drag and long-press gestures.
private struct ChatHistoryProtectedRectsKey:PreferenceKey {
    static var defaultValue:[CGRect]=[]
    static func reduce(value:inout [CGRect],nextValue:()->[CGRect]){value.append(contentsOf:nextValue())}
}
private struct ChatHistoryTapProtected:ViewModifier {
    let enabled:Bool
    func body(content:Content)->some View{
        content.background{
            if enabled{
                GeometryReader{g in
                    Color.clear.preference(key:ChatHistoryProtectedRectsKey.self,value:[g.frame(in:.global)])
                }.allowsHitTesting(false)
            }
        }
    }
}
private struct ChatComposerHeightKey:PreferenceKey {
    static var defaultValue:CGFloat=60
    static func reduce(value:inout CGFloat,nextValue:()->CGFloat){value=nextValue()}
}

// The scroll view reports its real viewport, content and adjusted offset.
// This prevents a keyboard transition from using the outgoing panel's height.
private struct ChatHistoryScrollMetrics:Equatable {
    let contentHeight:CGFloat
    let visibleHeight:CGFloat
    let topOffset:CGFloat
    let visibleMaxY:CGFloat
    let bottomInset:CGFloat
    var fits:Bool{contentHeight<=visibleHeight+2}
    var nearBottom:Bool{fits || visibleMaxY>=contentHeight-48}
    func resized(from old:Self)->Bool{
        abs(contentHeight-old.contentHeight)>1 || abs(visibleHeight-old.visibleHeight)>1 || abs(bottomInset-old.bottomInset)>1
    }
}

// Only a sheet opened from the compact attachment grid can return to it.
// A unique ticket invalidates stale callbacks when the user changes intent.
private enum PixelDocumentStep: Equatable {
    enum ReturnTiming:Equatable {
        case menu, picker, systemPhotos
        func delay(reduceMotion:Bool)->Int{
            // The document menu's onDismiss already signals completion.
            // Keep the longer guard only for PhotosPicker, which can deliver
            // a selected item after the presentation binding becomes false.
            switch self{
            case .menu:return 40
            case .picker:return reduceMotion ? 60:110
            case .systemPhotos:return reduceMotion ? 60:360
            }
        }
        static let riseDuration=0.28
    }
    case idle, menu, files, gallery, systemPhotos, returning(UUID,ReturnTiming)
    var waiting:Bool {
        if case .returning = self { return true }
        return false
    }
    mutating func cancelled(_ source:Self) {
        guard self == source,source != .idle,!waiting else{return}
        let timing:ReturnTiming = source == .menu ? .menu:(source == .systemPhotos ? .systemPhotos:.picker)
        self = .returning(UUID(),timing)
    }
    func canRestore(ticket:UUID, visible:Bool, busy:Bool) -> Bool {
        guard case .returning(let current,_)=self else{return false}
        return current==ticket && visible && !busy
    }
}

enum PixelStickerKeyboardPhase:Equatable{
    case idle,toKeyboard,toStickers
}
struct PixelStickerHandoffGeometry {
    let target:CGFloat
    let occupied:CGFloat
    init(target:CGFloat,occupied:CGFloat){
        self.target=max(0,target);self.occupied=max(0,occupied)
    }
    var reservation:CGFloat{max(0,target-occupied)}
    func showsStickerContent(phase:PixelStickerKeyboardPhase,wantsStickers:Bool,focused:Bool)->Bool{
        phase == .idle && wantsStickers && !focused && occupied<=2
    }
    func canFinish(phase:PixelStickerKeyboardPhase,focused:Bool,nativeSettled:Bool)->Bool{
        switch phase{
        case .idle:return false
        case .toKeyboard:return focused && nativeSettled && occupied>=max(0,target-3)
        case .toStickers:return !focused && occupied<=2
        }
    }
}
/// Retain the original array storage when there are no pending deletions.
/// A LazyVStack can ask for IDs without copying every message into a tuple array.
struct PixelChatHistory:RandomAccessCollection{
    let messages:[Message]
    let unreadIndex:Int?
    let unreadQuantity:Int
    var unreadAnchor:UUID?{unreadIndex.map{messages[$0].id}}

    init(_ source:[Message],excluding hidden:Set<UUID>,boundary:PixelUnreadBoundary?=nil,captured:Bool=false){
        messages=hidden.isEmpty ? source:source.filter{!hidden.contains($0.id)}
        guard let boundary else{unreadIndex=nil;unreadQuantity=0;return}
        // A live boundary was just derived from these messages. A captured
        // session boundary must also account for deletions since opening.
        let anchor:UUID?
        if captured || !hidden.isEmpty{
            let visibleIDs=Set(messages.lazy.map(\.id))
            anchor=boundary.firstVisible(in:visibleIDs)
            unreadQuantity=boundary.countRemaining(in:visibleIDs)
        }else{
            anchor=boundary.incomingIDs.first
            unreadQuantity=boundary.count
        }
        if let anchor{unreadIndex=messages.lastIndex{$0.id==anchor}}else{unreadIndex=nil}
    }
    var startIndex:Int{messages.startIndex}
    var endIndex:Int{messages.endIndex}
    subscript(index:Int)->(index:Int,element:Message){(index,messages[index])}
}

struct ChatContentView: View {
    // The menu mounts the same session and surface, without navigation or interactive effects.
    private var isPeek:Bool{peek != nil}
    @Environment(\.pixelAccent) private var pixelGreen
    
    @EnvironmentObject private var model: PixelStore
    @AppStorage(PixelModKeys.backBadge) private var showBackBadge=true
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let id: UUID
    var initialMessageID:UUID?=nil
    var peek:PixelChatPeekGeometry?=nil
    @AppStorage("pixel.theme.bubble") private var globalBubbleColor = 0x783c27
    @AppStorage("pixel.theme.wallpaper") private var globalWallpaperChoice = 0
    @AppStorage("pixel.theme.photo") private var globalWallpaperPhoto = Data()
    @AppStorage("pixel.theme.brightness") private var globalWallpaperBrightness = 0.15
    @AppStorage("pixel.theme.pattern") private var globalWallpaperPattern = false
    @AppStorage("pixel.theme.parallax") private var globalWallpaperParallax = true
    @AppStorage("pixel.demo.avatar") private var avatarIndex = 0
    @AppStorage("pixel.profile.mood.emoji") private var moodEmoji = ""
    @AppStorage("pixel.profile.mood.expiry") private var moodExpiry: Double = 0
    @ScaledMetric(relativeTo: .body) private var scaledMessageFont:CGFloat = 17
    @AppStorage("pixel.theme.received") private var themeReceived = -1
    @AppStorage("pixel.theme.radius") private var themeRadius = 20.0
    @AppStorage("pixel.theme.spacing") private var themeSpacing = 4.0
    @AppStorage("pixel.theme.fontSize") private var themeFontSize = 17.0
    @AppStorage("pixel.theme.fontDesign") private var themeFontDesign = "standard"
    private var messageFont:CGFloat {scaledMessageFont*CGFloat(themeFontSize)/17}
    private var themedReceived:Color {themeReceived >= 0 ? appearanceColor(themeReceived):receivedColor}
    private var receivedHex:Int {themeReceived >= 0 ? themeReceived:ChatColors.receivedHex}
    @ScaledMetric(relativeTo: .caption2) private var timeFont:CGFloat = 12
    @State private var draft=""
    @State private var outgoingFlight:PixelOutgoingSendState?
    @State private var composerFlightOrigin:CGRect?
    @State private var reply:Message?
    @State private var detail=false
    @StateObject private var groupNavigationTabScope=PixelGroupNavigationTabScope()
    @StateObject private var locationNavigationTabScope=PixelGroupNavigationTabScope()
    @State private var showAttach=false
    @EnvironmentObject private var attachmentLibrary:StatusPhotoLibrary
    @State private var showAttachmentGallery=false
    @State private var pendingAttachmentAsset:PHAsset?
    @State private var pendingSystemPicker=false
    @AppStorage("pixel.chat.attachment.hd") private var attachmentHD=true
    @State private var attachmentImport:Task<Void,Never>?
    @State private var attachmentToken=UUID()
    @State private var attachmentImporting=false
    @State private var showContactAttachment=false
    @State private var showDocumentAttachment=false
    @State private var documentStep=PixelDocumentStep.idle
    @State private var documentRise:UUID?
    // Preserve an already-bottomed history during the sheet handoff.
    @State private var documentHistoryPinned=false
    @State private var showPollAttachment=false
    @State private var pollVotesTarget:Message?
    @State private var showEventAttachment=false
    @AppStorage("pixel.events.local") private var attachmentEventData=Data()
    @State private var showPixAttachment=false
    @State private var pendingDocumentChoice:PixelChatDocumentChoice?
    @State private var showDocumentImporter=false
    @State private var documentPreview:PixelDocumentMetadata?
    @State private var showDocumentPreview=false
    @State private var documentCommitted=false
    @State private var openedDocumentURL:URL?
    @State private var openedDocumentMetadata:Message?
    @State private var openedContact:PixelSharedContactCard?
    @State private var contactConversationID:UUID?
    @State private var showCamera=false
    @State private var showPhotoPicker=false
    @State private var pickedPhotos:[PhotosPickerItem]=[]
    @State private var albumImportTask:Task<Void,Never>?
    @State private var albumImportToken=UUID()
    @State private var albumImportProgress:Int?=nil
    @State private var albumImportTotal=0
    @State private var albumDraftItems:[PixelAlbumMedia]=[]
    @State private var albumDraftSaved=false
    @State private var showAlbumDraft=false
    @State private var viewedAlbum:PixelAlbumViewRequest?
    @State private var photoDraft:Data?
    @State private var livePhotoDraft:PixelVideoMedia?
    @State private var savedLivePhotoDraft=false
    @State private var livePhotoUnavailable=false
    @State private var videoDraft:PixelVideoMedia?
    @State private var videoNoteDraft=false
    @State private var cameraPickedAsset:PHAsset?
    @State private var cameraPickedBatch:[PHAsset]=[]
    @State private var cameraOpenGallery=false
    @State private var cameraReview=false
    @State private var cameraReviewSent=false
    @State private var savedVideoDraft=false
    @State private var showVideoDraft=false
    @State private var viewedVideo:PixelVideoMedia?
    @State private var callCameraPreview=false
    @State private var viewedPhoto:Message?
    @State private var photoZoomSource:UUID?
    @State private var photoJumpTarget:UUID?
    @Namespace private var photoZoomNamespace
    @State private var showPhotoDraft=false
    @State private var photoCaption=""
    @StateObject private var inlineVoice=PixelInlineVoiceRecorder()
    @EnvironmentObject private var shakeFeedback:PixelShakeFeedbackController
    @State private var shakeVoiceToken=UUID()
    @State private var showLocation=false
    @State private var playback:AVAudioPlayer?
    @State private var playingMessage:UUID?
    @State private var playbackPosition:Double=0
    @State private var playbackPaused=false
    @AppStorage("pixel.voice.playbackSpeed") private var playbackSpeed:Double=1
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.colorScheme) private var colorScheme
    @StateObject private var locationPreviewLoader=PixelLocationMapSnapshotter()
    @State private var loadingLocationPreviewID:UUID?
    @State private var liveLocationStop:Message?
    @State private var viewedLiveLocation:Message?
    @State private var viewedStaticLocation:Message?
    // A task is started only for an active player/recorder. The local Canvas owns live metering.
    private var playbackClockActive:Bool{scenePhase == .active && playingMessage != nil && !playbackPaused && playback != nil}
    private var inlineVoiceClockActive:Bool{
        scenePhase == .active && (inlineVoice.phase == .held || inlineVoice.phase == .locked || (inlineVoice.phase == .paused && inlineVoice.playing))
    }
    @State private var showError=false
    @State private var notice:String?
    @State private var showNotice=false
    @State private var shownTranscripts=Set<UUID>()
    @StateObject private var voiceTranscriber=PixelVoiceTranscriber()
    @AppStorage("pixel.chats.transcription.setup") private var transcriptionSetup=false
    @AppStorage("pixel.chats.transcriptionLanguage") private var transcriptionLanguage="português (Brasil)"
    @State private var voiceTarget:Message?
    @State private var showVoiceIntro=false
    @State private var showVoiceLanguage=false
    @State private var nextVoiceLanguage=false
    @State private var voiceLanguageConfirmed=false
    @State private var transcribeError:String?

    @State private var searchMode=false
    @State private var searchQuery=""
    @State private var matchIndex=0
    @FocusState private var searchFocused:Bool
    // A keyboard can start its first appearance during a navigation pop
    // before SwiftUI has updated the search footer's keyboard-safe viewport.
    @State private var searchKeyboardTop:CGFloat?
    @State private var showDate=false
    @State private var jumpDate=Date()
    @State private var jumpTarget:UUID?
    @State private var usedInitialMessage=false
    @State private var openingUnreadBoundary:PixelUnreadBoundary?
    @State private var unreadBoundaryOwner:UUID?
    @State private var footerHeight:CGFloat=60
    @State private var composerBarHeight:CGFloat=60
    @State private var historyOverlap:CGFloat?
    @State private var historyOverlapFocused:Bool?
    @State private var initialFooterMeasured=false
    @State private var scrollNearBottom=true
    // Sticky intent: layout changes are not a user scroll away from the end.
    @State private var historyPinnedToLatest=true
    @State private var historyMetrics:ChatHistoryScrollMetrics?
    @State private var historyFollowTask:Task<Void,Never>?
    @State private var historyFollowPending=false
    @State private var historyUserScrolling=false
    @State private var explicitScrollUntil=Date.distantPast
    @EnvironmentObject private var stickerLibrary:PixelStickerLibrary
    @State private var stickerMessage:Message?
    @State private var showStickerPack=false
    @State private var stickerKeyboardPhase:PixelStickerKeyboardPhase = .idle
    private var stickerKeyboardHandoff:Bool{stickerKeyboardPhase == .toKeyboard}
    @State private var stickerKeyboardToken=UUID()
    @State private var historyProtectedRects:[CGRect]=[]
    private var lowerPanelsOpen:Bool{(showAttach || showStickerPack && stickerKeyboardPhase == .idle) && !composerFocused && !selectionMode && !searchMode}
    @State private var stickerDismissOffset:CGFloat=0
    // Cache the calibrated full bottom strip separately from the old raw
    // notification height, which could omit part of the native keyboard.
    @AppStorage("pixel.chat.keyboard.height.v2") private var lastKeyboardHeight:Double=328
    @AppStorage("pixel.chat.keyboard.width.v2") private var lastKeyboardWidth:Double=0
    @State private var nativeKeyboardSettled=false
    @State private var restingComposerBottom:CGFloat=0
    @State private var restingComposerViewport:CGFloat=0
    @State private var restingComposerWidth:CGFloat=0
    @State private var restingBottomSafeArea:CGFloat=0
    @State private var messageMenu:PixelMessageMenuState?
    @State private var messageMenuMore=false
    @State private var emojiTarget:Message?
    @State private var reactionDetailsTarget:Message?
    @State private var messageInfo:Message?
    @State private var reportMessage:Message?
    @State private var reportMessageComplete=false
    @State private var aiQuestion:Message?
    @State private var deletingMode=false
    @State private var showDeleteSheet=false
    @State private var pendingDeletion=Set<UUID>()
    @State private var deletionToken=UUID()
    @State private var deletionToast=false
    @State private var deletedCount=0
    @State private var translationMessage:Message?
    @State private var forwardingMode=false
    private var selectionMode:Bool {forwardingMode || deletingMode}
    @State private var selectedForForward=Set<UUID>()
    @State private var forwardPicker=false
    @State private var sharePayload:PixelChatMessageShare?
    @State private var copiedToast=false
    @State private var toastToken=UUID()
    private var selectedMessages:[Message]{(chat?.messages ?? []).filter{selectedForForward.contains($0.id) && !pendingDeletion.contains($0.id)}}
    private var pinnedMessage:Message? {
        guard let pinned=chat?.pinnedMessageID else{return nil}
        return chat?.messages.first{$0.id==pinned && !pendingDeletion.contains($0.id)}
    }
    private var restricted:Bool { chat?.groupPreferences?.restricted==true }
    @FocusState private var composerFocused:Bool
    @State private var showAddUnknown=false
    @State private var confirmUnknownBlock=false
    @State private var confirmUnknownReport=false
    @State private var confirmUnblock=false
    @State private var reportComplete=false
    @State private var confirmTrust=false
    @AppStorage("pixel.reaction.defaults.v1") private var globalReactions=""
    private var emojis:[String]{GroupReactionDefaults.normalized(chat?.groupPreferences?.defaultReactions ?? GroupReactionDefaults.fromGlobalStorage(globalReactions))}
    private var bubbleColor:Int{chat?.groupPreferences?.themeBubble ?? globalBubbleColor}
    private var wallpaperChoice:Int{chat?.groupPreferences?.themeWallpaper ?? globalWallpaperChoice}
    private var wallpaperPhoto:Data{chat?.groupPreferences?.themeWallpaper != nil ? (chat?.groupPreferences?.themePhoto ?? Data()):globalWallpaperPhoto}
    private var wallpaperBrightness:Double{chat?.groupPreferences?.themeBrightness ?? globalWallpaperBrightness}
    private var wallpaperPattern:Bool{chat?.groupPreferences?.themePattern ?? globalWallpaperPattern}
    private var wallpaperParallax:Bool{chat?.groupPreferences?.themeParallax ?? globalWallpaperParallax}
    private var sentColor:Color { appearanceColor(bubbleColor) }
    private var accentHex:Int { ChatColors.accent(for:bubbleColor) }
    private var accent:Color { appearanceColor(accentHex) }
    private var profileInitials:String {
        let initials=model.profile.name.split(separator:" ").prefix(2).map{String($0.prefix(1))}.joined().uppercased()
        return initials.isEmpty ? "P":initials
    }
    var chat:Conversation? { model.chat(id) }
    private var previewRecipient:String{
        guard let chat else{return "Conversa"}
        return chat.title.hasPrefix("Minhas notas") ? "Você":chat.title
    }
    private var ownRecado:Bool{chat?.title.hasPrefix("Minhas notas")==true}
    private var conversationRecado:PixelChatRecado?{
        guard let chat,chat.isPerson,chat.blocked != true,!chat.isUnknownSender else{return nil}
        if ownRecado{return PixelChatRecado.own(text:model.profile.bio,emoji:moodEmoji,expiry:moodExpiry)}
        // Never manufacture a recado for any real contact.
        return chat.contactRecado ?? (chat.id==PixelStore.incomingDemoID ? .demo:nil)
    }
    private func replyToRecado(_ recado:PixelChatRecado){
        guard chat?.blocked != true,!selectionMode,!searchMode,!inlineVoice.isActive,recado.isActive(at:Date()) else{return}
        closeAttachments(animated:false)
        cancelStickerKeyboardHandoff()
        showStickerPack=false
        reply=Message(text:recado.display,mine:ownRecado,kind:"recado")
        composerFocused=true
    }
    private var subtitle:String {
        if chat?.title.hasPrefix("Minhas notas")==true{return "Suas mensagens"}
        if let chat,chat.isBroadcast{return "\(model.validBroadcastRecipients(Set(chat.broadcastRecipientIDs ?? [])).count) destinatários"}
        if let chat,chat.group { return pixelGroupMemberSubtitle(chat,conversations:model.conversations) }
        if chat?.isUnknownSender == true { return "Não está nos seus contatos" }
        return "Toque para mostrar os dados do contato"
    }
    private var matches:[Message] {
        guard !searchQuery.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty else { return [] }
        return (chat?.messages ?? []).reversed().filter{
            !pendingDeletion.contains($0.id) && ($0.text.localizedCaseInsensitiveContains(searchQuery) ||
            ($0.transcript?.localizedCaseInsensitiveContains(searchQuery) ?? false) ||
            ($0.quotedText?.localizedCaseInsensitiveContains(searchQuery) ?? false))
        }
    }
    private var motion: Animation? { reduceMotion ? nil : .snappy(duration:0.28) }
    // Capture before markRead clears the badge. Use the same snapshot during
    // this reading session even when the underlying history becomes read.
    private var visibleUnreadBoundary:PixelUnreadBoundary?{
        unreadBoundaryOwner==id ? openingUnreadBoundary:chat?.unreadBoundary
    }
    private func captureUnreadBoundary(){
        guard unreadBoundaryOwner != id else{return}
        openingUnreadBoundary=chat?.unreadBoundary
        unreadBoundaryOwner=id
    }
    private var validInitialHistoryTarget:UUID? {
        guard let target=initialMessageID,
              chat?.messages.contains(where:{$0.id==target})==true,
              !pendingDeletion.contains(target) else{return nil}
        return target
    }
    private var inlineVoiceAvailable:Bool{
        chat != nil && !selectionMode && !searchMode && !detail && !callCameraPreview &&
        chat?.blocked != true && chat?.groupPreferences?.leftGroup != true
    }

    var body:some View {
        if let peek{
            chatSurface(width:peek.viewport.width,height:peek.viewport.height,
                        top:peek.top,bottom:peek.bottom,viewportBottom:peek.top+peek.viewport.height)
        }else{
            messageActionPresentations(albumPresentations(attachmentPresentations(baseChatBody)))
        }
    }

    private var baseChatBody:some View {
        GeometryReader{geo in
            chatSurface(width:geo.size.width,height:geo.size.height,
                        top:geo.safeAreaInsets.top,bottom:geo.safeAreaInsets.bottom,
                        viewportBottom:geo.frame(in:.global).maxY)
        }
        .overlayPreferenceValue(PixelAttachmentSlot.self){anchor in
            GeometryReader{proxy in
                if let anchor,showAttach,!composerFocused {
                    let slot=proxy[anchor]
                    let slide=AnyTransition.offset(y:slot.height)
                    attachmentOverlay(slot:slot,proxy:proxy)
                        .transition(reduceMotion ? .identity : (documentRise == nil ? slide.combined(with:.opacity):slide))
                }
            }
        }
        .background(PixelNativeBackGestureBridge().frame(width:0,height:0))
        .toolbar(.hidden,for:.navigationBar)
        .toolbar(model.chatTabReturnTransition && !model.mediaTabBarHidden ? .visible:.hidden,for:.tabBar)
        .background(PixelDestinationTabBarAnchor(hidden:!model.chatTabReturnTransition || model.mediaTabBarHidden).frame(width:0,height:0))
        .navigationDestination(isPresented:$detail) {
            if chat?.isBroadcast==true{BroadcastDetailView(id:id)}
            else if chat?.group==true { GroupDetailView(id:id,onSearch:{detail=false;beginSearch()}) }
            else { ContactDetailView(id:id,onSearch:{detail=false;beginSearch()},authorized:true) }
        }
        .navigationDestination(isPresented:Binding(get:{viewedLiveLocation != nil},set:{if !$0{viewedLiveLocation=nil}})){
            if let message=viewedLiveLocation{
                PixelLiveLocationDetails(chatID:id,message:message,
                    senderName:message.mine ? model.profile.name+" (Você)":chat?.title ?? "Contato",
                    initials:message.mine ? profileInitials:chat?.initials ?? "?",
                    photo:message.mine ? model.profile.photoJPEG:chat?.groupPreferences?.photoJPEG)
            }
        }
        .navigationDestination(isPresented:Binding(get:{viewedStaticLocation != nil},set:{if !$0{viewedStaticLocation=nil}})){
            if let message=viewedStaticLocation{
                PixelStaticLocationDetails(message:message,
                    senderName:message.mine ? model.profile.name+" (Você)":chat?.title ?? "Contato")
            }
        }
        .onChange(of:detail){_,open in groupNavigationTabScope.setActive(open || openedContact != nil,model:model)}
        .onChange(of:openedContact != nil){_,open in groupNavigationTabScope.setActive(open || detail,model:model)}
        .onChange(of:viewedLiveLocation != nil || viewedStaticLocation != nil){_,open in locationNavigationTabScope.setActive(open,model:model)}
        .onAppear{if ownRecado{migrateProfileRecado(model)};groupNavigationTabScope.setActive(detail || openedContact != nil,model:model);locationNavigationTabScope.setActive(viewedLiveLocation != nil || viewedStaticLocation != nil,model:model);captureUnreadBoundary();model.activeChatID=id;model.chatScreenVisible=true;model.markRead(id);if showAttach{attachmentLibrary.refresh()}}
        .onDisappear{cancelDocumentReturn();if model.activeChatID==id{model.activeChatID=nil};model.chatScreenVisible=false;showDeleteSheet=false;outgoingFlight=nil;locationPreviewLoader.cancel();loadingLocationPreviewID=nil;cancelStickerKeyboardHandoff();inlineVoice.cancel();shakeFeedback.setVoiceBusy(shakeVoiceToken,busy:false);stopRecordingPlayback();messageMenu=nil;emojiTarget=nil;reactionDetailsTarget=nil;if !pendingDeletion.isEmpty{commitPendingDeletion()};voiceTranscriber.cancel();attachmentLibrary.stop();attachmentImport?.cancel();attachmentToken=UUID();attachmentImporting=false;cancelHistoryFollow()}
        .onChange(of:scenePhase){_,phase in if phase != .active{cancelDocumentReturn();showDeleteSheet=false;outgoingFlight=nil;if inlineVoice.isActive{inlineVoice.cancel()};stopRecordingPlayback();messageMenu=nil;emojiTarget=nil;reactionDetailsTarget=nil;if !pendingDeletion.isEmpty{commitPendingDeletion()}};if phase == .background {locationPreviewLoader.cancel();loadingLocationPreviewID=nil;inlineVoice.cancel();voiceTranscriber.cancel();attachmentLibrary.stop();attachmentImport?.cancel();attachmentToken=UUID();attachmentImporting=false};if phase == .active && showAttach{attachmentLibrary.refresh()}}
        .onChange(of:inlineVoiceAvailable){_,available in if !available{inlineVoice.cancel()}}
        .onChange(of:inlineVoice.isActive){_,active in shakeFeedback.setVoiceBusy(shakeVoiceToken,busy:active)}
        .onReceive(NotificationCenter.default.publisher(for:AVAudioSession.interruptionNotification)){notification in
            inlineVoice.interrupt(notification)
            if let type=notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
               type == AVAudioSession.InterruptionType.began.rawValue{stopRecordingPlayback()}
        }
        .task(id:inlineVoiceClockActive){
            guard inlineVoiceClockActive else{return}
            while !Task.isCancelled && inlineVoiceClockActive{
                do{try await Task.sleep(for:.milliseconds(150),tolerance:.milliseconds(20))}catch{return}
                guard !Task.isCancelled,inlineVoiceClockActive else{return}
                inlineVoice.tick()
            }
        }
        .task(id:playbackClockActive){
            guard playbackClockActive else{return}
            while !Task.isCancelled && playbackClockActive{
                do{try await Task.sleep(for:.milliseconds(80),tolerance:.milliseconds(10))}catch{return}
                guard !Task.isCancelled,playbackClockActive,let player=playback else{return}
                playbackPosition=player.currentTime
                if !player.isPlaying{stopRecordingPlayback();return}
            }
        }
        .fullScreenCover(isPresented:$showCamera,onDismiss:{
            if let asset=cameraPickedAsset{
                cameraPickedAsset=nil;cameraReview=true;cameraReviewSent=false
                closeAttachments();attachmentLibrary.selectAlbum(nil);attachmentLibrary.refresh()
                selectAttachmentAsset(asset,fromGallery:true)
            }else if !cameraPickedBatch.isEmpty{
                let batch=cameraPickedBatch;cameraPickedBatch=[]
                cameraReview=true;cameraReviewSent=false
                closeAttachments();beginCameraAlbumImport(batch)
            }else if cameraOpenGallery{
                cameraOpenGallery=false;closeAttachments()
                showPhotoPicker=true
            }else if videoDraft != nil{closeAttachments();showVideoDraft=true}
            else if photoDraft != nil{closeAttachments();showPhotoDraft=true}
        }){
            PixelCameraCapture(onVideo:{movie in videoDraft=movie;videoNoteDraft=false;savedVideoDraft=false;photoCaption="";cameraReview=true;cameraReviewSent=false},
                onGalleryAsset:{cameraPickedAsset=$0},onGalleryBatch:{cameraPickedBatch=$0},galleryHighQuality:attachmentHD,onGalleryQuality:{attachmentHD=$0},onOpenGallery:{cameraOpenGallery=true},
                onVideoNote:{movie in videoDraft=movie;videoNoteDraft=true;savedVideoDraft=false;photoCaption="";cameraReview=true;cameraReviewSent=false},
                onPhoto:{data in photoDraft=data;photoCaption="";cameraReview=true;cameraReviewSent=false})
        }
        .photosPicker(isPresented:$showPhotoPicker,selection:$pickedPhotos,maxSelectionCount:PixelAlbumMedia.limit,selectionBehavior:.ordered,matching:.any(of:[.images,.videos]))
        .onChange(of:pickedPhotos){_,items in
            guard !items.isEmpty else{return}
            if documentStep == .systemPhotos || documentStep.waiting { finishDocumentRoute() }
            pickedPhotos=[]
            if items.count>1{beginAlbumImport(items);return}
            guard let item=items.first else{return}
            Task{
                if item.supportedContentTypes.contains(where:{$0.conforms(to:.movie)}){
                    do{
                        guard let picked=try await item.loadTransferable(type:PixelPickedMovie.self) else{throw PixelVideoFiles.ImportError.unavailable}
                        defer{try? FileManager.default.removeItem(at:picked.url)}
                        videoDraft=try await PixelVideoFiles.importAsset(AVURLAsset(url:picked.url),highQuality:attachmentHD)
                        savedVideoDraft=false;photoCaption="";showVideoDraft=true
                    }catch{unavailable("Não foi possível abrir o vídeo. Limite de 2 minutos e 100 MB.")}
                }else if let raw=try? await item.loadTransferable(type:Data.self),let decoded=PixelPhotoJPEG.decode(raw,maxDimension:attachmentHD ? 2400:1400),let data=PixelPhotoJPEG.fitAttachment(decoded){
                    if let asset=PixelLivePhotoImporter.authorizedAsset(item){prepareLivePhotoDraft(data,asset:asset)}
                    else{presentPhotoDraft(data)}
                }
                else{unavailable("Não foi possível abrir a foto")}
            }
        }
        .fullScreenCover(isPresented:$showPhotoDraft,onDismiss:{
            if !savedLivePhotoDraft,let motion=livePhotoDraft{PixelVideoFiles.removeDraft(motion)}
            photoDraft=nil;photoCaption="";livePhotoDraft=nil;savedLivePhotoDraft=false;livePhotoUnavailable=false
            restoreCameraAfterReview()
        }){if let photoDraft{photoPreview(photoDraft)}}
        .fullScreenCover(item:$viewedPhoto,onDismiss:{
            photoZoomSource=nil
            if let target=photoJumpTarget{
                photoJumpTarget=nil;jumpTarget=nil
                DispatchQueue.main.async{jumpTarget=target}
            }
        }){message in
            photoViewer(message)
        }
        .fullScreenCover(isPresented:$showVideoDraft,onDismiss:{
            if !savedVideoDraft,let videoDraft{PixelVideoFiles.removeDraft(videoDraft)}
            videoDraft=nil;photoCaption="";savedVideoDraft=false;videoNoteDraft=false
            restoreCameraAfterReview()
        }){if let videoDraft{videoPreview(videoDraft)}}
        .quickLookPreview($openedDocumentURL)
        .fullScreenCover(item:$openedDocumentMetadata){m in
            PixelDocumentReadPreview(document:m.documentMetadata ?? .init(fileName:m.text))
        }
        .navigationDestination(isPresented:Binding(get:{openedContact != nil},set:{if !$0{openedContact=nil}})){
            if let card=openedContact{PixelSharedContactDetail(card:card)}
        }
        .navigationDestination(isPresented:Binding(get:{contactConversationID != nil},set:{if !$0{contactConversationID=nil}})){
            if let contactConversationID{ChatView(id:contactConversationID)}
        }
        .fullScreenCover(item:$viewedVideo){movie in PixelMovieViewer(media:movie,canShare:chat?.groupPreferences?.restricted != true)}
        .fullScreenCover(isPresented:$callCameraPreview){PixelCallCameraPreview(title:chat?.title ?? "Conversa")}
        .sheet(isPresented:$showLocation){
            PixelLocationShareSheet(onShare:{fix,jpeg in
                let saved=model.sendLocation(fix.latitude,longitude:fix.longitude,to:id,preview:jpeg,accuracy:fix.horizontalAccuracy)
                if saved{closeAttachments()}
                return saved
            },onRequest:{
                let created=model.sendLocationRequest(to:id)
                if created{closeAttachments()}
                return created
            },recipientName:previewRecipient,onLiveShare:{fix,jpeg,duration,caption in
                let saved=model.sendLiveLocationSimulation(fix,preview:jpeg,duration:duration,caption:caption,to:id)
                if saved{closeAttachments()}
                return saved
            })
        }
        .confirmationDialog("Parar de compartilhar localização em tempo real?",isPresented:Binding(get:{liveLocationStop != nil},set:{if !$0{liveLocationStop=nil}}),titleVisibility:.visible,presenting:liveLocationStop){message in
            Button("Parar de compartilhar",role:.destructive){
                model.stopLiveLocationSimulation(message.id,in:id)
                liveLocationStop=nil
            }
            Button("Cancelar",role:.cancel){liveLocationStop=nil}
        }message:{_ in Text("O compartilhamento local terminará nesta conversa.")}
        .alert("Microfone",isPresented:Binding(get:{inlineVoice.problem != nil},set:{if !$0{inlineVoice.problem=nil}})){
            if inlineVoice.permissionDenied{
                Button("Abrir Ajustes"){inlineVoice.problem=nil;if let url=URL(string:UIApplication.openSettingsURLString){UIApplication.shared.open(url)}}
            }
            Button("OK",role:.cancel){inlineVoice.problem=nil}
        }message:{Text(inlineVoice.problem ?? "")}
        .sheet(isPresented:$showAddUnknown){EditContactSheet(id:id)}
        .confirmationDialog("Bloquear este contato?",isPresented:$confirmUnknownBlock,titleVisibility:.visible){
            Button("Bloquear",role:.destructive){model.setBlocked(id,true);composerFocused=false;draft="";reply=nil}
            Button("Bloquear e denunciar",role:.destructive){model.reportSender(id,block:true);composerFocused=false;draft="";reply=nil;reportComplete=true}
            Button("Cancelar",role:.cancel){}
        }message:{Text("O envio de mensagens e ligações ficará bloqueado nesta demonstração local.")}
        .confirmationDialog("Denunciar contato?",isPresented:$confirmUnknownReport,titleVisibility:.visible){
            Button("Denunciar",role:.destructive){model.reportSender(id,block:false);reportComplete=true}
            Button("Denunciar e bloquear",role:.destructive){model.reportSender(id,block:true);composerFocused=false;draft="";reply=nil;reportComplete=true}
            Button("Cancelar",role:.cancel){}
        }message:{Text("A denúncia será registrada apenas nesta demonstração. Nenhuma mensagem será compartilhada com terceiros.")}
        .confirmationDialog("Marcar como confiável?",isPresented:$confirmTrust,titleVisibility:.visible){
            Button("Marcar como confiável"){model.markSenderTrusted(id)}
            Button("Cancelar",role:.cancel){}
        }message:{Text("O aviso inicial será ocultado. A pessoa não será adicionada à lista de contatos.")}
        .confirmationDialog("Desbloquear este contato?",isPresented:$confirmUnblock,titleVisibility:.visible){
            Button("Desbloquear"){model.setBlocked(id,false)}
            Button("Cancelar",role:.cancel){}
        }
        .alert("Denúncia registrada localmente",isPresented:$reportComplete){Button("OK",role:.cancel){}}message:{Text("Este protótipo não envia denúncias nem contatos reais.")}
        .alert("Mensagem inválida",isPresented:$showError){Button("OK",role:.cancel){}}message:{Text("Digite até 4.000 caracteres.")}
        .alert(notice ?? "Recurso",isPresented:$showNotice){Button("OK",role:.cancel){}}message:{Text("Este recurso é uma prévia visual; ainda não está conectado.")}
        .pixelBottomSheet(isPresented:$showDate) {
            PixelNavigationStack {
                ScrollView {
                    VStack {
                        DatePicker("Ir para data",selection:$jumpDate,in:...Date(),displayedComponents:.date).datePickerStyle(.graphical).padding()
                        Button("Ir para data"){
                            if let closest=chat?.messages.min(by:{abs($0.date.timeIntervalSince(jumpDate))<abs($1.date.timeIntervalSince(jumpDate))}){jumpTarget=nil;DispatchQueue.main.async{jumpTarget=closest.id}}
                            showDate=false
                        }.foregroundStyle(pixelGreen)
                    }
                }.scrollIndicators(.hidden)
                .navigationTitle("Pesquisar por data")
                .toolbar{ToolbarItem(placement:.cancellationAction){Button("Fechar"){showDate=false}}}
            }.presentationDetents([.medium,.large]).pixelBottomSheetLayout([.medium,.large])
        }
    }

    /// Use the thumbnail as the native transition source instead of
    /// presenting the entire viewer as an upward-sliding sheet.
    @ViewBuilder private func photoViewer(_ message:Message)->some View{
        let viewer=PixelChatPhotoViewer(chatID:id,initialID:message.id){target in
            // The viewer dismisses itself; wait for onDismiss before moving
            // the history so the animation retains its original thumbnail.
            photoJumpTarget=target
        }
        if #available(iOS 18.0,*),!reduceMotion,let photoZoomSource{
            viewer.navigationTransition(.zoom(sourceID:photoZoomSource,in:photoZoomNamespace))
        }else if #available(iOS 27.0,*){
            // No onscreen thumbnail (e.g. an overflow album item), or
            // Reduce Motion: fade rather than zoom from an unrelated cell.
            viewer.navigationTransition(.crossFade)
        }else{
            viewer
        }
    }
    private func openPhoto(_ message:Message,source:UUID?){
        guard viewedPhoto==nil else{return}
        photoZoomSource=source
        viewedPhoto=message
    }

    private func albumPresentations<V:View>(_ content:V)->some View{
        content
        .sheet(isPresented:$showAlbumDraft,onDismiss:{
            if !albumDraftSaved{PixelAlbumMedia.discard(albumDraftItems)}
            albumDraftItems=[];albumDraftSaved=false
            restoreCameraAfterReview()
        }){
            PixelAlbumDraftView(items:albumDraftItems){caption in
                if model.sendMediaAlbum(albumDraftItems,text:caption,to:id){
                    albumDraftSaved=true;cameraReviewSent=true;showAlbumDraft=false
                    return true
                }
                return false
            }
            .interactiveDismissDisabled(false)
        }
        .sheet(item:$viewedAlbum){request in
            PixelAlbumViewer(message:request.message,initialIndex:request.initialIndex,onPick:{index in
                guard let items=request.message.albumMedia,items.indices.contains(index) else{return}
                let media=items[index].message(parent:request.message)
                viewedAlbum=nil
                DispatchQueue.main.asyncAfter(deadline:.now()+0.3){openPhoto(media,source:nil)}
            })
        }
        .overlay{
            if attachmentImporting && !showAttach{
                ZStack{
                    Color.black.opacity(0.35).ignoresSafeArea()
                    VStack(spacing:14){
                        ProgressView()
                        Text("Preparando Live Photo…").font(.subheadline)
                        Button("Cancelar"){closeAttachments()}
                    }.padding(24).background(accountSheetBackground,in:RoundedRectangle(cornerRadius:24))
                }
            }else if let progress=albumImportProgress{
                ZStack{
                    Color.black.opacity(0.35).ignoresSafeArea()
                    VStack(spacing:14){
                        ProgressView(value:Double(progress),total:Double(max(1,albumImportTotal)))
                        Text("Preparando \(progress) de \(albumImportTotal) mídias").font(.subheadline)
                        Button("Cancelar"){cancelAlbumImport()}
                    }.padding(24).frame(maxWidth:280).background(accountSheetBackground,in:RoundedRectangle(cornerRadius:24))
                }
            }
        }
        .onChange(of:showPhotoPicker){_,shown in
            if !shown,pickedPhotos.isEmpty { documentStep.cancelled(.systemPhotos) }
            if !shown,!albumDraftItems.isEmpty,!showAlbumDraft,!albumDraftSaved{presentAlbumDraft(token:albumImportToken)}
        }
        .onDisappear{cancelAlbumImport()}
        .onChange(of:scenePhase){_,phase in if phase == .background{cancelAlbumImport()}}
    }

    private func attachmentPresentations<V:View>(_ content:V)->some View{
        content
        .pixelBottomSheet(isPresented:$showAttachmentGallery,onDismiss:{
            if let asset=pendingAttachmentAsset{
                if documentStep == .gallery { finishDocumentRoute() }
                pendingAttachmentAsset=nil;selectAttachmentAsset(asset,fromGallery:true)
            }else if pendingSystemPicker{
                if documentStep == .gallery { documentStep = .systemPhotos }
                pendingSystemPicker=false;closeAttachments();showPhotoPicker=true
            }else{attachmentLibrary.selectAlbum(nil);documentStep.cancelled(.gallery)}
        }){
            PixelChatPhotoGallery(library:attachmentLibrary,hd:$attachmentHD,
                onClose:{showAttachmentGallery=false},
                onSystemPicker:{pendingSystemPicker=true;showAttachmentGallery=false},
                onAsset:{asset in pendingAttachmentAsset=asset;showAttachmentGallery=false})
        }
        .sheet(isPresented:$showContactAttachment){
            PixelChatContactPicker{cards in
                let text=cards.map(\.name).joined(separator:"\n")
                let sent=model.sendLocalAttachment(Message(text:text,mine:true,kind:"contact",sharedContacts:cards),to:id)
                if sent{closeAttachments()}
                return sent
            }
        }
        .sheet(isPresented:$showPollAttachment){
            PixelChatPollEditor{question,options,multiple,closesAt in
                if model.sendLocalAttachment(Message(text:question,mine:true,kind:"poll",pollMetadata:.init(question:question,options:options,multiple:multiple,closesAt:closesAt)),to:id){closeAttachments()}
                else{unavailable("Não foi possível salvar a enquete")}
            }
        }
        .sheet(item:$pollVotesTarget){message in
            PixelPollVotesSheet(conversationID:id,messageID:message.id,avatarIndex:avatarIndex)
        }
        .sheet(isPresented:$showEventAttachment){
            AccountEventEditor(chatRecipient:id){event in
                if model.sendLocalAttachment(Message(text:event.title,mine:true,kind:"event",eventMetadata:.init(title:event.title,start:event.start,location:event.location)),to:id){
                    var events=(try? JSONDecoder().decode([LocalPixelEvent].self,from:attachmentEventData)) ?? []
                    events.append(event);if let data=try? JSONEncoder().encode(events){attachmentEventData=data}
                    closeAttachments()
                }
                else{unavailable("Não foi possível salvar o evento")}
            }.presentationDetents([.large])
        }
        .fullScreenCover(isPresented:$showPixAttachment){PixelNavigationStack{AccountPixKeyPreview()}}
        .pixelBottomSheet(isPresented:$showDocumentAttachment,onDismiss:documentMenuDismissed){
            PixelChatDocumentMenu{choice in pendingDocumentChoice=choice}
        }
        .fileImporter(isPresented:$showDocumentImporter,allowedContentTypes:[.item],
                      allowsMultipleSelection:false,onCompletion:documentImportFinished,
                      onCancellation:{documentStep.cancelled(.files)})
        .task(id:documentStep){await restoreDocumentGridIfNeeded()}
        .fullScreenCover(isPresented:$showDocumentPreview,onDismiss:{if !documentCommitted{documentPreview?.removeLocal()};documentPreview=nil;documentCommitted=false}){
            if let documentPreview{
                PixelDocumentSendPreview(document:documentPreview,recipient:previewRecipient,accent:accent,sendInk:pixelAccentActionIconInk){
                    caption in
                    let sent=model.sendLocalAttachment(Message(text:String(caption.prefix(4000)),mine:true,kind:"document",documentMetadata:documentPreview),to:id)
                    if sent{documentCommitted=true;closeAttachments();showDocumentPreview=false}
                    return sent
                }
            }
        }
        .onChange(of:attachmentLibrary.failed){_,failed in
            if failed{attachmentLibrary.failed=false;cameraReview=false;cameraReviewSent=false;unavailable("Não foi possível abrir a mídia selecionada")}
        }
    }

    private func messageActionPresentations<V:View>(_ content:V)->some View {
        content
        .navigationDestination(isPresented:Binding(get:{messageInfo != nil},set:{if !$0{messageInfo=nil}})) {
            if let message=messageInfo {
                PixelMessageInfoScreen(message:message,wallpaperChoice:wallpaperChoice,wallpaperPhoto:wallpaperPhoto,wallpaperBrightness:wallpaperBrightness,wallpaperPattern:wallpaperPattern){ width in
                    messageBubbleVisual(message,tail:true,maxWidth:width)
                }
            }
        }
        .pixelBottomSheet(isPresented:$showVoiceIntro,onDismiss:{
            if nextVoiceLanguage{nextVoiceLanguage=false;showVoiceLanguage=true}
            else{voiceTarget=nil}
        }) {
            PixelVoiceTranscriptIntro{nextVoiceLanguage=true;showVoiceIntro=false}
        }
        .sheet(isPresented:$showVoiceLanguage,onDismiss:{
            if voiceLanguageConfirmed,let message=voiceTarget{
                voiceLanguageConfirmed=false;transcriptionSetup=true;transcribeVoice(message,force:true)
            }
            voiceTarget=nil
        }) {
            ChatLanguageSheet(selection:$transcriptionLanguage,onSave:{voiceLanguageConfirmed=true})
        }
        .alert("Transcrição",isPresented:Binding(get:{transcribeError != nil},set:{if !$0{transcribeError=nil}})){
            Button("OK",role:.cancel){transcribeError=nil}
        }message:{Text(transcribeError ?? "")}
        .confirmationDialog("Denunciar mensagem?",isPresented:Binding(get:{reportMessage != nil},set:{if !$0{reportMessage=nil}}),titleVisibility:.visible){
            Button("Denunciar",role:.destructive){
                if let message=reportMessage{model.reportMessageLocally(message.id,in:id);reportMessageComplete=true}
                reportMessage=nil
            }
            Button("Cancelar",role:.cancel){reportMessage=nil}
        }message:{Text("A denúncia será registrada somente no protótipo local. Nenhuma mensagem será enviada a terceiros.")}
        .alert("Mensagem denunciada localmente",isPresented:$reportMessageComplete){Button("OK",role:.cancel){}}
        .pixelBottomSheet(item:$translationMessage){ message in
            PixelTranslationOptions(text:["document","file"].contains(message.kind ?? "") ? (pixelDocumentCaption(message) ?? ""):(message.text.isEmpty ? (message.transcript ?? ""):message.text)){ translated,language in
                model.setMessageTranslation(translated,language:language,message:message.id,in:id)
            }
        }
        .pixelBottomSheet(item:$stickerMessage){ message in
            PixelStickerDetail(library:stickerLibrary,message:message,contact:chat?.title ?? "Conversa"){ asset in
                sendStickerAsset(asset);stickerMessage=nil
            }
        }
        .sheet(item:$aiQuestion){ message in PixelMessageQuestionSheet(message:message) }
        .sheet(item:$sharePayload){ payload in PixelChatActivitySheet(payload:payload) }
        .sheet(isPresented:$forwardPicker){
            GroupMediaForwardSheet(groupID:id,messages:selectedMessages){ success in
                if success { forwardPicker=false; stopForwardSelection() }
            }
        }
        .allowsHitTesting(!showDeleteSheet)
        .accessibilityHidden(showDeleteSheet)
        .overlay(alignment:.bottom){
            if showDeleteSheet{
                PixelMessageDeleteSheet(count:selectedMessages.count,
                    allowEveryone:!selectedMessages.isEmpty && selectedMessages.allSatisfy(\.mine),
                    onDismiss:{withAnimation(motion){showDeleteSheet=false}}){everyone in
                    withAnimation(motion){showDeleteSheet=false}
                    confirmDeleteSelection(everyone:everyone)
                }
                .transition(reduceMotion ? .opacity:.move(edge:.bottom).combined(with:.opacity))
            }
        }
    }

    private func chatSurface(width:CGFloat,height:CGFloat,top:CGFloat,bottom:CGFloat,viewportBottom:CGFloat)->some View{
        // Compensate only the part of the real docked keyboard still
        // overlapping this viewport. Once the safe-area resize arrives,
        // the residual is zero, so the controls never rise twice.
        let searchLift:CGFloat = searchMode
            ? min(max(0,height-100),max(0,viewportBottom-(searchKeyboardTop ?? viewportBottom)))
            : 0
        return ScrollViewReader{reader in
            let surface=ZStack(alignment:.top){
                messageScroll(width:width,top:top,bottom:searchMode ? historyBottomReservation(safeBottom:bottom,searchLift:searchLift):0,reader:reader)
                    .background{
                        if searchMode{
                            GeometryReader{g in
                                Color.clear.preference(key:ChatHistoryOcclusionKey.self,
                                    value:ChatHistoryOcclusion(scrollBottom:g.frame(in:.global).maxY))
                            }
                        }
                    }
                    // In ordinary chat the real footer is a native scroll
                    // inset in the same layout pass. No measured/lagged fake
                    // spacer is inserted into the message history.
                    .safeAreaInset(edge:.bottom,spacing:0){
                        if !searchMode{
                            measuredChatFooter(height:height,bottom:bottom,width:width,viewportBottom:viewportBottom)
                        }
                    }
                    // Search keeps its separately measured overlay; ordinary
                    // chat respects the actual bottom/keyboard safe area.
                    .ignoresSafeArea(.container,edges:isPeek ? []:(searchMode ? [.top,.bottom]:[.top]))
                VStack(spacing:3) {
                    if selectionMode { forwardHeader }
                    else if searchMode { searchHeader }
                    else {
                        topHeader
                        if let pinnedMessage { pinnedBanner(pinnedMessage) }
                    }
                }.modifier(ChatHistoryTapProtected(enabled:lowerPanelsOpen))
                    .padding(.top,peek?.top ?? 0)
            }
            .overlayPreferenceValue(PixelChatRecadoAvatarKey.self){anchor in
                GeometryReader{proxy in
                    if let anchor,let recado=conversationRecado,!selectionMode,!searchMode,
                       !detail,pinnedMessage==nil{
                        PixelDeadlineView(deadline:recado.expiresAt){now in
                            if recado.isActive(at:now){
                                PixelChatRecadoBubble(recado:recado,avatar:proxy[anchor],
                                    viewportWidth:proxy.size.width,onTap:{replyToRecado(recado)})
                                    .id(id)
                            }
                        }
                    }
                }
            }
            .frame(maxWidth:.infinity,maxHeight:.infinity)
            if let peek{
                // A menu host has no device safe area. Restore it exactly once.
                surface.padding(.leading,peek.leading).padding(.trailing,peek.trailing)
                    .padding(.bottom,peek.bottom)
                    .background{chatWallpaper}
            }else{
                interactiveSurface(surface,width:width,height:height,bottom:bottom,viewportBottom:viewportBottom,
                                   searchLift:searchLift,reader:reader)
                    .background{chatWallpaper.ignoresSafeArea()}
            }
        }
    }

    private var chatWallpaper:some View{
        PixelWallpaper(choice:wallpaperChoice,imageData:wallpaperPhoto,brightness:wallpaperBrightness,
                       pattern:wallpaperPattern,parallax:!isPeek && wallpaperParallax,animateLive:!isPeek)
    }

    private func interactiveSurface<V:View>(_ surface:V,width:CGFloat,height:CGFloat,bottom:CGFloat,
                                            viewportBottom:CGFloat,searchLift:CGFloat,reader:ScrollViewProxy)->some View{
        surface
            // Pin the search overlay to precisely the measured viewport,
            // even when the history itself extends under the safe areas.
            .frame(width:searchMode ? max(1,width):nil,height:searchMode ? max(1,height):nil)
            .overlay(alignment:.bottom){
                if searchMode{
                    measuredChatFooter(height:height,bottom:bottom,width:width,viewportBottom:viewportBottom)
                        .background{
                            GeometryReader{g in
                                Color.clear.preference(key:ChatHistoryOcclusionKey.self,
                                    value:ChatHistoryOcclusion(footerTop:g.frame(in:.global).minY,composerFocused:composerFocused))
                            }
                        }
                        .offset(y:-searchLift)
                }
            }
            .overlay(alignment:.bottom) {
                if deletionToast {
                    deletedToastView.padding(.bottom,footerHeight+12)
                        .transition(.opacity.combined(with:.offset(y:6)))
                } else if copiedToast {
                    HStack(spacing:12) {
                        Image(systemName:"checkmark.circle").font(.system(size:17)).foregroundStyle(pixelGreen)
                        Text("Mensagem copiada").font(.system(size:14,weight:.semibold)).foregroundStyle(.white)
                    }.padding(.horizontal,19).frame(height:48)
                        .background(Color(white:0.17),in:Capsule())
                        .padding(.bottom,footerHeight+12)
                        .transition(.opacity.combined(with:.offset(y:6)))
                        .accessibilityLabel("Mensagem copiada")
                }
            }
            .overlayPreferenceValue(PixelMessageBoundsKey.self){ bounds in
                GeometryReader{ proxy in
                    ZStack{
                        if let flight=outgoingFlight{
                            let global=proxy.frame(in:.global)
                            let origin=flight.globalSource.offsetBy(dx:-global.minX,dy:-global.minY)
                            let destination=bounds[flight.id].map{proxy[$0]}
                            let rowWidth=min(292,max(150,width*0.82))
                            PixelOutgoingSendFlight(source:origin,target:destination,text:flight.message.text,
                                font:messageFont,fontDesign:themeFontDesign,fill:sentColor,ink:foreground(flight.message),
                                onFinished:{finishOutgoingFlight(flight.id)}){
                                messageBubbleVisual(flight.message,tail:true,maxWidth:rowWidth)
                            }
                            .id(flight.id).zIndex(4)
                        }
                        // A single layer survives the menu -> emoji -> menu
                        // handoff. Only its existing opacity is interpolated.
                        if messageMenu != nil || emojiTarget != nil || reactionDetailsTarget != nil{
                            Color.black.opacity(emojiTarget == nil && reactionDetailsTarget == nil ? 0.30:0.62)
                                .ignoresSafeArea()
                                .contentShape(Rectangle())
                                .onTapGesture{
                                    dismissReactionOverlay()
                                }
                                .accessibilityLabel(emojiTarget != nil ? "Fechar seletor de emojis":reactionDetailsTarget != nil ? "Fechar painel de reações":"Fechar menu da mensagem")
                                .accessibilityAction(.escape){dismissReactionOverlay()}
                                .transition(.opacity)
                        }
                        if let state=messageMenu,let anchor=bounds[state.message.id]{
                            PixelMessageMenuOverlay(rect:proxy[anchor],mine:state.message.mine,preferredMenuHeight:menuHeight(state.message),dismiss:closeMessageMenu) {
                                messageBubbleVisual(state.message,tail:state.tail,maxWidth:state.width)
                            } actions: {
                                messageMenuActions(state.message)
                            } reactions: {
                                messageReactions(state.message)
                            }
                            .opacity(emojiTarget == nil ? 1:0)
                            .allowsHitTesting(emojiTarget == nil)
                            .accessibilityHidden(emojiTarget != nil)
                            .transition(.opacity)
                        }
                        if let details=reactionDetailsTarget{
                            reactionDetailsPanel(details)
                                .opacity(emojiTarget == nil ? 1:0)
                                .allowsHitTesting(emojiTarget == nil)
                                .accessibilityHidden(emojiTarget != nil)
                                .transition(.move(edge:.bottom))
                                .zIndex(1)
                        }
                        if let message=emojiTarget{
                            PixelEmojiPicker(current:message.reaction ?? "",onClose:closeReactionPicker,onChoose:{ emoji in
                                chooseReaction(emoji,message:message)
                            })
                            .transition(.move(edge:.bottom))
                            .zIndex(2)
                        }
                    }
                }.allowsHitTesting(messageMenu != nil || emojiTarget != nil || reactionDetailsTarget != nil)
            }
            .onAppear{recordRestingComposerViewport(width:width,height:height,bottom:bottom,viewportBottom:viewportBottom)}
            .onChange(of:height){_,newHeight in recordRestingComposerViewport(width:width,height:newHeight,bottom:bottom,viewportBottom:viewportBottom)}
            .onChange(of:width){_,newWidth in recordRestingComposerViewport(width:newWidth,height:height,bottom:bottom,viewportBottom:viewportBottom)}
            .onChange(of:viewportBottom){_,newBottom in
                recordRestingComposerViewport(width:width,height:height,bottom:bottom,viewportBottom:newBottom)
                calibrateNativeKeyboard(width:width,viewportBottom:newBottom)
                reconcileStickerHandoff(maximum:max(100,height-170),viewportHeight:height,viewportBottom:newBottom,safeBottom:bottom,width:width)
            }
            .onReceive(NotificationCenter.default.publisher(for:UIResponder.keyboardWillChangeFrameNotification)){notification in
                recordSearchKeyboard(notification)
                nativeKeyboardSettled=false
            }
            .onReceive(NotificationCenter.default.publisher(for:UIResponder.keyboardDidChangeFrameNotification)){notification in
                recordSearchKeyboard(notification)
                recordNativeKeyboard(notification,width:width,viewportBottom:viewportBottom)
                reconcileStickerHandoff(maximum:max(100,height-170),viewportHeight:height,viewportBottom:viewportBottom,safeBottom:bottom,width:width)
            }
            .onReceive(NotificationCenter.default.publisher(for:UIResponder.keyboardDidHideNotification)){_ in
                if !composerFocused{nativeKeyboardSettled=false}
                reconcileStickerHandoff(maximum:max(100,height-170),viewportHeight:height,viewportBottom:viewportBottom,safeBottom:bottom,width:width)
            }
            .onReceive(NotificationCenter.default.publisher(for:UIResponder.keyboardWillHideNotification)){_ in
                searchKeyboardTop=nil
                nativeKeyboardSettled=false
            }
            .onChange(of:searchMode){_,active in
                if !active{searchKeyboardTop=nil}
            }
            .onPreferenceChange(ChatHistoryProtectedRectsKey.self){rects in
                if lowerPanelsOpen{historyProtectedRects=rects.filter{!$0.isEmpty && !$0.isNull}}
            }
            .onChange(of:lowerPanelsOpen){_,open in if !open{historyProtectedRects=[]}}
            .onPreferenceChange(PixelComposerFlightOriginKey.self){rect in
                if let rect{composerFlightOrigin=rect}
            }
            .onPreferenceChange(ChatComposerHeightKey.self){newHeight in
                if newHeight>0,abs(newHeight-composerBarHeight)>0.5{composerBarHeight=newHeight}
            }
            .onPreferenceChange(ChatHistoryOcclusionKey.self){measurement in
                guard searchMode,let overlap=measurement.overlap,
                      let focused=measurement.composerFocused,focused==composerFocused else{return}
                let changed=historyOverlapFocused != focused || (historyOverlap.map{abs($0-overlap)>0.5} ?? true)
                guard changed else{return}
                let shouldFollow=scrollNearBottom || historyFollowPending || !initialFooterMeasured
                historyOverlap=overlap;historyOverlapFocused=focused
                if shouldFollow,validInitialHistoryTarget==nil || Date()>=explicitScrollUntil{
                    scheduleHistoryFollow(reader)
                }
            }
            .onPreferenceChange(ChatFooterHeightKey.self){newHeight in
                guard newHeight>0 else{return}
                let firstMeasurement = !initialFooterMeasured
                initialFooterMeasured=true
                guard abs(newHeight-footerHeight)>0.5 else{return}
                let shouldFollow=scrollNearBottom || historyFollowPending || firstMeasurement
                footerHeight=newHeight
                // Native size-change anchoring follows the actual inset on
                // modern iOS: do not make a second delayed scroll jump.
                if #available(iOS 18.0,*),!searchMode{return}
                if firstMeasurement{
                    // The native initial anchor already positions the history.
                    // Reconcile the first measured footer without the delayed
                    // keyboard/attachment follow, or an animated push can
                    // briefly display the oldest messages.
                    guard validInitialHistoryTarget==nil,!historyUserScrolling,shouldFollow else{return}
                    DispatchQueue.main.async{
                        guard !historyUserScrolling,!searchMode,!selectionMode,Date()>=explicitScrollUntil else{return}
                        positionHistoryImmediately(reader)
                    }
                }else if shouldFollow{
                    scheduleHistoryFollow(reader)
                }
            }
            .onChange(of:composerFocused){_,focused in
                // Never run an animated bottom jump while keyboard geometry
                // still contains the previous sticker or attachment panel.
                if focused{
                    // Tapping the text field is the same handoff as tapping
                    // the keyboard icon; keep the panel until UIKit arrives.
                    if showStickerPack && !stickerKeyboardHandoff{beginStickerKeyboardHandoff()}
                    var transaction=Transaction(animation:nil);transaction.disablesAnimations=true
                    withTransaction(transaction){
                        // Keep only the outgoing sticker panel during the
                        // measured handoff; attachments close normally.
                        if !stickerKeyboardHandoff{showStickerPack=false}
                        stickerDismissOffset=0;closeAttachments(animated:false)
                    }
                }
                if !focused && stickerKeyboardHandoff{cancelStickerKeyboardHandoff()}
                if #available(iOS 18.0,*),!searchMode{return}
                if scrollNearBottom || historyFollowPending{scheduleHistoryFollow(reader)}
            }
    }

    private func measuredChatFooter(height:CGFloat,bottom:CGFloat,width:CGFloat,viewportBottom:CGFloat)->some View{
        chatFooter(maxPanelHeight:max(100,height-170),safeBottom:bottom,width:width,viewportHeight:height,viewportBottom:viewportBottom)
            .background{
                GeometryReader{g in Color.clear.preference(key:ChatFooterHeightKey.self,value:g.size.height)}
            }
            .modifier(ChatHistoryTapProtected(enabled:lowerPanelsOpen))
    }

    private func historyBottomReservation(safeBottom:CGFloat,searchLift:CGFloat)->CGFloat{
        // The scroll view itself already accounts for its native content
        // insets. Only the *uncovered* portion of the footer overlap needs
        // a spacer in the message history.
        let nativeInset=max(0,historyMetrics?.bottomInset ?? 0)
        if let historyOverlap,historyOverlapFocused==composerFocused{
            return max(0,historyOverlap-nativeInset)
        }
        // During focus handoff an outgoing sticker/attachment panel must
        // never become the keyboard's placeholder. The normal composer is
        // measured independently; its own keyboard-safe area is native.
        if composerFocused,!searchMode,!selectionMode{
            return max(0,composerBarHeight-nativeInset)
        }
        let containerBottom=restingComposerViewport>0 ? min(safeBottom,restingBottomSafeArea):safeBottom
        return max(0,footerHeight+max(0,containerBottom)+searchLift-nativeInset)
    }

    private enum OpeningTarget:Equatable{
        case message(UUID),unread(UUID),latest
    }
    private func openingTarget(_ rows:PixelChatHistory)->OpeningTarget{
        if let target=validInitialHistoryTarget{return .message(target)}
        if let first=rows.unreadAnchor{return .unread(first)}
        return .latest
    }
    private func positionOpening(_ target:OpeningTarget,reader:ScrollViewProxy){
        var transaction=Transaction(animation:nil)
        transaction.disablesAnimations=true
        withTransaction(transaction){
            switch target{
            case .message(let id):reader.scrollTo(id,anchor:.center)
            case .unread:reader.scrollTo("chat.unread.divider",anchor:.center)
            case .latest:positionHistoryImmediately(reader)
            }
        }
    }

    @ViewBuilder private func messageScroll(width:CGFloat,top:CGFloat,bottom:CGFloat,reader:ScrollViewProxy)->some View{
        let rows=PixelChatHistory(chat?.messages ?? [],excluding:pendingDeletion,
                                  boundary:visibleUnreadBoundary,captured:unreadBoundaryOwner==id)
        let scroll=ScrollView{
            messageHistory(rows,width:width,top:top,bottom:bottom)
        }.scrollIndicators(.hidden)
        let target=openingTarget(rows)
        let history=anchoredHistory(scroll,target:target)
        if isPeek{
            // Only move this menu's private viewport. SwiftUI cancels the
            // pending placement on dismissal or when the unread anchor moves.
            history.task(id:target){@MainActor in
                if #available(iOS 18.0,*),target == .latest{return}
                await Task.yield()
                guard !Task.isCancelled else{return}
                positionOpening(target,reader:reader)
            }
        }else{
            interactiveHistory(history,target:target,reader:reader)
        }
    }

    private func interactiveHistory<V:View>(_ history:V,target:OpeningTarget,reader:ScrollViewProxy)->some View{
        let scroll=history
            .scrollDismissesKeyboard(.interactively)
            .contentShape(Rectangle())
            .simultaneousGesture(SpatialTapGesture(coordinateSpace:.global).onEnded{value in
                dismissLowerPanelsFromBackground(at:value.location)
            },including:lowerPanelsOpen ? .all:.none)
            .onAppear{
                guard !usedInitialMessage else{return}
                usedInitialMessage=true
                if target != .latest{
                    protectExplicitHistoryScroll()
                }else if #available(iOS 18.0,*){
                    return // Native initial offset has already positioned the history.
                }
                DispatchQueue.main.async{
                    if target == .latest{
                        guard !historyUserScrolling,!searchMode,!selectionMode,Date()>=explicitScrollUntil else{return}
                    }
                    positionOpening(target,reader:reader)
                }
            }
            .onChange(of:chat?.messages.count ?? 0){old,new in
                if #available(iOS 18.0,*),!searchMode{
                    // Actual new messages may follow the end; resizing a
                    // keyboard or footer never runs this explicit scroll.
                    if new>old,!historyUserScrolling,(historyPinnedToLatest || composerFocused || lowerPanelsOpen){
                        historyPinnedToLatest=true
                        DispatchQueue.main.async{
                            guard !historyUserScrolling,!searchMode,!selectionMode else{return}
                            positionHistoryImmediately(reader)
                        }
                    }
                    return
                }
                if scrollNearBottom || composerFocused || historyFollowPending{scheduleHistoryFollow(reader)}
            }
            .onChange(of:searchQuery){_,_ in
                matchIndex=0
                if let m=matches.first{protectExplicitHistoryScroll();withAnimation(motion){reader.scrollTo(m.id,anchor:.center)}}
            }
            .onChange(of:matchIndex){_,index in
                if matches.indices.contains(index){protectExplicitHistoryScroll();withAnimation(motion){reader.scrollTo(matches[index].id,anchor:.center)}}
            }
            .onChange(of:jumpTarget){_,target in if let target{protectExplicitHistoryScroll();withAnimation(motion){reader.scrollTo(target,anchor:.center)}}}
        return trackedMessageScroll(scroll,reader:reader)
    }

    private func dismissLowerPanelsFromBackground(at point:CGPoint){
        guard lowerPanelsOpen,!historyProtectedRects.isEmpty,
              messageMenu==nil,emojiTarget==nil,reactionDetailsTarget==nil,
              !historyProtectedRects.contains(where:{$0.insetBy(dx:-1,dy:-1).contains(point)}) else{return}
        if showAttach{closeAttachments()}
        if showStickerPack{dismissStickerPanel()}
    }

    private func cancelHistoryFollow(){
        historyFollowTask?.cancel();historyFollowTask=nil;historyFollowPending=false
    }
    private func protectExplicitHistoryScroll(){
        cancelHistoryFollow();historyPinnedToLatest=false;explicitScrollUntil=Date().addingTimeInterval(0.65)
    }
    private func scheduleHistoryFollow(_ reader:ScrollViewProxy){
        guard !searchMode,!selectionMode,!historyUserScrolling,stickerDismissOffset<1,Date()>=explicitScrollUntil else{return}
        historyFollowTask?.cancel()
        historyFollowPending=true
        historyFollowTask=Task{ @MainActor in
            // Coalesce animated footer measurements and keyboard safe-area
            // changes. Keep the latest geometry, not a captured old height.
            try? await Task.sleep(for:.milliseconds(220))
            guard !Task.isCancelled else{return}
            historyFollowPending=false;historyFollowTask=nil
            guard !historyUserScrolling,!searchMode,!selectionMode,stickerDismissOffset<1,Date()>=explicitScrollUntil else{return}
            positionHistoryImmediately(reader)
        }
    }

    private func positionHistoryImmediately(_ reader:ScrollViewProxy){
        var transaction=Transaction(animation:nil);transaction.disablesAnimations=true
        withTransaction(transaction){
            if let metrics=historyMetrics,metrics.fits{
                if metrics.topOffset>1{reader.scrollTo("chat.history.top",anchor:.top)}
            }else{
                reader.scrollTo("bottom",anchor:.bottom)
            }
        }
    }

    @ViewBuilder private func anchoredHistory<V:View>(_ content:V,target:OpeningTarget)->some View{
        if #available(iOS 18.0,*) {
            let follow=isPeek ? target == .latest : (documentHistoryPinned || (historyPinnedToLatest && !historyUserScrolling && !searchMode && !selectionMode))
            content
                .defaultScrollAnchor(target == .latest ? .bottom:.top,for:.initialOffset)
                .defaultScrollAnchor(.top,for:.alignment)
                .defaultScrollAnchor(follow ? .bottom:nil,for:.sizeChanges)
        }else{content}
    }

    @ViewBuilder private func trackedMessageScroll<V:View>(_ content:V,reader:ScrollViewProxy)->some View{
        if #available(iOS 18.0,*) {
            content
                .onScrollGeometryChange(for:ChatHistoryScrollMetrics.self){geometry in
                    ChatHistoryScrollMetrics(contentHeight:geometry.contentSize.height,
                        visibleHeight:max(0,geometry.containerSize.height-geometry.contentInsets.top-geometry.contentInsets.bottom),
                        topOffset:geometry.contentOffset.y+geometry.contentInsets.top,
                        visibleMaxY:geometry.visibleRect.maxY,
                        bottomInset:geometry.contentInsets.bottom)
                }action:{old,new in
                    let shouldFollow=scrollNearBottom || historyFollowPending || old.nearBottom
                    historyMetrics=new;scrollNearBottom=new.nearBottom
                    if historyUserScrolling{historyPinnedToLatest=new.nearBottom}
                    if searchMode && new.resized(from:old) && (shouldFollow || new.fits){scheduleHistoryFollow(reader)}
                }
                .onScrollPhaseChange{_,phase in
                    let wasUserScrolling=historyUserScrolling
                    historyUserScrolling=phase == .tracking || phase == .interacting || phase == .decelerating
                    if historyUserScrolling{cancelHistoryFollow()}
                    else if wasUserScrolling{historyPinnedToLatest=historyMetrics?.nearBottom ?? scrollNearBottom}
                }
        }else{content}
    }

    @ViewBuilder private func chatFooter(maxPanelHeight:CGFloat,safeBottom:CGFloat,width:CGFloat,viewportHeight:CGFloat,viewportBottom:CGFloat)->some View{
        VStack(spacing:0){
            if selectionMode { forwardFooter }
            else if searchMode{searchControls}
            else if chat?.groupPreferences?.leftGroup==true{
                Text("Você saiu deste grupo").font(.footnote).foregroundStyle(pixelMuted).padding(12)
                    .frame(maxWidth:.infinity).pixelGlass(Capsule()).padding(.horizontal,16).padding(.vertical,8)
            }else if chat?.blocked==true{
                BlockedSenderBar{confirmUnblock=true}.padding(.horizontal,12).padding(.vertical,8)
            }else{
                if let c=chat,c.shouldShowSafetyReview,!composerFocused,!showStickerPack,!showAttach,!inlineVoice.isActive{
                    UnknownSenderPanel(conversation:c,maximumHeight:maxPanelHeight,
                        onAdd:{showAddUnknown=true},onBlock:{confirmUnknownBlock=true},
                        onReport:{confirmUnknownReport=true},onTrust:{confirmTrust=true})
                        .padding(.horizontal,12).padding(.bottom,4)
                }
                composer.padding(.horizontal,chat?.group==true ? 16:12).padding(.vertical,8)
                    .background{GeometryReader{g in
                        Color.clear.preference(key:ChatComposerHeightKey.self,value:g.size.height)
                    }}
                if showAttach && !composerFocused{
                    Color.clear.frame(height:min(318,max(185,maxPanelHeight*0.56)))
                        .anchorPreference(key:PixelAttachmentSlot.self,value:.bounds){$0}
                        .padding(.bottom,-max(0,safeBottom-3))
                        .allowsHitTesting(false).accessibilityHidden(true)
                } else if showStickerPack || stickerKeyboardHandoff {
                    stickerFooterPanel(maximum:maxPanelHeight,safeBottom:safeBottom,width:width,
                                       viewportHeight:viewportHeight,viewportBottom:viewportBottom)
                }
            }
        }
        // Intentionally no background: only individual glass controls and
        // the safety card have material; the bubbles remain visible behind.
    }

    private func recordRestingComposerViewport(width:CGFloat,height:CGFloat,bottom:CGFloat,viewportBottom:CGFloat){
        // Never overwrite the resting measurement with the shrinking keyboard
        // viewport during a handoff. A different orientation starts fresh.
        guard !composerFocused,stickerKeyboardPhase == .idle,height>0 else{return}
        if abs(restingComposerWidth-width)>2 || restingComposerViewport==0 || height>=restingComposerViewport-1{
            restingComposerWidth=width;restingComposerViewport=height;restingBottomSafeArea=bottom;restingComposerBottom=viewportBottom
        }
    }
    private func recordSearchKeyboard(_ notification:Notification){
        guard searchMode,
              let frame=(notification.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? NSValue)?.cgRectValue,
              let window=UIApplication.shared.connectedScenes.compactMap({$0 as? UIWindowScene})
                .filter({$0.activationState == .foregroundActive}).flatMap(\.windows).first(where:{$0.isKeyWindow}) else{return}
        let local=window.convert(frame,from:window.screen.coordinateSpace)
        let overlap=window.bounds.intersection(local)
        // Floating keyboards and external keyboards don't occupy a docked
        // bottom strip; they must not lift our entire controls.
        if !overlap.isNull,overlap.height>=100,overlap.width>=window.bounds.width*0.8,
           local.maxY>=window.bounds.maxY-3 {
            searchKeyboardTop=local.minY
        }else{
            searchKeyboardTop=nil
        }
    }
    private func recordNativeKeyboard(_ notification:Notification,width:CGFloat,viewportBottom:CGFloat){
        guard composerFocused,!searchMode,(!showStickerPack || stickerKeyboardHandoff),
              let frame=(notification.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? NSValue)?.cgRectValue,
              let window=UIApplication.shared.connectedScenes.compactMap({$0 as? UIWindowScene})
                .filter({$0.activationState == .foregroundActive}).flatMap(\.windows).first(where:{$0.isKeyWindow}) else{return}
        let local=window.convert(frame,from:window.screen.coordinateSpace)
        let overlap=window.bounds.intersection(local)
        // A floating/external keyboard or the dismissal frame isn't a valid
        // substitute for the docked keyboard height.
        guard !overlap.isNull,overlap.height>=140,overlap.width>=window.bounds.width*0.8,
              local.maxY>=window.bounds.maxY-3 else{return}
        lastKeyboardHeight=Double(overlap.height)
        lastKeyboardWidth=Double(width)
        nativeKeyboardSettled=true
        calibrateNativeKeyboard(width:width,viewportBottom:viewportBottom)
    }
    private func calibrateNativeKeyboard(width:CGFloat,viewportBottom:CGFloat){
        // Use the actual settled keyboard-safe bottom of the same chat
        // viewport and the resting bottom, rather than guessing from the
        // keyboard notification. Their difference is exactly the space the
        // native keyboard reserves above the resting safe area.
        guard nativeKeyboardSettled,composerFocused,!searchMode,
              abs(restingComposerWidth-width)<=2,restingComposerBottom>0 else{return}
        let lift=restingComposerBottom-viewportBottom
        guard lift>=140,lift<=restingComposerViewport-100 else{return}
        let measured=Double(lift+restingBottomSafeArea)
        if abs(lastKeyboardHeight-measured)>0.5{lastKeyboardHeight=measured}
        lastKeyboardWidth=Double(width)
    }
    private func stickerPanelTarget(maximum:CGFloat,safeBottom:CGFloat,width:CGFloat)->CGFloat{
        let normalBottom=restingComposerViewport>0 ? restingBottomSafeArea:safeBottom
        let restingMaximum=restingComposerViewport>0 ? max(100,restingComposerViewport-170):maximum
        // 328 pt is the supplied portrait-keyboard reference until the
        // device has provided a settled measurement for its current width.
        let fullHeight=lastKeyboardWidth==0 || abs(CGFloat(lastKeyboardWidth)-width)<=2
            ? CGFloat(lastKeyboardHeight):328
        return max(0,min(restingMaximum,fullHeight-normalBottom))
    }
    private func stickerHandoffGeometry(maximum:CGFloat,viewportHeight:CGFloat,viewportBottom:CGFloat,safeBottom:CGFloat,width:CGFloat)->PixelStickerHandoffGeometry{
        let target=stickerPanelTarget(maximum:maximum,safeBottom:safeBottom,width:width)
        let occupied=restingComposerBottom>0 ? max(0,restingComposerBottom-viewportBottom):max(0,restingComposerViewport-viewportHeight)
        return PixelStickerHandoffGeometry(target:target,occupied:occupied)
    }
    private func reconcileStickerHandoff(maximum:CGFloat,viewportHeight:CGFloat,viewportBottom:CGFloat,safeBottom:CGFloat,width:CGFloat){
        guard stickerKeyboardPhase != .idle else{return}
        let geometry=stickerHandoffGeometry(maximum:maximum,viewportHeight:viewportHeight,viewportBottom:viewportBottom,safeBottom:safeBottom,width:width)
        guard geometry.canFinish(phase:stickerKeyboardPhase,focused:composerFocused,nativeSettled:nativeKeyboardSettled) else{return}
        finishStickerKeyboardHandoff()
    }
    private func stickerFooterPanel(maximum:CGFloat,safeBottom:CGFloat,width:CGFloat,viewportHeight:CGFloat,viewportBottom:CGFloat)->some View{
        let geometry=stickerHandoffGeometry(maximum:maximum,viewportHeight:viewportHeight,viewportBottom:viewportBottom,safeBottom:safeBottom,width:width)
        let showContent=geometry.showsStickerContent(phase:stickerKeyboardPhase,wantsStickers:showStickerPack,focused:composerFocused)
        let reservation=max(0,geometry.reservation-(showContent ? stickerDismissOffset:0))
        return Group{
            if showContent{
                PixelStickerKeyboard(library:stickerLibrary,contact:chat?.title ?? "Conversa",dismissalOffset:$stickerDismissOffset,onDismiss:dismissStickerPanel,accent:accent,
                    gifs:(model.conversations.first{$0.id==PixelStore.gifCollectionDemoID}?.messages ?? []).filter{$0.kind=="gif"},
                    onGIF:{message in if !model.sendDemoGIF(message,to:id){unavailable("Não foi possível salvar o GIF")}},
                    onSend:{asset in sendStickerAsset(asset);showStickerPack=false},draft:draft,onDraft:{draft=$0})
                    .frame(height:geometry.target,alignment:.top)
            }else{pixelCard.accessibilityHidden(true).allowsHitTesting(false)}
        }.frame(height:reservation,alignment:.top).clipped()
            .background(alignment:.bottom){pixelCard.frame(height:max(0,safeBottom)).offset(y:safeBottom)}
            .allowsHitTesting(showContent).transition(.identity)
    }

    private func messageHistory(_ history:PixelChatHistory,width:CGFloat,top:CGFloat,bottom:CGFloat)->some View {
        let messages=history.messages
        let split=history.unreadIndex ?? history.endIndex
        let cal=Calendar.current
        let maxWidth=PixelChatPresentationGeometry.bubbleWidth(screenWidth:width)
        return LazyVStack(spacing:0) {
            Color.clear.frame(height:top+52+((pinnedMessage != nil && !searchMode && !selectionMode) ? 46:0)).id("chat.history.top")
            if chat?.isBroadcast==true{
                Text("Lista de transmissão · mensagens registradas somente neste dispositivo. Não há entrega real aos destinatários.").font(.caption).foregroundStyle(.white.opacity(0.9)).multilineTextAlignment(.center).padding(10).background(.black.opacity(0.55),in:RoundedRectangle(cornerRadius:13)).padding(.horizontal,32).padding(.vertical,12)
            }
            PixelEmptyConversationNotice(interactive:!isPeek,date:messages.first?.date ?? Date())
                .modifier(ChatHistoryTapProtected(enabled:lowerPanelsOpen))
                .padding(.top,PixelChatPresentationGeometry.messageTop).padding(.bottom,PixelChatPresentationGeometry.messageBottom)
                .accessibilityIdentifier("chat.start.notice")
            // The divider is a direct scroll target even before a distant
            // unread row has been materialized. Slices share the same array.
            ForEach(history[..<split],id:\.element.id){index,msg in
                historyRow(index,msg,history:history,calendar:cal,maxWidth:maxWidth)
            }
            if let first=history.unreadIndex{
                if first>0 && !cal.isDate(messages[first-1].date,inSameDayAs:messages[first].date){
                    historyDay(messages[first].date)
                }
                PixelUnreadMessageBand(count:history.unreadQuantity)
                    .padding(.vertical,6).id("chat.unread.divider")
                    .modifier(ChatHistoryTapProtected(enabled:lowerPanelsOpen))
            }
            ForEach(history[split...],id:\.element.id){index,msg in
                historyRow(index,msg,history:history,calendar:cal,maxWidth:maxWidth)
            }
            Color.clear.frame(height:max(10,bottom+10)).id("bottom")
        }
    }

    private func historyDay(_ date:Date)->some View{
        Text(chatDayTitle(date))
            .font(.system(size:13,weight:.semibold)).foregroundStyle(pixelInk)
            .padding(.horizontal,20).padding(.vertical,4)
            .background(pixelCard,in:Capsule())
            .modifier(ChatHistoryTapProtected(enabled:lowerPanelsOpen))
            .padding(.vertical,10)
            .accessibilityAddTraits(.isHeader)
    }

    private func historyRow(_ index:Int,_ msg:Message,history:PixelChatHistory,calendar:Calendar,maxWidth:CGFloat)->some View{
        let messages=history.messages
        let startsUnread=index==history.unreadIndex
        let newDay=index>0 && !calendar.isDate(messages[index-1].date,inSameDayAs:msg.date)
        let tail=index==messages.count-1 || index+1==history.unreadIndex || messages[index+1].mine != msg.mine || !calendar.isDate(messages[index+1].date,inSameDayAs:msg.date)
        let previousSame=index>0 && messages[index-1].mine==msg.mine
        return VStack(spacing:0){
            if newDay && !startsUnread{historyDay(msg.date)}
            messageRow(msg,tail:tail,maxWidth:maxWidth)
                .padding(.top,index==0 || newDay || startsUnread ? 0 : previousSame ? CGFloat(themeSpacing):CGFloat(themeSpacing+6))
                .id(msg.id)
        }
    }

    private func openSharedContact(_ card:PixelSharedContactCard){
        groupNavigationTabScope.setActive(true,model:model)
        openedContact=card
    }
    @ViewBuilder private var headerContactAvatar: some View {
        if chat?.isBroadcast == true {
            BroadcastAvatar(size:36)
        } else if chat?.showsPixelAvatarTimer == true {
            // Reveal the existing capsule material through the badge.
            PixelContactStatusAvatar(chat:chat,size:36,showsViewedRing:false)
                .overlay(alignment:.bottomTrailing) {
                    Circle().fill(Color.black).frame(width:19,height:19)
                        .offset(x:3.5,y:2.833).blendMode(.destinationOut)
                        .allowsHitTesting(false).accessibilityHidden(true)
                }
                .compositingGroup()
                .overlay(alignment:.bottomTrailing) {
                    Image("TimerHeader").renderingMode(.template).foregroundStyle(pixelInk)
                        .frame(width:19,height:19).offset(x:3.5,y:2.833)
                        .allowsHitTesting(false).accessibilityHidden(true)
                }
        } else {
            PixelContactStatusAvatar(chat:chat,size:36,showsViewedRing:false)
        }
    }

    private var topHeader:some View {
        HStack(spacing:8) {
            PixelChatBackButton(count:showBackBadge ? model.unreadMessageCount(excluding:id):0){dismiss()}
            Button {
                groupNavigationTabScope.setActive(true,model:model)
                detail=true
            } label: {
                HStack(spacing:5) {
                    headerContactAvatar
                        .anchorPreference(key:PixelChatRecadoAvatarKey.self,value:.bounds){$0}
                    VStack(alignment:.leading,spacing:1) {
                        Text(chat?.title ?? "Conversa").font(.system(size:16,weight:.semibold)).lineLimit(1)
                        if chat?.group==true || chat?.isBroadcast==true || chat?.isUnknownSender==true || chat?.title.hasPrefix("Minhas notas")==true {
                            Text(subtitle).font(.system(size:chat?.group==true ? 12:11)).foregroundStyle(pixelInk.opacity(0.82)).lineLimit(1)
                        }
                    }
                }.foregroundStyle(pixelInk).padding(.leading,3).padding(.trailing,13)
                    .frame(height:44).pixelGlass(Capsule(),interactive:true)
            }.buttonStyle(.plain).accessibilityLabel((chat?.title ?? "Conversa")+", "+subtitle)
            Spacer(minLength:0)
            if chat?.isBroadcast==true{
                PixelRoundButton(icon:"ellipsis",glyph:22,label:"Dados da lista"){detail=true}
            }else if chat?.group==true{
                Menu{
                    Button("Ligação de vídeo",systemImage:"video"){callCameraPreview=true}
                    Button("Ligação de voz",systemImage:"phone"){unavailable("Ligação em grupo")}
                }label:{
                    GroupVideoChevron(color:pixelInk).frame(width:34,height:24).frame(width:57,height:44)
                        .foregroundStyle(pixelInk).pixelGlass(Capsule(),interactive:true)
                }.buttonStyle(.plain).accessibilityLabel("Opções de ligação do grupo")
            }else{
            HStack(spacing:0) {
                Button{if chat?.blocked==true{confirmUnblock=true}else{callCameraPreview=true}}label:{Image(systemName:"video").font(.system(size:22)).frame(width:44,height:44).contentShape(Rectangle())}
                    .accessibilityLabel("Videoligação")
                Button{if chat?.blocked==true{confirmUnblock=true}else{unavailable("Ligação")}}label:{Image(systemName:"phone").font(.system(size:21)).frame(width:44,height:44).contentShape(Rectangle())}
                    .accessibilityLabel("Ligação")
            }.foregroundStyle(pixelInk).padding(.horizontal,5)
                .pixelGlass(Capsule(),interactive:true).buttonStyle(.plain)
            }
        }.padding(.horizontal,chat?.group==true ? 16:12).padding(.top,1).frame(maxWidth:.infinity,alignment:.top)
    }

    private func messageRow(_ m:Message,tail requestedTail:Bool,maxWidth:CGFloat)->some View {
        let tail=requestedTail && !isInlineMedia(m)
        let quickForward = !selectionMode && !restricted && (isInlineMedia(m) || ["document","file"].contains(m.kind ?? ""))
        let availableWidth = m.isMediaAlbum && quickForward ? max(120,maxWidth-4) : (selectionMode || quickForward ? max(120,maxWidth-30):maxWidth)
        let row=HStack(spacing:0) {
            if selectionMode {
                Image(systemName:selectedForForward.contains(m.id) ? "checkmark.circle.fill":"circle")
                    .font(.system(size:23,weight:.regular))
                    .foregroundStyle(selectedForForward.contains(m.id) ? accent:pixelInk.opacity(0.38))
                    .frame(width:42,height:44)
                    .accessibilityHidden(true)
            }
            if m.mine { Spacer(minLength:0) }
            if m.mine && quickForward { mediaForwardButton(m) }
            VStack(alignment:m.mine ? .trailing:.leading,spacing:m.reaction == nil ? 0:-12.5) {
                messageBubble(m,tail:tail,maxWidth:availableWidth)
                    .allowsHitTesting(!selectionMode)
                if let reaction=m.reaction {
                    Button{openReactionDetails(m)} label:{
                        PixelMessageReactionBadge(emoji:reaction)
                            .frame(width:44,height:44)
                            .contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityLabel("Reação "+reaction)
                        .accessibilityHint("Mostrar quem reagiu")
                        .modifier(ChatHistoryTapProtected(enabled:lowerPanelsOpen))
                        .padding(m.mine ? .trailing:.leading,tail ? 11:5)
                        .opacity(messageMenu?.message.id==m.id && emojiTarget==nil ? 0:1)
                        .allowsHitTesting(!selectionMode)
                        .transition(.scale(scale:0.35,anchor:m.mine ? .topTrailing:.topLeading).combined(with:.opacity))
                }
            }.padding(m.mine ? .trailing:.leading,tail ? 0:6)
            if !m.mine && quickForward { mediaForwardButton(m) }
            if !m.mine { Spacer(minLength:0) }
        }.padding(.horizontal,10).contentShape(Rectangle())
        return row.overlay {
            if selectionMode {
                Button { toggleForward(m.id) } label: { Color.clear.contentShape(Rectangle()) }
                    .buttonStyle(.plain)
                    .accessibilityLabel(chatMessageSnippet(m))
                    .accessibilityAddTraits(selectedForForward.contains(m.id) ? .isSelected:[])
            }
        }
    }

    private func mediaForwardButton(_ message:Message)->some View {
        Button{prepareForward(message)}label:{
            Image(systemName:"arrowshape.turn.up.right.fill").font(.system(size:16))
                .foregroundStyle(.white).frame(width:32,height:32).background(.gray.opacity(0.75),in:Circle())
                .frame(width:40,height:44).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel("Encaminhar mídia")
            .modifier(ChatHistoryTapProtected(enabled:lowerPanelsOpen))
    }

    private func foreground(_ m:Message)->Color { m.mine ? ChatColors.foreground(for:bubbleColor):themeReceived >= 0 ? ChatColors.foreground(for:themeReceived):pixelInk }
    private func metadata(_ m:Message)->Color { m.mine ? ChatColors.metadata(for:bubbleColor):themeReceived >= 0 ? ChatColors.metadata(for:themeReceived):receivedMetadataColor }

    // Keep the exact same silhouette for the background, visible content,
    // touch region and native context menu preview. The alignment frame
    // remains outside the preview shape to avoid a rectangular blur.
    @ViewBuilder private func messageBubble(_ m:Message,tail requestedTail:Bool,maxWidth:CGFloat)->some View {
        let tail=requestedTail && !isInlineMedia(m)
        let shape=ChatBubbleShape(mine:m.mine,tail:tail,cornerRadius:CGFloat(themeRadius))
        let bubble=messageBubbleVisual(m,tail:tail,maxWidth:maxWidth)
        if isPeek{
            bubble
        }else{
            bubble
                .modifier(ChatHistoryTapProtected(enabled:lowerPanelsOpen))
                .opacity((messageMenu?.message.id==m.id && emojiTarget==nil) || outgoingFlight?.id==m.id ? 0:1)
                .accessibilityHidden(outgoingFlight?.id==m.id)
                .allowsHitTesting(outgoingFlight?.id != m.id)
                .contentShape(.interaction,shape)
                .onLongPressGesture(minimumDuration:0.38) {
                    if !selectionMode && m.kind != "deleted" { openMessageMenu(m,tail:tail,width:maxWidth) }
                }
                .anchorPreference(key:PixelMessageBoundsKey.self,value:.bounds){[m.id:$0]}
                .accessibilityAction(named:Text("Opções da mensagem")) { openMessageMenu(m,tail:tail,width:maxWidth) }
                .accessibilityAction(named:Text("Responder")) { reply=m }
        }
    }
    private func messageBubbleVisual(_ m:Message,tail requestedTail:Bool,maxWidth:CGFloat)->some View {
        let tail=requestedTail && !isInlineMedia(m)
        let shape=ChatBubbleShape(mine:m.mine,tail:tail,cornerRadius:CGFloat(themeRadius))
        let sticker=m.kind=="sticker"
        let fullBleed=isInlineMedia(m) && (m.isMediaAlbum || m.videoMedia != nil || m.photoJPEG != nil || m.demoMediaIndex != nil)
        let quoted=chatQuote(m) != nil && !["deleted","voice","call","sticker","photo","image","gif","video","album","document","file","location","locationRequest","liveLocation","poll","link"].contains(m.kind ?? "")
        let document=["document","file"].contains(m.kind ?? "")
        let locationRequest=m.kind=="locationRequest" && m.locationRequestMetadata != nil
        let locationCard=m.kind=="location" && m.locationLatitude != nil && m.locationLongitude != nil
        let liveLocation=m.kind=="liveLocation" && m.liveLocationMetadata != nil
        let horizontal:CGFloat=fullBleed || sticker || locationRequest || locationCard || liveLocation ? 0 : (quoted || document) ? 4:12
        let innerWidth=max(100,maxWidth-2*horizontal-(tail ? 6:0))
        return VStack(alignment:.leading,spacing:6) {
            Group {
            switch m.kind {
            case "deleted":
                HStack(spacing:6){
                    Image(systemName:"nosign").font(.system(size:14))
                    Text(m.text).italic().font(.system(size:15))
                    timeView(m)
                }.foregroundStyle(metadata(m))
            case "voice":
                if let quote=chatQuote(m){
                    Button{
                        if let target=m.replyToID,chat?.messages.contains(where:{$0.id==target})==true{
                            jumpTarget=nil;DispatchQueue.main.async{jumpTarget=target}
                        }
                    }label:{
                        quoteBlock(author:quote.mine==true ? "Você":chat?.title ?? "Contato",text:quote.quote,
                            foreground:foreground(m),bodyForeground:foreground(m),
                            original:m.replyToID.flatMap{source in chat?.messages.first{$0.id==source}})
                    }.buttonStyle(.plain).frame(width:innerWidth,alignment:.leading)
                }
                voiceMessage(m,width:innerWidth)
            case "call":
                callMessage(m,width:innerWidth)
            case "sticker":
                stickerBubble(m)
            case "gif":
                if hasMediaThumbnail(m){gifMessage(m,width:innerWidth)}
                else{mediaMessage(m,width:innerWidth)}
            case "photo","image","video":
                if m.videoNote==true,let movie=m.videoMedia{
                    VStack(alignment:.trailing,spacing:4){
                        ZStack{
                            Circle().fill(Color.black)
                            if let data=movie.thumbnail,let ui=PixelImageCache.image(data){Image(uiImage:ui).resizable().scaledToFill()}
                            Image(systemName:"play.fill").font(.system(size:34,weight:.semibold)).foregroundStyle(.white)
                                .frame(width:56,height:56).background(.black.opacity(0.38),in:Circle())
                        }.frame(width:min(innerWidth,232),height:min(innerWidth,232)).clipShape(Circle())
                            .onTapGesture{viewedVideo=movie}.accessibilityLabel("Reproduzir recado de vídeo")
                        HStack(spacing:8){Text(chatDuration(movie.duration)).font(.caption);timeView(m)}
                            .padding(.horizontal,10).padding(.vertical,5).background(m.mine ? sentColor:themedReceived,in:Capsule())
                    }
                }else{mediaMessage(m,width:innerWidth)}
            case "album":
                if let items=m.albumMedia,!items.isEmpty{
                    VStack(alignment:.trailing,spacing:0){
                        PixelAlbumGrid(items:items,width:innerWidth,onOpen:{index in
                            if let index,items.indices.contains(index){openPhoto(items[index].message(parent:m),source:items[index].id)}
                            else{viewedAlbum=PixelAlbumViewRequest(message:m)}
                        },transitionNamespace:!isPeek && messageMenu==nil && !reduceMotion ? photoZoomNamespace:nil)
                        if !m.text.isEmpty{Text(m.text).font(.subheadline).frame(maxWidth:innerWidth-16,alignment:.leading).padding(8)}
                        timeView(m).padding(.horizontal,10).frame(height:26)
                    }
                }else{textMessage(m,width:innerWidth)}
            case "document","file":
                PixelChatDocumentContent(message:m,maximumWidth:innerWidth,
                    ink:foreground(m),secondary:metadata(m),
                    fill:ChatColors.quoteTint(for:m.mine ? bubbleColor:receivedHex),
                    captionFont:messageFont){
                    timeView(m)
                }
                .contentShape(Rectangle())
                .onTapGesture{
                    guard messageMenu==nil,!selectionMode else{return}
                    composerFocused=false
                    if !restricted,let url=m.documentMetadata?.localURL{openedDocumentURL=url}else{openedDocumentMetadata=m}
                }
                .accessibilityAddTraits(.isButton)
            case "link":
                if let url=pixelMessageLinks(m).first{VStack(alignment:.trailing,spacing:6){if !m.text.isEmpty{Text(m.text).font(.subheadline).frame(maxWidth:innerWidth,alignment:.leading)};SearchLinkCard(message:m,url:url).frame(width:innerWidth);timeView(m)}}else{textMessage(m,width:innerWidth)}
            case "liveLocation":
                if let live=m.liveLocationMetadata{
                    PixelLiveLocationBubble(message:m,live:live,width:innerWidth,ink:foreground(m),secondary:metadata(m),
                        initials:m.mine ? profileInitials:chat?.initials ?? "?",photo:m.mine ? model.profile.photoJPEG:chat?.groupPreferences?.photoJPEG,
                        onStop:messageMenu==nil && !selectionMode && m.mine ? {liveLocationStop=m}:nil,
                        onOpen:messageMenu==nil && !selectionMode ? {composerFocused=false;locationNavigationTabScope.setActive(true,model:model);viewedLiveLocation=m}:nil){active in
                        timeView(m,mediaOverlay:active)
                    }
                }else{textMessage(m,width:innerWidth)}
            case "locationRequest":
                if let request=m.locationRequestMetadata{
                    PixelLocationRequestBubble(request:request,mine:m.mine,width:innerWidth,
                        ink:foreground(m),secondary:metadata(m),
                        cardFill:ChatColors.quoteTint(for:m.mine ? bubbleColor:receivedHex),
                        onCancel:messageMenu==nil && !selectionMode && m.mine && !request.isCancelled ? {model.cancelLocationRequest(m.id,in:id)}:nil){
                        timeView(m)
                    }
                }else{textMessage(m,width:innerWidth)}
            case "location":
                if locationCard{
                    PixelLocationMapBubble(message:m,width:innerWidth,loading:loadingLocationPreviewID==m.id,
                        onLoad:messageMenu==nil && !selectionMode ? {if !isPeek{loadLocationPreview(m)}}:nil,
                        onOpen:messageMenu==nil && !selectionMode ? {composerFocused=false;locationNavigationTabScope.setActive(true,model:model);viewedStaticLocation=m}:nil){
                        timeView(m,mediaOverlay:true)
                    }
                }else{textMessage(m,width:innerWidth)}
            case "poll":
                if let poll=m.pollMetadata{
                    PixelPollBubble(poll:poll,width:innerWidth,ink:foreground(m),
                                    secondary:metadata(m),fill:m.mine ? sentColor:themedReceived,
                                    profileInitials:profileInitials,profilePhoto:model.profile.photoJPEG,
                                    avatarIndex:avatarIndex,canVote:messageMenu==nil && !selectionMode && chat?.blocked != true && chat?.groupPreferences?.leftGroup != true,
                                    canInspect:messageMenu==nil && !selectionMode,
                                    onVote:{index in model.toggleLocalPollVote(message:m.id,in:id,option:index)},
                                    onShowVotes:{guard messageMenu==nil,!selectionMode else{return};composerFocused=false;pollVotesTarget=m},
                                    passive:isPeek){
                        timeView(m)
                    }
                }else{textMessage(m,width:innerWidth)}
            case "contact":
                let cards=m.sharedContacts ?? m.text.split(separator:"\n").map{PixelSharedContactCard(name:String($0))}
                PixelSharedContactBubble(cards:cards,width:innerWidth,ink:foreground(m),secondary:metadata(m),onOpen:{card in
                    guard messageMenu==nil,!selectionMode else{return}
                    composerFocused=false;openSharedContact(card)
                },onChat:{card in
                    guard messageMenu==nil,!selectionMode else{return}
                    composerFocused=false
                    let target:UUID?=card.isSelf==true ? model.conversations.first(where:{$0.title.hasPrefix("Minhas notas")})?.id:card.sourceID.flatMap{model.chat($0)?.id}
                    if let target {if target != id{contactConversationID=target}}
                    else{openSharedContact(card)}
                }){timeView(m)}
            case "event":
                VStack(alignment:.leading,spacing:8){Label(m.eventMetadata?.title ?? m.text,systemImage:"calendar").font(.headline);if let event=m.eventMetadata{Text(event.start.formatted(date:.abbreviated,time:.shortened)).font(.subheadline);if let location=event.location,!location.isEmpty{Text(location).font(.caption)}};timeView(m).frame(maxWidth:.infinity,alignment:.trailing)}.frame(width:innerWidth,alignment:.leading)
            default:
                textMessage(m,width:innerWidth)
            }
        }
            if !document,!locationRequest,!locationCard,!liveLocation,let translated=m.translatedText,!translated.isEmpty,translated != m.text {
                VStack(alignment:.leading,spacing:5) {
                    Rectangle().fill(foreground(m).opacity(0.23)).frame(height:0.7)
                    Text(translated).font(.system(size:messageFont,design:PixelTheme.fontDesign(themeFontDesign))).fixedSize(horizontal:false,vertical:true)
                    Text("Traduzida"+(m.translationLanguage.map{" · "+$0} ?? ""))
                        .font(.system(size:11)).foregroundStyle(metadata(m))
                }.frame(maxWidth:innerWidth,alignment:.leading)
            }
        }
        .foregroundStyle(foreground(m))
        .padding(.horizontal,horizontal)
        .padding(.vertical,fullBleed || sticker || locationRequest || locationCard || liveLocation ? 0:(quoted || document) ? 4:8)
        .padding(m.mine ? .trailing:.leading,tail && !sticker ? 6:0)
        .background(sticker || m.videoNote==true ? Color.clear:locationCard ? Color(red:0.22,green:0.29,blue:0.36):(m.mine ? sentColor:themedReceived),in:shape)
        .clipShape(sticker ? ChatBubbleShape(mine:m.mine,tail:false,cornerRadius:0):shape)
    }

    @ViewBuilder private func textMessage(_ m:Message,width:CGFloat)->some View {
        if let quote=chatQuote(m) {
            ChatQuotedMessageLayout(maxContent:width,bodyInset:8,gap:6,bodyBottom:4){
                Button {
                    if let target=m.replyToID,chat?.messages.contains(where:{$0.id==target})==true {
                        jumpTarget=nil
                        DispatchQueue.main.async { jumpTarget=target }
                    }
                } label:{
                    quoteBlock(author:quote.mine.map{$0 ? "Você":(chat?.title ?? "Contato")} ?? "Mensagem respondida",
                               text:quote.quote,foreground:quote.mine == true && !m.mine ? pixelAdaptiveColor(dark:0x3BC2B8,light:0x177A72):foreground(m),background:ChatColors.quoteTint(for:m.mine ? bubbleColor:receivedHex),bodyForeground:foreground(m),original:m.replyToID.flatMap{source in chat?.messages.first{$0.id==source}})
                }.buttonStyle(.plain).accessibilityHint(m.replyToID != nil ? "Ir para a mensagem original":"")
                inlineText(quote.body,m,width:max(1,width-16),fillsProposal:true)
            }
        } else {
            inlineText(m.text,m,width:width)
        }
    }
    private func inlineText(_ text:String,_ m:Message,width:CGFloat,fillsProposal:Bool=false)->some View {
        ChatPeekTextLayout(text:text,font:messageFont,maxContent:width,gap:10,fillsProposal:fillsProposal,design:themeFontDesign) {
            Text(highlighted(text)).font(.system(size:messageFont,design:PixelTheme.fontDesign(themeFontDesign))).lineSpacing(1.5).fixedSize(horizontal:false,vertical:true)
            timeView(m)
        }
    }

    private func quoteBlock(author:String,text:String,foreground:Color,background:Color = .black.opacity(0.20),bodyForeground:Color,original:Message?=nil)->some View {
        let shape=RoundedRectangle(cornerRadius:16,style:.continuous)
        return HStack(spacing:8){
            VStack(alignment:.leading,spacing:5){
                Text(author).font(.system(size:max(12,messageFont-2),weight:.semibold)).foregroundStyle(foreground)
                HStack(spacing:4){
                    if let original,let symbol=replySymbol(original){Image(systemName:symbol).font(.caption2)}
                    Text(highlighted(original.map{chatReplySnippet($0)} ?? text))
                        .font(.system(size:max(11,messageFont-4))).lineLimit(3).fixedSize(horizontal:false,vertical:true)
                }.foregroundStyle(bodyForeground.opacity(0.84))
            }.padding(.vertical,11).padding(.leading,15).padding(.trailing,10)
            Spacer(minLength:0)
            if let original,(isInlineMedia(original) && hasMediaThumbnail(original)) || original.kind=="sticker" {
                Group{if original.kind=="sticker"{PixelStickerImage(data:original.photoJPEG)}else{DemoMediaThumbnail(message:original)}}
                    .frame(width:54,height:64).clipped()
            }
        }.fixedSize(horizontal:false,vertical:true)
            .background(background,in:shape)
            .overlay(alignment:.leading){Rectangle().fill(foreground).frame(width:4).allowsHitTesting(false)}
            .clipShape(shape)
    }
    private func openMessageMenu(_ message:Message,tail:Bool,width:CGFloat) {
        guard message.kind != "deleted",!selectionMode,emojiTarget==nil,reactionDetailsTarget==nil else{return}
        composerFocused=false
        searchFocused=false
        messageMenuMore=false
        withAnimation(motion){messageMenu=PixelMessageMenuState(message:message,tail:tail,width:width)}
    }
    private var reactionTransition:Animation?{reduceMotion ? nil:.easeInOut(duration:0.30)}
    private func closeMessageMenu() {
        withAnimation(emojiTarget != nil ? reactionTransition:motion){
            emojiTarget=nil;messageMenu=nil
        }
    }
    private func closeReactionPicker(){
        // Return either to the existing action menu or reaction details.
        guard emojiTarget != nil else{return}
        withAnimation(reactionTransition){emojiTarget=nil}
    }
    private func openReactionDetails(_ message:Message){
        guard !selectionMode,message.reaction != nil else{return}
        composerFocused=false;searchFocused=false
        withAnimation(reactionTransition){
            messageMenu=nil;emojiTarget=nil;reactionDetailsTarget=message
        }
    }
    private func reactionDetailsPanel(_ details:Message)->some View{
        let live=chat?.messages.first(where:{$0.id==details.id})
        return PixelMessageReactionDetails(reaction:live?.reaction,previous:details.reaction ?? "",
            initials:profileInitials,profilePhoto:model.profile.photoJPEG,avatarIndex:avatarIndex,
            onOpenPicker:{
                if let live{withAnimation(reactionTransition){emojiTarget=live}}
            },
            onRemove:{
                if let live,let reaction=live.reaction{
                    withAnimation(reactionTransition){model.toggleReaction(reaction,message:live.id,in:id)}
                }
            },
            onRestore:{
                if let live,live.reaction==nil,let previous=details.reaction{
                    withAnimation(reactionTransition){model.toggleReaction(previous,message:live.id,in:id)}
                }
            },
            onClose:closeReactionDetails)
    }
    private func chooseReaction(_ emoji:String,message:Message){
        withAnimation(reactionTransition){
            model.toggleReaction(emoji,message:message.id,in:id)
            if reactionDetailsTarget != nil{
                if let updated=chat?.messages.first(where:{$0.id==message.id}),updated.reaction != nil{
                    reactionDetailsTarget=updated
                }
                emojiTarget=nil
            }else{closeMessageMenu()}
        }
    }
    private func closeReactionDetails(){
        withAnimation(reactionTransition){emojiTarget=nil;reactionDetailsTarget=nil}
    }
    private func dismissReactionOverlay(){
        if emojiTarget != nil{closeReactionPicker()}
        else if reactionDetailsTarget != nil{closeReactionDetails()}
        else{closeMessageMenu()}
    }

    private func messageReactions(_ message:Message)->some View {
        let reactions=emojis.contains("🎉") ? emojis:emojis+["🎉"]
        return HStack(spacing:1) {
            ForEach(reactions,id:\.self){ emoji in
                Button {
                    withAnimation(reactionTransition){model.toggleReaction(emoji,message:message.id,in:id)}
                    closeMessageMenu()
                } label:{
                    Text(emoji).font(.system(size:29)).minimumScaleFactor(0.7)
                        .frame(maxWidth:.infinity).frame(height:48)
                        .background(message.reaction==emoji ? .white.opacity(0.18):.clear,in:Circle())
                }.buttonStyle(.plain).accessibilityLabel("Reagir com "+emoji)
            }
            Button{
                // Keep the underlying menu state alive while the panel rises.
                // There is no intervening clear frame or second modal scrim.
                withAnimation(reactionTransition){emojiTarget=message}
            }label:{
                Image(systemName:"plus").font(.system(size:22))
                    .frame(width:36,height:36).pixelGlass(Circle(),interactive:true)
                    .frame(minWidth:38,minHeight:44)
            }.buttonStyle(.plain).accessibilityLabel("Mais emojis")
        }.padding(.horizontal,7)
    }

    private func menuButton(_ title:String,_ icon:String,destructive:Bool=false,action:@escaping()->Void)->some View {
        Button(action:action) { PixelMessageMenuLabel(title:title,icon:icon,destructive:destructive) }
            .buttonStyle(.plain)
    }

    private func isInlineMedia(_ m:Message)->Bool {["photo","image","gif","video","album"].contains(m.kind ?? "")}
    private func hasMediaThumbnail(_ m:Message)->Bool { m.isMediaAlbum || m.photoJPEG != nil || m.videoMedia?.thumbnail != nil || m.demoMediaIndex != nil }
    private func replySymbol(_ m:Message)->String? {
        switch m.kind {
        case "voice":return "mic"
        case "video":return "video.fill"
        case "gif":return "gif"
        case "locationRequest","location","liveLocation":return "location.fill"
        case "image","photo":return "camera.fill"
        case "album":return "photo.on.rectangle"
        case "document","file":return "doc.fill"
        case "sticker":return "face.smiling"
        default:return nil
        }
    }
    private func hasVisibleTranscript(_ m:Message)->Bool {
        m.transcript != nil && (m.recordedAudio != nil || shownTranscripts.contains(m.id))
    }
    private func menuHeight(_ message:Message)->CGFloat {
        if message.kind=="voice" && hasVisibleTranscript(message) {
            return messageMenuMore ? 200:(message.mine ? 360:320)
        }
        if message.kind=="voice" || isInlineMedia(message) || message.kind=="sticker" {return 310}
        return 280
    }
    private func respondTo(_ message:Message) {
        closeMessageMenu();reply=message
        if isInlineMedia(message) || message.kind=="voice" || message.kind=="sticker" {composerFocused=true}
    }
    private func prepareForward(_ message:Message) {
        closeMessageMenu();selectedForForward=[message.id];withAnimation(motion){forwardingMode=true}
    }
    private func prepareDelete(_ message:Message) {
        closeMessageMenu();selectedForForward=[message.id];withAnimation(motion){deletingMode=true}
    }
    private func pinAction(_ message:Message)->some View {
        menuButton(chat?.pinnedMessageID==message.id ? "Desafixar":"Fixar","pin"){
            closeMessageMenu();model.togglePinnedMessage(message.id,in:id)
        }
    }
    private func infoAction(_ message:Message)->some View {
        menuButton("Dados","info.circle"){closeMessageMenu();messageInfo=message}
    }
    private func favoriteAction(_ message:Message)->some View {
        menuButton(message.starred==true ? "Desfavoritar":"Favoritar",message.starred==true ? "star.slash":"star"){
            closeMessageMenu();model.toggleStar(message.id,in:id)
        }
    }
    private func reportAction(_ message:Message)->some View {
        menuButton("Denunciar","exclamationmark.triangle") {
            closeMessageMenu();reportMessage=message
        }
    }
    private func deleteAction(_ message:Message)->some View {
        menuButton("Apagar","trash",destructive:true){prepareDelete(message)}
    }
    private func moreAction()->some View {
        VStack(spacing:0) {
            Rectangle().fill(.white.opacity(0.14)).frame(height:0.7).padding(.horizontal,23).padding(.vertical,9)
            menuButton("Mais…","ellipsis.circle"){withAnimation(motion){messageMenuMore.toggle()}}
        }
    }
    @ViewBuilder private func messageMenuActions(_ message:Message)->some View {
        VStack(spacing:0) {
            if message.kind=="sticker" {
                menuButton("Responder","arrowshape.turn.up.left"){respondTo(message)}
                if !restricted {menuButton("Encaminhar","arrowshape.turn.up.right"){prepareForward(message)}}
                menuButton("Ver figurinha","sticker"){closeMessageMenu();stickerMessage=message}
                if message.mine{infoAction(message)}
                menuButton(stickerLibrary.favorite(message) ? "Remover das favoritas":"Adicionar às favoritas",stickerLibrary.favorite(message) ? "star.slash":"star"){
                    closeMessageMenu();stickerLibrary.toggleFavorite(message)
                }
                pinAction(message)
                if !message.mine{reportAction(message)}
                deleteAction(message)
            } else if message.kind=="locationRequest" || message.kind=="liveLocation"{
                menuButton("Responder","arrowshape.turn.up.left"){respondTo(message)}
                pinAction(message)
                if message.mine{infoAction(message)}
                favoriteAction(message)
                if !message.mine{reportAction(message)}
                deleteAction(message)
            } else if isInlineMedia(message) {
                menuButton("Responder","arrowshape.turn.up.left"){respondTo(message)}
                if !restricted {
                    menuButton("Encaminhar","arrowshape.turn.up.right"){prepareForward(message)}
                    menuButton("Perguntar à IA do Pixel","pixel.ai"){closeMessageMenu();aiQuestion=message}
                }
                pinAction(message)
                if message.mine {infoAction(message)}
                favoriteAction(message)
                if !message.mine {reportAction(message)}
                deleteAction(message)
            } else if message.kind=="voice" {
                if messageMenuMore && hasVisibleTranscript(message) {
                    pinAction(message)
                    if !message.mine{reportAction(message)}
                    else{menuButton("Traduzir","translate"){closeMessageMenu();translationMessage=message}}
                    deleteAction(message);moreAction()
                } else {
                    if hasVisibleTranscript(message) {
                        menuButton("Idioma de transcrição","text.bubble"){
                            closeMessageMenu();voiceTarget=message;voiceLanguageConfirmed=false;showVoiceLanguage=true
                        }
                    } else {
                        menuButton("Transcrever","text.bubble"){closeMessageMenu();transcribeVoice(message)}
                    }
                    menuButton("Responder","arrowshape.turn.up.left"){respondTo(message)}
                    if !restricted {menuButton("Encaminhar","arrowshape.turn.up.right"){prepareForward(message)}}
                    if hasVisibleTranscript(message){menuButton("Copiar","doc.on.doc"){copyMessage(message)}}
                    if message.mine{infoAction(message)}
                    favoriteAction(message)
                    if !hasVisibleTranscript(message){
                        pinAction(message)
                        if !message.mine{reportAction(message)}
                    }
                    deleteAction(message)
                    if hasVisibleTranscript(message){moreAction()}
                }
            } else {
                if messageMenuMore {
                    pinAction(message)
                    if message.mine{infoAction(message)}
                    favoriteAction(message)
                    if !["document","file"].contains(message.kind ?? "") || pixelDocumentCaption(message) != nil{
                        menuButton("Traduzir","translate"){
                            closeMessageMenu()
                            let text=["document","file"].contains(message.kind ?? "") ? (pixelDocumentCaption(message) ?? ""):(message.text.isEmpty ? (message.transcript ?? ""):message.text)
                            if !text.isEmpty{translationMessage=message}else{unavailable("Nenhum texto para traduzir")}
                        }
                    }
                    if !message.mine{reportAction(message)}
                } else {
                    menuButton("Responder","arrowshape.turn.up.left"){respondTo(message)}
                    if !restricted{menuButton("Encaminhar","arrowshape.turn.up.right"){prepareForward(message)}}
                    menuButton("Copiar","doc.on.doc"){copyMessage(message)}
                    if !restricted{menuButton("Perguntar à IA do Pixel","pixel.ai"){closeMessageMenu();aiQuestion=message}}
                }
                deleteAction(message);moreAction()
            }
        }
    }
    private func transcribeVoice(_ message:Message,force:Bool=false) {
        guard message.kind=="voice" else{return}
        if !transcriptionSetup {
            voiceTarget=message;nextVoiceLanguage=false;showVoiceIntro=true;return
        }
        if let transcript=message.transcript,!transcript.isEmpty,(!force || message.recordedAudio==nil) {
            withAnimation(motion){shownTranscripts.insert(message.id)}
            return
        }
        voiceTranscriber.start(message:message,language:transcriptionLanguage,onDone:{ text in
            model.setVoiceTranscript(text,message:message.id,in:id)
            withAnimation(motion){shownTranscripts.insert(message.id)}
        },onError:{transcribeError=$0})
    }

    private func copyMessage(_ message:Message) {
        UIPasteboard.general.string=message.kind=="voice" ? (message.transcript ?? chatReplySnippet(message)):(message.text.isEmpty ? chatMessageSnippet(message):message.text)
        closeMessageMenu()
        let token=UUID();toastToken=token
        withAnimation(motion){copiedToast=true}
        DispatchQueue.main.asyncAfter(deadline:.now()+1.65){
            guard toastToken==token else{return}
            withAnimation(motion){copiedToast=false}
        }
    }
    private func toggleForward(_ message:UUID) {
        if forwardingMode && chat?.messages.first(where:{$0.id==message})?.kind=="deleted" {return}
        if selectedForForward.contains(message){selectedForForward.remove(message)}
        else{selectedForForward.insert(message)}
    }
    private func stopForwardSelection() {
        withAnimation(motion){forwardingMode=false;deletingMode=false;selectedForForward=[]}
    }
    private var forwardHeader:some View {
        HStack(spacing:8) {
            HStack(spacing:5) {
                Avatar(initials:chat?.initials ?? "?",color:chat?.color ?? 0,size:36,photoJPEG:chat?.groupPreferences?.photoJPEG)
                Text(chat?.title ?? "Conversa").font(.system(size:17,weight:.semibold)).lineLimit(1)
            }.padding(.leading,4).padding(.trailing,13).frame(height:44).pixelGlass(Capsule())
            Spacer()
            PixelRoundButton(icon:"xmark",glyph:24,label:"Cancelar seleção"){stopForwardSelection()}
        }.padding(.horizontal,12).padding(.top,1)
    }
    private var forwardFooter:some View {
        HStack(spacing:0) {
            if deletingMode {
                Button{withAnimation(motion){showDeleteSheet=true}}label:{
                    Image(systemName:"trash").font(.system(size:23)).frame(width:48,height:44)
                }.buttonStyle(.plain).disabled(selectedForForward.isEmpty).accessibilityLabel("Apagar selecionadas")
                Spacer(minLength:8)
                selectionCount.padding(.trailing,14)
            } else {
                Button{forwardPicker=true}label:{
                    Image(systemName:"arrowshape.turn.up.right").font(.system(size:24)).frame(width:48,height:44)
                }.buttonStyle(.plain).disabled(selectedForForward.isEmpty || restricted).accessibilityLabel("Encaminhar mensagens")
                selectionCount.frame(maxWidth:.infinity)
                Button {
                    guard !restricted else{return}
                    sharePayload=PixelChatMessageShare.prepare(selectedMessages)
                }label:{Image(systemName:"square.and.arrow.up").font(.system(size:24)).frame(width:48,height:44)}
                    .buttonStyle(.plain).disabled(selectedForForward.isEmpty || restricted).accessibilityLabel("Compartilhar mensagens")
            }
        }.foregroundStyle(pixelInk).padding(3).pixelGlass(Capsule(),interactive:true)
            .padding(.horizontal,16).padding(.vertical,8)
    }
    private var selectionCount:some View {
        Text("\(selectedForForward.count) "+(selectedForForward.count==1 ? "selecionada":"selecionadas"))
            .font(.system(size:17))
    }
    private func confirmDeleteSelection(everyone:Bool) {
        let ids=Set(selectedMessages.map(\.id))
        guard !ids.isEmpty else{return}
        if !pendingDeletion.isEmpty { commitPendingDeletion() }
        stopForwardSelection()
        if everyone {
            model.deleteForEveryoneDemo(ids,from:id)
        } else {
            // The media files are not removed during the undo interval.
            // Hide the rows immediately, then commit only when the timer expires.
            let token=UUID();deletionToken=token;deletedCount=ids.count
            withAnimation(motion){pendingDeletion=ids;deletionToast=true}
            DispatchQueue.main.asyncAfter(deadline:.now()+5) {
                guard deletionToken==token else{return}
                commitPendingDeletion()
            }
        }
    }
    private func commitPendingDeletion() {
        for messageID in pendingDeletion { model.removeMessage(messageID,from:id) }
        pendingDeletion=[];deletionToast=false;deletionToken=UUID()
    }
    private func undoDeletion() {
        deletionToken=UUID()
        withAnimation(motion){pendingDeletion=[];deletionToast=false}
    }
    private var deletedToastView:some View {
        HStack(spacing:10) {
            Text(deletedCount==1 ? "Mensagem apagada para mim.":"\(deletedCount) mensagens apagadas para mim.")
                .font(.system(size:13.5,weight:.semibold)).lineLimit(2)
            Button{undoDeletion()}label:{
                Text("Desfazer").font(.system(size:14,weight:.semibold)).foregroundStyle(pixelGreen)
                    .padding(.horizontal,12).frame(height:30).background(.white.opacity(0.10),in:Capsule())
            }.buttonStyle(.plain)
        }.foregroundStyle(.white).padding(.horizontal,14).padding(.vertical,9)
            .background(Color(white:0.17),in:Capsule()).padding(.horizontal,16)
    }
    private func pinnedBanner(_ message:Message)->some View {
        HStack(spacing:8) {
            Image(systemName:"pin.fill").font(.system(size:18))
            Button{
                jumpTarget=nil;DispatchQueue.main.async{jumpTarget=message.id}
            }label:{Text(chatMessageSnippet(message)).font(.system(size:14)).lineLimit(1).frame(maxWidth:.infinity,alignment:.leading)}
                .buttonStyle(.plain).accessibilityLabel("Ir para mensagem fixada")
            Button{model.togglePinnedMessage(message.id,in:id)}label:{Image(systemName:"xmark").font(.system(size:15)).frame(width:36,height:36)}.buttonStyle(.plain).accessibilityLabel("Desafixar mensagem")
        }.foregroundStyle(pixelInk).padding(.leading,14).frame(height:40).pixelGlass(Capsule()).padding(.horizontal,12)
    }

    private func timeView(_ m:Message,mediaOverlay:Bool=false)->some View {
        let color=mediaOverlay ? Color.white:metadata(m)
        return HStack(spacing:3) {
            if m.starred==true{Image(systemName:"star.fill").font(.system(size:10,weight:.regular)).foregroundStyle(color).accessibilityLabel("Favorita")}
            Text(m.date,style:.time).font(.system(size:timeFont))
            if m.mine && (m.isMediaAlbum || chat?.isBroadcast==true || m.photoJPEG != nil || m.videoMedia != nil || m.recordedAudio != nil || m.locationLatitude != nil || m.kind=="locationRequest" || ["document","file"].contains(m.kind ?? "")){Text("Local").font(.system(size:timeFont))}
            else if m.mine {
                PixelDoubleCheck().stroke(color,style:StrokeStyle(lineWidth:1.25,lineCap:.round,lineJoin:.round)).frame(width:15,height:10)
            }
        }.foregroundStyle(color).fixedSize(horizontal:true,vertical:false)
    }

    private func voiceMessage(_ m:Message,width:CGFloat)->some View {
        let expanded=hasVisibleTranscript(m) || voiceTranscriber.processingID==m.id
        let selected=playingMessage==m.id
        let actualDuration=selected ? playback?.duration ?? 0:0
        let fraction=actualDuration>0 ? playbackPosition/actualDuration:0
        let seek:((Double)->Void)? = m.recordedAudio != nil ? {fraction in seekRecording(m,fraction:fraction)}:nil
        return VStack(alignment:.leading,spacing:3) {
            PixelVoiceMessageContent(message:m,initials:m.mine ? profileInitials:chat?.initials ?? "?",
                avatarColor:m.mine ? avatarIndex%5:chat?.color ?? 0,
                photo:m.mine ? model.profile.photoJPEG:chat?.groupPreferences?.photoJPEG,
                ink:foreground(m),secondary:metadata(m),accent:accent,width:width,timeFont:timeFont,
                selected:selected,playing:selected && !playbackPaused,progress:fraction,
                elapsed:selected ? Int(max(0,playbackPosition)):nil,speed:Float(playbackSpeed),
                onPlay:{if let data=m.recordedAudio{toggleRecordingPlayback(m.id,data:data)}else{unavailable("Áudio de demonstração")}},
                onSpeed:{cycleVoicePlaybackSpeed()},
                onSeek:seek){
                    if !expanded{timeView(m)}
                }
            if voiceTranscriber.processingID==m.id {
                HStack(spacing:8){ProgressView();Text("Transcrevendo…").font(.caption)}.foregroundStyle(metadata(m))
            } else if hasVisibleTranscript(m),let transcript=m.transcript {
                Text(highlighted("\"\(transcript)\"")).font(.system(size:max(13,messageFont-2))).foregroundStyle(metadata(m))
                if m.recordedAudio==nil{Text("Transcrição de exemplo").font(.caption2).foregroundStyle(metadata(m))}
            }
            if expanded{HStack{Spacer(minLength:0);timeView(m)}}
        }.frame(width:width)
    }

    private func callMessage(_ m:Message,width:CGFloat)->some View {
        VStack(alignment:.leading,spacing:4) {
            HStack(spacing:9) {
                Image(systemName:"phone.arrow.up.right")
                    .font(.system(size:21)).frame(width:39,height:39)
                    .background(foreground(m).opacity(0.14),in:Circle())
                VStack(alignment:.leading,spacing:2) {
                    Text(chatMessageSnippet(m)).font(.system(size:messageFont,weight:.semibold))
                    Text("Ligação de demonstração").font(.caption).foregroundStyle(metadata(m))
                }
            }
            HStack{Spacer(minLength:0);timeView(m)}
        }.frame(maxWidth:width,alignment:.leading)
    }

    private func stickerBubble(_ message:Message)->some View {
        VStack(alignment:message.mine ? .trailing:.leading,spacing:4) {
            Button{stickerMessage=message}label:{
                ZStack(alignment:.topLeading){
                    PixelStickerImage(data:message.photoJPEG).frame(width:138,height:138)
                    if message.recordedAudio != nil{
                        Image(systemName:"waveform").font(.system(size:15)).foregroundStyle(.white)
                            .frame(width:27,height:27).background(.black.opacity(0.55),in:Circle())
                    }
                }
            }.buttonStyle(.plain).accessibilityLabel("Ver figurinha")
            timeView(message).padding(.horizontal,10).padding(.vertical,5)
                .background(message.mine ? sentColor:themedReceived,in:Capsule())
        }
    }
    private func sendStickerAsset(_ asset:PixelStickerAsset) {
        let data=stickerLibrary.image(asset)
        if !model.sendSticker(data,assetID:asset.id,audio:stickerLibrary.audio(asset),duration:asset.audioDuration,to:id){
            unavailable("Não foi possível salvar a figurinha")
        }
    }

    private func loadLocationPreview(_ message:Message){
        guard !locationPreviewLoader.working,message.locationPreviewJPEG==nil,
              let latitude=message.locationLatitude,let longitude=message.locationLongitude else{return}
        loadingLocationPreviewID=message.id
        locationPreviewLoader.begin(latitude:latitude,longitude:longitude,accuracy:message.locationAccuracy,dark:colorScheme == .dark){jpeg in
            loadingLocationPreviewID=nil
            if let jpeg{model.saveLocationPreview(jpeg,message:message.id,in:id)}
            else{unavailable("Não foi possível carregar o mapa agora")}
        }
    }

    private func gifMessage(_ m:Message,width:CGFloat)->some View{
        let size=PixelGIFGeometry.bubble(m,maximumWidth:width)
        return VStack(alignment:.trailing,spacing:0){
            PixelGIFBubbleContent(message:m,size:size){timeView(m,mediaOverlay:true)}
                .modifier(PixelPhotoZoomSource(id:m.id,namespace:!isPeek && messageMenu==nil && !reduceMotion ? photoZoomNamespace:nil,cornerRadius:20))
                .contentShape(RoundedRectangle(cornerRadius:20))
                .accessibilityLabel("GIF de demonstração")
                .onTapGesture{openPhoto(m,source:m.id)}
            if !m.text.isEmpty{Text(m.text).font(.subheadline).frame(maxWidth:max(1,size.width-16),alignment:.leading).padding(8)}
        }
    }

    private func mediaMessage(_ m:Message,width:CGFloat)->some View {
        let hasThumb=hasMediaThumbnail(m)
        let visual=isInlineMedia(m) && hasThumb
        let size=PixelChatMediaGeometry.size(m,maximumWidth:width,visual:visual)
        return VStack(alignment:.trailing,spacing:0) {
            PixelChatMediaContent(message:m,size:size,hasThumbnail:hasThumb,visual:visual,ink:foreground(m)){
                timeView(m,mediaOverlay:true)
            }
                .modifier(PixelPhotoZoomSource(id:m.id,namespace:!isPeek && messageMenu==nil && !reduceMotion && m.videoMedia==nil && hasThumb ? photoZoomNamespace:nil,cornerRadius:20))
                .accessibilityLabel(m.videoMedia != nil ? "Vídeo local":m.photoJPEG != nil ? "Foto local":chatMessageSnippet(m)+" de demonstração")
                .onTapGesture{
                    if let movie=m.videoMedia{viewedVideo=movie}
                    else if m.photoJPEG != nil || m.demoMediaIndex != nil{openPhoto(m,source:m.id)}
                }
            if hasThumb && !m.text.isEmpty {
                Text(m.text).font(.subheadline).frame(maxWidth:max(80,size.width-16),alignment:.leading).padding(8)
            }
            if !visual{timeView(m)}
        }
    }

    private var composer:some View {
        let empty=draft.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty
        let microphoneSize:CGFloat=chat?.group==true ? 40:44
        return ZStack(alignment:.bottomTrailing){
            normalComposer
                .allowsHitTesting(!inlineVoice.isActive)
                .accessibilityHidden(inlineVoice.isActive)
            if inlineVoice.phase == .held{
                PixelInlineVoiceHeldRow(recorder:inlineVoice,accent:accent,
                    buttonInk:pixelAccentActionIconInk,microphoneSize:microphoneSize)
                    .transition(.identity)
            }else if inlineVoice.showsPanel{
                PixelInlineVoicePanel(recorder:inlineVoice,accent:accent,
                    buttonInk:pixelAccentActionIconInk,onSend:{
                        inlineVoice.send(onSave:saveInlineVoice)
                    }).transition(.identity)
            }
            // This touch surface is a sibling, not a child, of the changing
            // visual composer. The same native recognizer owns the hold even
            // as the normal controls disappear and the recording footer grows.
            if !isPeek && (empty || inlineVoice.isActive){
                PixelInlineVoicePressSurface(enabled:inlineVoice.phase == .idle || inlineVoice.phase == .held,
                    onBegin:{beginInlineVoice(locked:false)},
                    onMove:{inlineVoice.move($0)},
                    onEnd:{offset,cancelled in
                        inlineVoice.release(offset,cancelled:cancelled,onSave:saveInlineVoice)
                    },
                    onTap:{inlineVoice.showHint()},
                    onAccessibleStart:{beginInlineVoice(locked:true)})
                    .frame(width:44,height:44)
                    .allowsHitTesting(!inlineVoice.showsPanel)
                    .accessibilityHidden(inlineVoice.phase != .idle)
            }
        }
        .overlay(alignment:.topTrailing){
            if inlineVoice.holdHint && !inlineVoice.isActive && empty{
                Text("Mantenha pressionado para gravar")
                    .font(.system(size:13,weight:.medium))
                    .foregroundStyle(pixelInk).padding(.horizontal,12).padding(.vertical,9)
                    .pixelGlass(Capsule()).offset(y:-43)
                    .allowsHitTesting(false).transition(.opacity)
            }
        }
        // Switch the held row and panel atomically. Only individual controls animate.
    }

    private func beginInlineVoice(locked:Bool){
        guard inlineVoiceAvailable,draft.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty else{return}
        closeAttachments();cancelStickerKeyboardHandoff();showStickerPack=false;stickerDismissOffset=0
        composerFocused=false;stopRecordingPlayback()
        inlineVoice.start(locked:locked)
    }

    private func saveInlineVoice(_ data:Data,_ duration:Int){
        guard model.sendRecording(data,duration:duration,to:id) else{
            unavailable("Não foi possível salvar o áudio");return
        }
    }

    private var normalComposer:some View {
        VStack(spacing:7) {
            if let reply,!inlineVoice.isActive {
                replyPreview(reply)
            }
            HStack(spacing:7) {
                PixelRoundButton(icon:showAttach ? "keyboard":"plus",size:chat?.group==true ? 40:44,glyph:showAttach ? 21:24,color:pixelInk,label:showAttach ? "Teclado":"Anexos"){
                    if showAttach{
                        var transaction=Transaction(animation:nil);transaction.disablesAnimations=true
                        withTransaction(transaction){closeAttachments(animated:false);composerFocused=true}
                    }
                    else{cancelDocumentReturn();cancelStickerKeyboardHandoff();composerFocused=false;showStickerPack=false;attachmentLibrary.selectAlbum(nil);withAnimation(motion){showAttach=true};attachmentLibrary.open()}
                }
                .modifier(PixelVoiceReturn(active:inlineVoice.isActive,x:-38,delay:0.14))
                HStack(spacing:2) {
                    if isPeek{
                        Text(" ").frame(maxWidth:.infinity,alignment:.leading).padding(.leading,11)
                    }else{
                        TextField("",text:$draft,axis:.vertical).focused($composerFocused).lineLimit(1...4).padding(.leading,11).accessibilityLabel("Mensagem")
                    }
                    Button{
                        if showStickerPack && !composerFocused{beginStickerKeyboardHandoff()}
                        else{
                            let replacingKeyboard=composerFocused
                            cancelStickerKeyboardHandoff()
                            closeAttachments();stickerDismissOffset=0
                            if replacingKeyboard{
                                beginStickerOpeningFromKeyboard()
                            }else{
                                composerFocused=false;withAnimation(motion){showStickerPack=true}
                            }
                        }
                    }label:{
                        Group{if showStickerPack && !composerFocused{Image(systemName:"keyboard").font(.system(size:21))}else{
                            ChatStickerGlyph().stroke(pixelInk,style:StrokeStyle(lineWidth:1.5,lineCap:.round,lineJoin:.round)).frame(width:19,height:19)
                        }}.foregroundStyle(pixelInk).frame(width:44,height:chat?.group==true ? 40:44).contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityLabel(showStickerPack && !composerFocused ? "Teclado":"Figurinhas")
                }.frame(minHeight:chat?.group==true ? 40:44).pixelGlass(Capsule())
                    .background{
                        GeometryReader{geo in
                            Color.clear.preference(key:PixelComposerFlightOriginKey.self,value:geo.frame(in:.global))
                        }.allowsHitTesting(false)
                    }
                .modifier(PixelVoiceReturn(active:inlineVoice.isActive,x:-34,delay:0.10))
                PixelRoundButton(icon:"camera",size:chat?.group==true ? 40:44,glyph:22,label:"Câmera"){cancelDocumentReturn();composerFocused=false;showCamera=true}
                    .modifier(PixelVoiceReturn(active:inlineVoice.isActive,x:23,delay:0.05))
                let empty=draft.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty
                if empty{
                    GroupMicrophoneGlyph().frame(width:21,height:23)
                        .frame(width:chat?.group==true ? 40:44,height:chat?.group==true ? 40:44)
                        .foregroundStyle(pixelAccentActionIconInk).background(accent,in:Circle())
                        .frame(minWidth:44,minHeight:44).accessibilityHidden(true)
                        .offset(y:!reduceMotion && inlineVoice.showsPanel ? -61:0)
                        .animation(reduceMotion || inlineVoice.isActive ? nil:.easeOut(duration:0.067),value:inlineVoice.isActive)
                        .opacity(inlineVoice.isActive ? 0:1)
                }else{
                    Button{send()}label:{
                        Image(systemName:"arrow.up").font(.system(size:19,weight:.semibold))
                            .frame(width:chat?.group==true ? 40:44,height:chat?.group==true ? 40:44)
                            .foregroundStyle(pixelAccentActionIconInk).background(accent,in:Circle())
                            .frame(minWidth:44,minHeight:44)
                    }.buttonStyle(.plain).accessibilityLabel("Enviar")
                }
            }.foregroundStyle(pixelInk)
        }
    }

    private func beginStickerKeyboardHandoff(){
        let token=UUID();stickerKeyboardToken=token
        var transaction=Transaction(animation:nil);transaction.disablesAnimations=true
        withTransaction(transaction){
            stickerKeyboardPhase = .toKeyboard
            showStickerPack=false;nativeKeyboardSettled=false;stickerDismissOffset=0;composerFocused=true
        }
        scheduleStickerHandoffTimeout(token)
    }
    private func beginStickerOpeningFromKeyboard(){
        let token=UUID();stickerKeyboardToken=token
        var transaction=Transaction(animation:nil);transaction.disablesAnimations=true
        withTransaction(transaction){
            stickerKeyboardPhase = .toStickers
            showStickerPack=true;nativeKeyboardSettled=false;stickerDismissOffset=0;composerFocused=false
        }
        scheduleStickerHandoffTimeout(token)
    }
    private func scheduleStickerHandoffTimeout(_ token:UUID){
        DispatchQueue.main.asyncAfter(deadline:.now()+0.55){
            guard stickerKeyboardToken==token,stickerKeyboardPhase != .idle else{return}
            finishStickerKeyboardHandoff()
        }
    }
    private func finishStickerKeyboardHandoff(){
        let phase=stickerKeyboardPhase
        guard phase != .idle else{return}
        var transaction=Transaction(animation:nil);transaction.disablesAnimations=true
        withTransaction(transaction){
            stickerKeyboardPhase = .idle
            if phase == .toKeyboard{showStickerPack=false}
            stickerDismissOffset=0
        }
        stickerKeyboardToken=UUID()
    }
    private func cancelStickerKeyboardHandoff(){
        stickerKeyboardToken=UUID()
        stickerKeyboardPhase = .idle
    }

    private func dismissStickerPanel(){
        // Dismiss to the conversation, without restoring keyboard focus.
        cancelHistoryFollow();cancelStickerKeyboardHandoff()
        withAnimation(reduceMotion ? nil:.easeOut(duration:0.20)){
            composerFocused=false;showStickerPack=false;stickerDismissOffset=0
        }
    }

    private func presentAlbumDraft(token:UUID){
        DispatchQueue.main.asyncAfter(deadline:.now()+0.16){
            guard albumImportToken==token,!showPhotoPicker,!albumDraftSaved,!albumDraftItems.isEmpty else{return}
            showAlbumDraft=true
        }
    }
    private func cancelAlbumImport(){
        albumImportToken=UUID()
        albumImportTask?.cancel();albumImportTask=nil;albumImportProgress=nil
        if !showAlbumDraft && !albumDraftSaved && !albumDraftItems.isEmpty{
            PixelAlbumMedia.discard(albumDraftItems);albumDraftItems=[]
        }
    }
    private func beginAlbumImport(_ picks:[PhotosPickerItem]){
        guard albumImportProgress==nil,!showAlbumDraft else{return}
        let token=UUID();albumImportToken=token
        let hd=attachmentHD;albumImportProgress=0;albumImportTotal=picks.count
        albumImportTask=Task{@MainActor in
            do{
                let items=try await PixelAlbumImporter.prepare(picks,highQuality:hd){count in
                    if albumImportToken==token{albumImportProgress=count}
                }
                guard !Task.isCancelled,albumImportToken==token else{PixelAlbumMedia.discard(items);return}
                albumImportTask=nil;albumImportProgress=nil
                albumDraftItems=items;albumDraftSaved=false
                if !showPhotoPicker{presentAlbumDraft(token:token)}
            }catch{
                guard albumImportToken==token else{return}
                albumImportProgress=nil;albumImportTask=nil
                if !Task.isCancelled{unavailable("Não foi possível preparar todas as mídias. Verifique o tamanho dos arquivos e tente novamente.")}
            }
        }
    }
    private func beginCameraAlbumImport(_ assets:[PHAsset]){
        guard albumImportProgress==nil,!showAlbumDraft else{return}
        let token=UUID();albumImportToken=token
        let hd=attachmentHD;albumImportProgress=0;albumImportTotal=assets.count
        albumImportTask=Task{@MainActor in
            do{
                let items=try await PixelAlbumImporter.prepareAssets(assets,highQuality:hd){count in
                    if albumImportToken==token{albumImportProgress=count}
                }
                guard !Task.isCancelled,albumImportToken==token else{PixelAlbumMedia.discard(items);return}
                albumImportTask=nil;albumImportProgress=nil
                albumDraftItems=items;albumDraftSaved=false
                presentAlbumDraft(token:token)
            }catch{
                guard albumImportToken==token else{return}
                albumImportProgress=nil;albumImportTask=nil
                cameraReview=false;cameraReviewSent=false
                if !Task.isCancelled{unavailable("Não foi possível preparar todas as mídias selecionadas.")}
            }
        }
    }
    private func attachmentOverlay(slot:CGRect,proxy:GeometryProxy)->some View{
        let bottom=max(1,slot.maxY)
        let top=max(0,proxy.safeAreaInsets.top)
        let viewport=bottom+max(0,proxy.frame(in:.global).minY)
        let stops=PixelPanelStops(compact:slot.height,available:bottom-top,viewport:viewport)
        return PixelChatAttachmentPanel(library:attachmentLibrary,hd:$attachmentHD,
            stops:stops,bottomInset:max(0,proxy.safeAreaInsets.bottom-3),
            onAction:attachmentAction,onAsset:{selectAttachmentAsset($0)},
            onSystemPicker:{
                guard !attachmentImporting,!attachmentLibrary.loading else{return}
                closeAttachments()
                showPhotoPicker=true
            },onClose:{closeAttachments()})
            .frame(width:proxy.size.width,height:bottom,alignment:.bottom)
            .overlay(alignment:.bottom){
                if attachmentImporting{
                    ProgressView().padding(16).background(.regularMaterial,in:RoundedRectangle(cornerRadius:14))
                        .padding(.bottom,max(0,slot.height/2-30))
                }
            }
            .disabled(attachmentImporting)
    }
    private func closeAttachments(animated:Bool=true){
        cancelDocumentReturn()
        if documentRise != nil { documentRise=nil;documentHistoryPinned=false }
        attachmentImport?.cancel();attachmentImport=nil;attachmentImporting=false;attachmentToken=UUID()
        attachmentLibrary.stop()
        if animated{withAnimation(motion){showAttach=false}}else{showAttach=false}
    }
    private func openAttachmentGallery(){
        guard !attachmentImporting,!attachmentLibrary.loading else{return}
        composerFocused=false;showAttachmentGallery=true
    }
    private func attachmentAction(_ action:PixelChatAttachment){
        composerFocused=false
        switch action{
        case .photos:break // The panel handles Photos in place.
        case .camera:showCamera=true
        case .location:showLocation=true
        case .contact:showContactAttachment=true
        case .document:openDocumentMenu()
        case .poll:closeAttachments(animated:false);showPollAttachment=true
        case .event:showEventAttachment=true
        case .pix:showPixAttachment=true
        }
    }
    private func openDocumentMenu(){
        guard showAttach,documentStep == .idle,!showDocumentAttachment,!attachmentImporting else{return}
        documentStep = .menu
        pendingDocumentChoice=nil
        documentHistoryPinned=scrollNearBottom || historyFollowPending
        closeAttachments()
        showDocumentAttachment=true
    }
    private func documentMenuDismissed(){
        guard documentStep == .menu else{return}
        guard let choice=pendingDocumentChoice else{
            documentStep.cancelled(.menu)
            return
        }
        pendingDocumentChoice=nil
        switch choice {
        case .files:
            documentStep = .files
            showDocumentImporter=true
        case .photos:
            guard !attachmentImporting,!attachmentLibrary.loading else{
                documentStep.cancelled(.menu)
                return
            }
            documentStep = .gallery
            openAttachmentGallery()
        case .scan:
            finishDocumentRoute()
            unavailable("Scanner de documentos")
        }
    }
    private func documentImportFinished(_ result:Result<[URL],Error>){
        guard documentStep == .files else{return}
        guard case .success(let urls)=result,let url=urls.first else{
            documentStep.cancelled(.files)
            return
        }
        finishDocumentRoute()
        do{
            documentPreview=try PixelDocumentMetadata.importLocal(url)
            documentCommitted=false
            DispatchQueue.main.async{if documentPreview != nil{showDocumentPreview=true}}
        }catch{unavailable("Não foi possível importar o arquivo. Limite local de 25 MB.")}
    }
    private func finishDocumentRoute(){
        documentStep = .idle
        documentHistoryPinned=false
    }
    private func cancelDocumentReturn(){
        if documentStep.waiting { finishDocumentRoute() }
    }
    @MainActor private func restoreDocumentGridIfNeeded() async {
        guard case .returning(let ticket,let timing)=documentStep else{return}
        // The native menu has already dismissed. Do not impose the delayed
        // PhotosPicker selection guard on the ordinary X/drag cancellation.
        do { try await Task.sleep(for:.milliseconds(Int64(timing.delay(reduceMotion:reduceMotion)))) }
        catch { return }
        guard !Task.isCancelled,documentStep == .returning(ticket,timing) else{return}
        let visible = scenePhase == .active && model.activeChatID == id && inlineVoiceAvailable
        let busy = composerFocused || showStickerPack || showAttach || inlineVoice.isActive ||
            showCamera || showPhotoPicker || showAttachmentGallery || attachmentImporting ||
            showDocumentImporter || showDocumentAttachment || showDocumentPreview ||
            documentPreview != nil || showAlbumDraft || showPhotoDraft || showVideoDraft ||
            openedContact != nil || messageMenu != nil || !pickedPhotos.isEmpty
        guard documentStep.canRestore(ticket:ticket,visible:visible,busy:busy) else{
            finishDocumentRoute()
            return
        }
        cancelStickerKeyboardHandoff()
        attachmentLibrary.refreshRecentForAttachmentReturn()
        documentStep = .idle
        documentRise=ticket
        let rise:Animation? = reduceMotion ? nil : .timingCurve(0.34,0.64,0.10,1,duration:PixelDocumentStep.ReturnTiming.riseDuration)
        withAnimation(rise,completionCriteria:.logicallyComplete){
            showAttach=true
        } completion:{
            guard documentRise == ticket else{return}
            documentRise=nil
            if documentStep == .idle { documentHistoryPinned=false }
        }
    }
    private func presentPhotoDraft(_ data:Data,motion:PixelVideoMedia?=nil,liveUnavailable:Bool=false){
        photoDraft=data;photoCaption="";livePhotoDraft=motion;savedLivePhotoDraft=false;livePhotoUnavailable=liveUnavailable;showPhotoDraft=true
    }
    private func prepareLivePhotoDraft(_ data:Data,asset:PHAsset){
        let token=UUID();attachmentToken=token;attachmentImporting=true
        let hd=attachmentHD
        // For both PhotoKit and the authorized system picker, the photo
        // remains a draft until the user explicitly sends it.
        attachmentImport=Task{@MainActor in
            do{
                let motion=try await PixelLivePhotoImporter.motion(for:asset,highQuality:hd)
                guard !Task.isCancelled,attachmentToken==token else{PixelVideoFiles.removeDraft(motion);return}
                attachmentImporting=false;attachmentImport=nil;closeAttachments()
                presentPhotoDraft(data,motion:motion)
            }catch{
                guard !Task.isCancelled,attachmentToken==token else{return}
                attachmentImporting=false;attachmentImport=nil;closeAttachments()
                presentPhotoDraft(data,liveUnavailable:true)
            }
        }
    }
    private func selectAttachmentAsset(_ asset:PHAsset,fromGallery:Bool=false){
        // A user selection in the document menu's standalone gallery is
        // valid even though the original compact panel has been dismissed.
        guard (showAttach || fromGallery),!attachmentImporting,!attachmentLibrary.loading else{return}
        if asset.mediaType == .image{
            attachmentLibrary.pick(asset,highQuality:attachmentHD){data in
                guard showAttach || fromGallery else{return}
                if let bounded=PixelPhotoJPEG.fitAttachment(data){
                    if asset.mediaSubtypes.contains(.photoLive){prepareLivePhotoDraft(bounded,asset:asset)}
                    else{closeAttachments();presentPhotoDraft(bounded)}
                }else{unavailable("Não foi possível preparar a foto")}
            }
        }else if asset.mediaType == .video{
            attachmentLibrary.pickVideo(asset){video in
                guard showAttach || fromGallery else{return}
                let token=UUID();attachmentToken=token;attachmentImporting=true
                attachmentImport=Task{ @MainActor in
                    do{
                        let movie=try await PixelVideoFiles.importAsset(video,highQuality:attachmentHD)
                        guard !Task.isCancelled,attachmentToken==token,(showAttach || fromGallery) else{PixelVideoFiles.removeDraft(movie);return}
                        closeAttachments();videoDraft=movie;videoNoteDraft=false;savedVideoDraft=false;photoCaption="";showVideoDraft=true
                    }catch{
                        guard !Task.isCancelled,attachmentToken==token else{return}
                        attachmentImporting=false;unavailable("Não foi possível abrir o vídeo. Limite de 2 minutos e 100 MB.")
                    }
                }
            }
        }
    }

    private func replyPreview(_ message:Message)->some View {
        let authorColor=message.mine ? Color(red:0.23,green:0.76,blue:0.72):accent
        let showThumb=(isInlineMedia(message) && hasMediaThumbnail(message)) || message.kind=="sticker"
        return HStack(alignment:.top,spacing:10) {
            VStack(alignment:.leading,spacing:5) {
                Text(message.mine ? "Você":chat?.title ?? "Contato").font(.system(size:16,weight:.semibold)).foregroundStyle(authorColor)
                HStack(spacing:4) {
                    if let symbol=replySymbol(message){Image(systemName:symbol).font(.system(size:13))}
                    Text(chatReplySnippet(message)).font(.system(size:15)).lineLimit(2)
                }.foregroundStyle(.white.opacity(0.84))
            }.frame(maxWidth:.infinity,alignment:.leading).padding(.vertical,13)
            if showThumb {
                Group {
                    if message.kind=="sticker"{PixelStickerImage(data:message.photoJPEG)}
                    else{DemoMediaThumbnail(message:message)}
                }.frame(width:54,height:68)
            }
        }.padding(.leading,14).padding(.trailing,showThumb ? 0:38)
            .frame(minHeight:68)
            .background(.black.opacity(0.33),in:RoundedRectangle(cornerRadius:14))
            .overlay(alignment:.leading){Rectangle().fill(authorColor).frame(width:4)}
            .overlay(alignment:.topTrailing) {
                Button{reply=nil}label:{
                    Image(systemName:"xmark").font(.system(size:16,weight:.semibold)).foregroundStyle(.white)
                        .frame(width:28,height:28).background(.black.opacity(0.42),in:Circle()).frame(width:36,height:36)
                }.buttonStyle(.plain).accessibilityLabel("Cancelar resposta")
            }.clipShape(RoundedRectangle(cornerRadius:14))
    }

    private static func downsamplePhoto(_ raw:Data)->Data?{
        PixelPhotoJPEG.decode(raw,maxDimension:1400)
    }
    private func photoPreview(_ data:Data)->some View{
        PixelPhotoSendPreview(data:data,highQuality:attachmentHD,recipient:previewRecipient,
            accent:accent,sendInk:pixelAccentActionIconInk,hasLiveMotion:livePhotoDraft != nil,
            liveUnavailable:livePhotoUnavailable){photo,caption,preserveLive,highQuality,additional in
                let motion=preserveLive ? livePhotoDraft:nil
                let success:Bool
                if additional.isEmpty{
                    success=model.sendPhoto(photo,text:caption,to:id,liveMotion:motion)
                }else{
                    let first=PixelAlbumMedia(photoJPEG:photo,highQuality:highQuality,livePhotoMotion:motion)
                    success=model.sendMediaAlbum([first]+additional,text:caption,to:id)
                }
                if success{savedLivePhotoDraft=motion != nil;cameraReviewSent=true;showPhotoDraft=false}
                return success
            }
    }
    private func restoreCameraAfterReview(){
        let reopen=cameraReview && !cameraReviewSent
        cameraReview=false;cameraReviewSent=false
        if reopen{DispatchQueue.main.async{showCamera=true}}
    }
    private func videoPreview(_ movie:PixelVideoMedia)->some View{
        PixelChatVideoSendPreview(media:movie,videoNote:videoNoteDraft,recipient:previewRecipient,accent:accent,
            sendInk:pixelAccentActionIconInk){edited,caption in
            if model.sendVideo(edited,text:caption,to:id,videoNote:videoNoteDraft){
                if edited.id != movie.id{PixelVideoFiles.removeDraft(movie)}
                savedVideoDraft=true;cameraReviewSent=true;showVideoDraft=false
                return true
            }
            return false
        }
    }
    private func toggleRecordingPlayback(_ messageID:UUID,data:Data){
        guard !inlineVoice.isActive else{unavailable("Finalize a gravação para ouvir outra mensagem");return}
        if playingMessage==messageID,let player=playback{
            if playbackPaused{
                do{try AVAudioSession.sharedInstance().setActive(true)}catch{unavailable("Não foi possível reproduzir o áudio");return}
                player.rate=Float(playbackSpeed)
                if player.play(){playbackPaused=false}else{stopRecordingPlayback();unavailable("Não foi possível reproduzir o áudio")}
            }else{player.pause();playbackPosition=player.currentTime;playbackPaused=true}
            return
        }
        startRecordingPlayback(messageID,data:data,progress:0,autoplay:true)
    }
    private func startRecordingPlayback(_ messageID:UUID,data:Data,progress:Double,autoplay:Bool){
        stopRecordingPlayback()
        do{
            try AVAudioSession.sharedInstance().setCategory(.playback,mode:.default,options:[])
            try AVAudioSession.sharedInstance().setActive(true)
            let player=try AVAudioPlayer(data:data)
            player.enableRate=true
            if ![1.0,1.5,2.0].contains(playbackSpeed){playbackSpeed=1}
            player.rate=Float(playbackSpeed)
            player.prepareToPlay()
            player.currentTime=min(max(0,player.duration-0.01),max(0,progress)*player.duration)
            if autoplay && !player.play(){
                try? AVAudioSession.sharedInstance().setActive(false,options:.notifyOthersOnDeactivation)
                unavailable("Não foi possível reproduzir o áudio");return
            }
            playback=player;playingMessage=messageID;playbackPosition=player.currentTime;playbackPaused = !autoplay
        }catch{
            try? AVAudioSession.sharedInstance().setActive(false,options:.notifyOthersOnDeactivation)
            unavailable("Não foi possível reproduzir o áudio")
        }
    }
    private func seekRecording(_ message:Message,fraction:Double){
        guard !inlineVoice.isActive,let data=message.recordedAudio,fraction.isFinite else{return}
        let normalized=min(1,max(0,fraction))
        if playingMessage==message.id,let player=playback{
            player.currentTime=min(max(0,player.duration-0.01),player.duration*normalized)
            playbackPosition=player.currentTime
        }else{startRecordingPlayback(message.id,data:data,progress:normalized,autoplay:false)}
    }
    private func cycleVoicePlaybackSpeed(){
        playbackSpeed=playbackSpeed==1 ? 1.5:playbackSpeed==1.5 ? 2:1
        playback?.rate=Float(playbackSpeed)
    }
    private func stopRecordingPlayback(){
        if playback != nil{
            playback?.stop();try? AVAudioSession.sharedInstance().setActive(false,options:.notifyOthersOnDeactivation)
        }
        playback=nil;playingMessage=nil;playbackPosition=0;playbackPaused=false
    }
    private var searchHeader:some View {
        HStack(spacing:8) {
            HStack(spacing:8) {
                Image(systemName:"magnifyingglass").font(.system(size:16))
                TextField("Pesquisar",text:$searchQuery).font(.system(size:16)).submitLabel(.search)
                    .focused($searchFocused).onSubmit{searchFocused=false}
                if !searchQuery.isEmpty {
                    Button{searchQuery=""}label:{Image(systemName:"xmark.circle.fill").font(.system(size:17)).frame(width:44,height:44)}
                        .buttonStyle(.plain).accessibilityLabel("Limpar pesquisa")
                }
            }.padding(.horizontal,12).frame(height:44).pixelGlass(Capsule(),interactive:true)
            PixelRoundButton(icon:"xmark",glyph:21,label:"Fechar pesquisa"){
                searchFocused=false;withAnimation(motion){searchMode=false;searchQuery="";matchIndex=0}
            }
        }.padding(.horizontal,12).padding(.top,1)
    }

    private var searchControls:some View {
        HStack(spacing:8) {
            HStack(spacing:0) {
                Button{if matchIndex+1<matches.count{matchIndex+=1}}label:{Image(systemName:"chevron.up").font(.system(size:16,weight:.semibold)).frame(width:44,height:44)}
                    .disabled(matches.count<=1 || matchIndex>=matches.count-1).accessibilityLabel("Resultado anterior")
                Button{if matchIndex>0{matchIndex-=1}}label:{Image(systemName:"chevron.down").font(.system(size:16,weight:.semibold)).frame(width:44,height:44)}
                    .disabled(matchIndex==0).accessibilityLabel("Próximo resultado")
            }.pixelGlass(Capsule(),interactive:true).buttonStyle(.plain)
            if !searchQuery.isEmpty {
                Text(matches.isEmpty ? "Nenhum resultado":"\(matchIndex+1) de \(matches.count) resultados")
                    .font(.caption).foregroundStyle(pixelInk).padding(8).pixelGlass(Capsule())
            }
            Spacer(minLength:0)
            if searchQuery.isEmpty {
                PixelRoundButton(icon:"calendar.badge.magnifyingglass",glyph:21,color:pixelInk,label:"Pesquisar por data"){searchFocused=false;showDate=true}
            }
        }.foregroundStyle(pixelInk).padding(.horizontal,12).padding(.vertical,8)
    }
    private func beginSearch(){
        closeAttachments();withAnimation(motion){searchMode=true;searchQuery="";matchIndex=0;messageMenu=nil}
        DispatchQueue.main.asyncAfter(deadline:.now()+(reduceMotion ? 0:0.32)){
            guard searchMode,!detail,!selectionMode else{return}
            searchFocused=true
        }
    }
    private func highlighted(_ value:String)->AttributedString {
        var a=AttributedString(value)
        if searchMode && !searchQuery.isEmpty,let range=a.range(of:searchQuery,options:.caseInsensitive){
            a[range].backgroundColor=Color.yellow.opacity(0.85);a[range].foregroundColor=Color.black
        }
        return a
    }
    private func unavailable(_ title:String){notice=title;showNotice=true}
    private func finishOutgoingFlight(_ message:UUID){
        guard outgoingFlight?.id==message else{return}
        var transaction=Transaction(animation:nil);transaction.disablesAnimations=true
        withTransaction(transaction){outgoingFlight=nil}
    }
    private func send(){
        guard chat?.blocked != true else{confirmUnblock=true;return}
        let messageID=UUID()
        let origin=composerFlightOrigin
        // A rapid second send completes the previous flight without
        // duplicating or delaying its already-saved message.
        outgoingFlight=nil
        let sent=model.send(draft,to:id,replyingTo:reply,messageID:messageID)
        guard sent else{showError=true;return}
        historyPinnedToLatest=true
        if !reduceMotion,!selectionMode,!searchMode,!historyUserScrolling,
           let origin,origin.width>20,origin.height>10,
           let message=model.chat(id)?.messages.last,message.id==messageID{
            outgoingFlight=PixelOutgoingSendState(message:message,globalSource:origin)
        }
        closeAttachments(animated:false);draft="";reply=nil;messageMenu=nil
    }
}
