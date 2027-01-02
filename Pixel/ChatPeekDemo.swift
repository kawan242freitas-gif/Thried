import SwiftUI
import UIKit
import Combine

// Shared native sizes; scale once at the outside of the passive preview.
enum PixelChatPresentationGeometry {
    static func bubbleWidth(screenWidth:CGFloat)->CGFloat{min(292,max(150,screenWidth*0.82))}
    static let messageTop:CGFloat=34
    static let messageBottom:CGFloat=10
}

/// Native safe viewport of this scene with the tab bar hidden. The menu gets
/// one uniform transform of the entire window, including its safe margins.
struct PixelChatPeekGeometry:Equatable {
    let viewport:CGSize
    let top:CGFloat
    let bottom:CGFloat
    let leading:CGFloat
    let trailing:CGFloat
    var sourceWidth:CGFloat{viewport.width+leading+trailing}
    var sourceHeight:CGFloat{viewport.height+top+bottom}
    var scale:CGFloat{
        // Keep the previous card's maximum footprint in the system menu.
        let widthLimit=min(410,sourceWidth*651/709)
        let heightLimit=min(widthLimit*929/651,sourceHeight*0.84)
        return min(widthLimit/max(1,sourceWidth),heightLimit/max(1,sourceHeight))
    }
    var cardWidth:CGFloat{sourceWidth*scale}
    var cardHeight:CGFloat{sourceHeight*scale}
}

extension PixelChatPeekGeometry{
    var isUsable:Bool{
        viewport.width>0 && viewport.height>0 && sourceWidth.isFinite && sourceHeight.isFinite &&
        [top,bottom,leading,trailing].allSatisfy{$0.isFinite && $0>=0}
    }
    static func fromWindow(size:CGSize,top:CGFloat,bottom:CGFloat,leading:CGFloat,trailing:CGFloat)->Self?{
        let viewport=CGSize(width:size.width-leading-trailing,height:size.height-top-bottom)
        let result=Self(viewport:viewport,top:top,bottom:bottom,leading:leading,trailing:trailing)
        return result.isUsable ? result:nil
    }
}

/// Input comes exclusively from the presenting window and the current store.
/// A detached menu's default scene phase and size are never authorization inputs.
struct PixelChatPeekHostState{
    var active=false
    var measured:PixelChatPeekGeometry?

    enum Presentation:Equatable{
        case hidden,locked,missing,waitingForLayout
        case ready(Conversation,PixelChatPeekGeometry)
    }

    func presentation(id:UUID,chat:Conversation?,appLocked:Bool,sourceSceneActive:Bool?,
                      window:PixelChatPeekGeometry?)->Presentation{
        guard active,sourceSceneActive != false else{return .hidden}
        guard !appLocked else{return .locked}
        guard let chat,chat.id==id else{return .missing}
        guard chat.locked != true else{return .locked}
        if let window,window.isUsable{return .ready(chat,window)}
        if let measured,measured.isUsable{return .ready(chat,measured)}
        return .waitingForLayout
    }
}

private struct PixelChatPassiveKey:EnvironmentKey{
    static let defaultValue=false
}
extension EnvironmentValues{
    var pixelChatPassive:Bool{
        get{self[PixelChatPassiveKey.self]}
        set{self[PixelChatPassiveKey.self]=newValue}
    }
}

@MainActor private final class PixelChatPeekOrigin:ObservableObject{
    @Published var state=PixelChatPeekHostState()
    // Keep the probe weak. Never pick another scene's key window, the menu
    // window, or the app-lock shield when SwiftUI has no measurement yet.
    weak var probe:UIView?
    var scene:UIWindowScene?{probe?.window?.windowScene}
    var windowGeometry:PixelChatPeekGeometry?{
        guard let window=probe?.window else{return nil}
        let safe=window.safeAreaInsets
        let rtl=window.effectiveUserInterfaceLayoutDirection == .rightToLeft
        return PixelChatPeekGeometry.fromWindow(size:window.bounds.size,top:safe.top,bottom:safe.bottom,
                           leading:rtl ? safe.right:safe.left,trailing:rtl ? safe.left:safe.right)
    }
}

private struct PixelChatPeekWindowProbe:UIViewRepresentable{
    let origin:PixelChatPeekOrigin
    func makeUIView(context:Context)->UIView{
        let view=UIView()
        view.isUserInteractionEnabled=false
        origin.probe=view
        return view
    }
    func updateUIView(_ view:UIView,context:Context){origin.probe=view}
}

/// One live source above the tabs, shared by the main and archived lists.
struct PixelChatPeekSource:ViewModifier{
    @StateObject private var origin=PixelChatPeekOrigin()
    @Environment(\.scenePhase) private var phase
    private var inactiveNotifications:some Publisher<Notification,Never>{
        let center=NotificationCenter.default
        return Publishers.Merge3(center.publisher(for:UIScene.willDeactivateNotification),
                                 center.publisher(for:UIScene.didEnterBackgroundNotification),
                                 center.publisher(for:UIScene.didDisconnectNotification))
    }
    func body(content:Content)->some View{
        content.environmentObject(origin)
            .background{
                PixelChatPeekWindowProbe(origin:origin)
                    .frame(maxWidth:.infinity,maxHeight:.infinity)
                    .onGeometryChange(for:PixelChatPeekGeometry.self){proxy in
                        let safe=proxy.safeAreaInsets
                        return PixelChatPeekGeometry(viewport:proxy.size,top:safe.top,bottom:safe.bottom,
                                                     leading:safe.leading,trailing:safe.trailing)
                    }action:{size in
                        origin.state.measured=size.isUsable ? size:nil
                    }
                    .ignoresSafeArea(.keyboard)
            }
            .onChange(of:phase,initial:true){_,next in origin.state.active=next == .active}
            .onReceive(inactiveNotifications){note in
                guard let scene=note.object as? UIWindowScene,scene === origin.scene else{return}
                origin.state.active=false
            }
            .onReceive(NotificationCenter.default.publisher(for:UIScene.didActivateNotification)){note in
                guard let scene=note.object as? UIWindowScene,scene === origin.scene else{return}
                origin.state.active=phase == .active
            }
            .onDisappear{origin.state.active=false}
    }
}

/// Resolve all dependencies in the row's host before UIKit builds its own
/// preview hierarchy. Live references let locks and deletions take effect
/// even after the menu has been presented.
struct PixelChatPeekMenu<Items:View>:ViewModifier{
    let id:UUID
    @ViewBuilder let menuItems:()->Items
    @EnvironmentObject private var origin:PixelChatPeekOrigin
    @EnvironmentObject private var model:PixelStore
    @EnvironmentObject private var appLock:PixelAppLockController
    @EnvironmentObject private var shakeFeedback:PixelShakeFeedbackController
    @Environment(\.pixelAccent) private var accent
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var typeSize

    func body(content:Content)->some View{
        let preview=ChatPeekDemo(id:id,origin:origin,model:model,appLock:appLock)
            .environmentObject(model)
            .environmentObject(shakeFeedback)
            .environmentObject(appLock)
            .environment(\.pixelAccent,accent)
            .environment(\.colorScheme,scheme)
            .environment(\.dynamicTypeSize,typeSize)
            .tint(accent)
        return content.contextMenu(menuItems:menuItems,preview:{preview})
    }
}

private struct ChatPeekDemo:View{
    let id:UUID
    @ObservedObject var origin:PixelChatPeekOrigin
    @ObservedObject var model:PixelStore
    @ObservedObject var appLock:PixelAppLockController

    var body:some View{
        let presentation=origin.state.presentation(id:id,chat:model.chat(id),appLocked:appLock.locked,
            sourceSceneActive:origin.scene.map{$0.activationState == .foregroundActive},
            window:origin.windowGeometry)
        Group{
            switch presentation{
            case .ready(let chat,let g):
                ChatSession(id:id,initialMessageID:nil,peek:g)
                    .id(id)
                    .environment(\.pixelChatPassive,true)
                    .frame(width:g.sourceWidth,height:g.sourceHeight)
                    .scaleEffect(g.scale)
                    .frame(width:g.cardWidth,height:g.cardHeight)
                    .clipShape(RoundedRectangle(cornerRadius:26*g.scale,style:.continuous))
                    .accessibilityElement(children:.ignore)
                    .accessibilityLabel("Prévia da conversa com "+chat.title)
                    .accessibilityValue(chat.unreadBoundary.map{PixelUnreadBoundary.label(count:$0.count)} ?? "")
                    .accessibilityIdentifier("chat.peek.content")
            case .locked:
                Image(systemName:"lock.fill").frame(width:120,height:120)
                    .accessibilityLabel("Prévia protegida").accessibilityIdentifier("chat.peek.locked")
            case .hidden:
                pixelBackground.frame(width:120,height:120).accessibilityHidden(true)
            case .missing:
                Text("Conversa indisponível").padding().accessibilityIdentifier("chat.peek.missing")
            case .waitingForLayout:
                Text("Preparando prévia…").padding().accessibilityIdentifier("chat.peek.layout")
            }
        }
        .allowsHitTesting(false)
        .privacySensitive()
        .transaction{$0.animation=nil;$0.disablesAnimations=true}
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
