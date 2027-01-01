import SwiftUI
import UIKit

enum ConversationSwipeSide: Equatable { case leading, trailing }
struct ConversationSwipeSelection: Equatable {
    let id: UUID
    let side: ConversationSwipeSide
}

struct ConversationSwipeMetrics {
    var width: CGFloat
    var actionWidth: CGFloat { min(84, max(58, width * 0.188)) }
    var leadingStop: CGFloat { actionWidth * 2 }
    var trailingStop: CGFloat { actionWidth * 3 }
    var leadingCommit: CGFloat { min(width * 0.94, max(width * 0.82, leadingStop + 60)) }
    var trailingCommit: CGFloat { min(width * 0.94, max(width * 0.82, trailingStop + 35)) }

    func offset(base: CGFloat, delta: CGFloat) -> CGFloat {
        let proposed = min(width, max(-width, base + delta))
        // A gesture that starts with a revealed menu can close that menu,
        // but cannot accidentally reveal/commit the opposite side.
        if base > 0 { return max(0, proposed) }
        if base < 0 { return min(0, proposed) }
        return proposed
    }
    func committed(_ offset: CGFloat) -> ConversationSwipeSide? {
        if offset >= leadingCommit { return .leading }
        if offset <= -trailingCommit { return .trailing }
        return nil
    }
    func rest(_ offset: CGFloat) -> ConversationSwipeSide? {
        // Snap relative to the complete panel, not a fraction of one button.
        // Releasing with <=45% remaining closes the row completely, even if
        // a fast gesture predicts movement back toward the open stop.
        if offset > leadingStop * 0.45 { return .leading }
        if offset < -trailingStop * 0.45 { return .trailing }
        return nil
    }
    func actionWidths(reveal: CGFloat, side: ConversationSwipeSide) -> (primary: CGFloat, secondary: CGFloat) {
        let count: CGFloat = side == .leading ? 2 : 3
        let stop = side == .leading ? leadingStop : trailingStop
        let commit = side == .leading ? leadingCommit : trailingCommit
        if reveal <= stop { return (reveal / count, reveal / count) }
        let progress = min(1, max(0, (reveal - stop) / max(1, commit-stop)))
        let secondary = actionWidth * (1-progress)
        return (reveal - secondary*(count-1), secondary)
    }
}

private struct ConversationSwipeDrag {
    var horizontal: Bool? = nil
    var delta: CGFloat = 0
}

// Reject vertical movement before a row gesture becomes active. A SwiftUI
// DragGesture cannot fail once recognized, so checking its direction only in
// onChanged is too late to guarantee ScrollView ownership on current iOS.
enum PixelSwipeDirection{
    static func horizontal(x:CGFloat,y:CGFloat)->Bool{
        abs(x)>abs(y)*1.20 && abs(x)>0.5
    }
}
@available(iOS 18.0,*)
private struct PixelHorizontalPan:UIGestureRecognizerRepresentable{
    let onBegin:(CGFloat)->Void
    let onChange:(CGFloat)->Void
    let onEnd:(CGFloat)->Void
    let onCancel:()->Void

    final class Coordinator:NSObject,UIGestureRecognizerDelegate{
        func gestureRecognizerShouldBegin(_ gestureRecognizer:UIGestureRecognizer)->Bool{
            guard let pan=gestureRecognizer as? UIPanGestureRecognizer else{return false}
            let v=pan.velocity(in:nil)
            let t=pan.translation(in:nil)
            let x=abs(v.x)+abs(v.y)>1 ? v.x:t.x
            let y=abs(v.x)+abs(v.y)>1 ? v.y:t.y
            guard PixelSwipeDirection.horizontal(x:x,y:y) else{return false}
            // Preserve the system's interactive back gesture from the edge.
            let origin=pan.location(in:nil).x-t.x
            return !(origin<18 && x>0)
        }
        func gestureRecognizer(_ gestureRecognizer:UIGestureRecognizer,shouldRecognizeSimultaneouslyWith otherGestureRecognizer:UIGestureRecognizer)->Bool{
            // Allow only the enclosing scroll view's own pan. Vertical
            // movement fails this recognizer above; long presses and back
            // gestures retain their independent native arbitration.
            guard let scroll=otherGestureRecognizer.view as? UIScrollView else{return false}
            return scroll.panGestureRecognizer === otherGestureRecognizer
        }
    }
    func makeCoordinator(converter:CoordinateSpaceConverter)->Coordinator{Coordinator()}
    func makeUIGestureRecognizer(context:Context)->UIPanGestureRecognizer{
        let pan=UIPanGestureRecognizer()
        pan.maximumNumberOfTouches=1
        pan.cancelsTouchesInView=true
        pan.delegate=context.coordinator
        return pan
    }
    func handleUIGestureRecognizerAction(_ recognizer:UIPanGestureRecognizer,context:Context){
        // Global coordinates do not shift when the content itself slides.
        let translation=recognizer.translation(in:nil).x
        switch recognizer.state{
        case .began:onBegin(translation)
        case .changed:onChange(translation)
        case .ended:
            onEnd(translation)
        case .cancelled,.failed:onCancel()
        default:break
        }
    }
}

struct ConversationSwipeRow<Content: View>: View {
    let chat: Conversation
    @Binding var open: ConversationSwipeSelection?
    let onRead: () -> Void
    let onPin: () -> Void
    let onMore: () -> Void
    let onArchive: () -> Void
    let onDelete: (Bool) -> Void
    var onOpen:(()->Void)?=nil
    var onOpenStatus:(()->Void)?=nil
    var hybridAvatar=false
    @AppStorage(PixelModKeys.compactChats) private var compactChats=false
    @ScaledMetric(relativeTo:.body) private var standardAvatar:CGFloat=56
    @State private var rowHeight:CGFloat=80
    @ViewBuilder let content: () -> Content
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @GestureState(resetTransaction: Transaction(animation: .spring(response: 0.28, dampingFraction: 0.87))) private var drag = ConversationSwipeDrag()
    @State private var width: CGFloat = 390
    @State private var confirmDelete = false
    @State private var feedbackSide: ConversationSwipeSide? = nil
    @State private var horizontalIntent:Bool?=nil
    @State private var nativeDelta:CGFloat?=nil
    @State private var dragOrigin:CGFloat?=nil
    @State private var suppressTapUntil=Date.distantPast

    private let green = Color(red: 0.12, green: 0.78, blue: 0.35)
    private let gray = Color(red: 0.23, green: 0.25, blue: 0.25)
    private let red = Color(red: 0.99, green: 0.20, blue: 0.30)
    private var metrics: ConversationSwipeMetrics { .init(width: width) }
    private var base: CGFloat {
        guard open?.id == chat.id else { return 0 }
        return open?.side == .leading ? metrics.leadingStop : -metrics.trailingStop
    }
    private var horizontalActive:Bool{nativeDelta != nil || drag.horizontal==true}
    private var position: CGFloat {
        metrics.offset(base:horizontalActive ? (dragOrigin ?? base):base,delta:nativeDelta ?? (drag.horizontal==true ? drag.delta:0))
    }
    private var readLabel: String { chat.unread > 0 ? "Lida" : "Não lida" }
    private var pinLabel: String { chat.isPinned ? "Desafixar" : "Fixar" }
    private var archiveLabel: String { chat.archived ? "Desarquivar" : "Arquivar" }

    @ViewBuilder var body:some View{
        if #available(iOS 18.0,*){
            rowBody.gesture(PixelHorizontalPan(onBegin:beginNativeSwipe,onChange:changeNativeSwipe,onEnd:endNativeSwipe,onCancel:cancelSwipe))
        }else{
            rowBody.simultaneousGesture(swipe)
        }
    }

    private var rowBody: some View {
        ZStack {
            if position > 0 {
                let a = metrics.actionWidths(reveal: position, side: .leading)
                HStack(spacing: 0) {
                    action(readLabel, glyph: chat.unread > 0 ? .read : .unread, color: green,
                           foreground: .black, width: a.primary, alignment: position > metrics.leadingStop ? .trailing : .center) { perform(onRead) }
                    action(pinLabel, glyph: chat.isPinned ? .unpin : .pin, color: gray,
                           foreground: .white, width: a.secondary) { perform(onPin) }
                }.frame(maxWidth: .infinity, alignment: .leading)
            } else if position < 0 {
                let a = metrics.actionWidths(reveal: -position, side: .trailing)
                HStack(spacing: 0) {
                    action("Mais", glyph: .more, color: gray, foreground: .white, width: a.secondary) { perform(onMore) }
                    action("Apagar", glyph: .trash, color: red, foreground: .black, width: a.secondary) { confirmDelete = true }
                    action(archiveLabel, glyph: .archive, color: green, foreground: .black,
                           width: a.primary, alignment: -position > metrics.trailingStop ? .leading : .center) { perform(onArchive) }
                }.frame(maxWidth: .infinity, alignment: .trailing)
            }
            content()
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(pixelBackground)
                .contentShape(Rectangle())
                .onTapGesture(count:1,coordinateSpace:.local){point in
                    guard Date() >= suppressTapUntil,horizontalIntent != true else{return}
                    if open != nil{withAnimation(settleAnimation){open=nil};return}
                    // Only the status avatar's actual circular bounds open it.
                    // The row name/preview still opens the conversation.
                    let diameter=PixelConversationAvatarSizing.diameter(standard:standardAvatar,compact:compactChats,hybrid:hybridAvatar)
                    let dx=point.x-(16+diameter/2),dy=point.y-rowHeight/2
                    if let onOpenStatus,dx*dx+dy*dy<=diameter*diameter/4{onOpenStatus()}
                    else{onOpen?()}
                }
                .accessibilityAction(named:Text("Abrir conversa")){if open != nil{open=nil}else{onOpen?()}}
                .accessibilityActions{
                    if let onOpenStatus{
                        Button("Ver status"){if open != nil{open=nil}else{onOpenStatus()}}
                    }
                }
                .offset(x: position)
        }
        .clipped()
        .background {
            GeometryReader { geo in
                Color.clear.onAppear { width = geo.size.width;rowHeight=geo.size.height }
                    .onChange(of: geo.size.width) { _, new in width = new }
                    .onChange(of: geo.size.height) { _, new in rowHeight=new }
            }
        }
        .contentShape(Rectangle())
        .onChange(of: metrics.committed(position)) { _, side in
            guard horizontalActive else { feedbackSide = nil; return }
            if let side, side != feedbackSide {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
            }
            feedbackSide = side
        }
        .onChange(of:drag.horizontal){_,active in
            if active != true {
                feedbackSide=nil
                DispatchQueue.main.async{
                    if drag.horizontal==nil && nativeDelta==nil{horizontalIntent=nil;dragOrigin=nil}
                }
            }
        }
        .onDisappear{cancelSwipe();if open?.id==chat.id{open=nil}}
        .onChange(of:scenePhase){_,phase in if phase != .active{cancelSwipe();if open?.id==chat.id{open=nil}}}
        .popover(isPresented: $confirmDelete, attachmentAnchor: .rect(.bounds), arrowEdge: .trailing) {
            VStack(alignment: .leading, spacing: 12) {
                Text("Deseja apagar a conversa?").font(.system(size: 16, weight: .semibold))
                Text("Esta conversa e suas mensagens de demonstração serão removidas do Pixel neste dispositivo.")
                    .font(.system(size: 13)).foregroundStyle(pixelMuted)
                Text("Você também pode apagar e bloquear este contato localmente.")
                    .font(.system(size: 13)).foregroundStyle(pixelMuted)
                deleteButton("Apagar", block: false)
                if chat.isPerson && !chat.title.hasPrefix("Minhas notas") { deleteButton("Apagar e bloquear", block: true) }
                Button("Cancelar") { confirmDelete = false }.font(.system(size: 14)).frame(maxWidth: .infinity)
            }
            .padding(16).frame(width: 250)
            .presentationCompactAdaptation(.popover)
            .presentationBackground(.ultraThinMaterial)
        }
        .accessibilityAction(named: Text(readLabel)) { perform(onRead) }
        .accessibilityAction(named: Text(pinLabel)) { perform(onPin) }
        .accessibilityAction(named: Text(archiveLabel)) { perform(onArchive) }
        .accessibilityAction(named: Text("Mais opções")) { perform(onMore) }
        .accessibilityAction(named: Text("Apagar conversa")) { confirmDelete = true }
    }

    private var swipe: some Gesture {
        DragGesture(minimumDistance: 18, coordinateSpace: .global)
            .updating($drag) { value, state, transaction in
                if state.horizontal == nil {
                    state.horizontal = PixelSwipeDirection.horizontal(x:value.translation.width,y:value.translation.height)
                }
                if state.horizontal == true {
                    transaction.animation = nil
                    state.delta = value.translation.width
                }
            }
            .onChanged { value in
                if horizontalIntent==nil{
                    horizontalIntent=PixelSwipeDirection.horizontal(x:value.translation.width,y:value.translation.height)
                    dragOrigin=base
                }
                guard horizontalIntent==true else{return}
                suppressTapUntil=Date().addingTimeInterval(0.45)
                if let current=open,current.id != chat.id{withAnimation(settleAnimation){open=nil}}
            }
            .onEnded { value in
                let origin=dragOrigin ?? base
                let wasHorizontal=horizontalIntent ?? (PixelSwipeDirection.horizontal(x:value.translation.width,y:value.translation.height))
                defer{horizontalIntent=nil;dragOrigin=nil}
                guard wasHorizontal else{return}
                suppressTapUntil=Date().addingTimeInterval(0.45)
                let actual=metrics.offset(base:origin,delta:value.translation.width)
                // Snap at the panel threshold. Never execute the
                // first action from a partial or merely fast swipe.
                if let committed=metrics.committed(actual){
                    perform(committed == .leading ? onRead:onArchive)
                }else{
                    withAnimation(settleAnimation){
                        open=metrics.rest(actual).map{.init(id:chat.id,side:$0)}
                    }
                }
            }
    }
    private func beginNativeSwipe(_ translation:CGFloat){
        dragOrigin=base
        horizontalIntent=true
        nativeDelta=translation
        suppressTapUntil=Date().addingTimeInterval(0.45)
        if let current=open,current.id != chat.id{withAnimation(settleAnimation){open=nil}}
    }
    private func changeNativeSwipe(_ translation:CGFloat){
        guard nativeDelta != nil else{return}
        nativeDelta=translation
        suppressTapUntil=Date().addingTimeInterval(0.45)
    }
    private func endNativeSwipe(_ translation:CGFloat){
        guard nativeDelta != nil else{return}
        let origin=dragOrigin ?? base
        let actual=metrics.offset(base:origin,delta:translation)
        suppressTapUntil=Date().addingTimeInterval(0.45)
        withAnimation(settleAnimation){
            nativeDelta=nil;dragOrigin=nil;horizontalIntent=nil;feedbackSide=nil
            if let committed=metrics.committed(actual){
                open=nil
                if committed == .leading{onRead()}else{onArchive()}
            }else{
                open=metrics.rest(actual).map{.init(id:chat.id,side:$0)}
            }
        }
    }
    private func cancelSwipe(){
        withAnimation(settleAnimation){nativeDelta=nil;dragOrigin=nil;horizontalIntent=nil;feedbackSide=nil}
    }
    private var settleAnimation: Animation? { reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.87) }
    private func perform(_ action: () -> Void) {
        withAnimation(settleAnimation) { open = nil; action() }
    }
    private func deleteButton(_ title: String, block: Bool) -> some View {
        Button {
            confirmDelete = false
            perform { onDelete(block) }
        } label: {
            Text(title).font(.system(size: 15, weight: .semibold)).foregroundStyle(Color(red: 1, green: 0.36, blue: 0.42))
                .frame(maxWidth: .infinity).frame(height: 40)
                .background(.white.opacity(0.12), in: Capsule())
        }.buttonStyle(.plain)
    }
    private func action(_ title: String, glyph: SwipeGlyph.Kind, color: Color, foreground: Color, width: CGFloat,
                        alignment: Alignment = .center, execute: @escaping () -> Void) -> some View {
        Button(action: execute) {
            VStack(spacing: 4) {
                SwipeGlyph(kind: glyph, color: foreground).frame(width: 25, height: 25)
                Text(title).font(.system(size: 14)).lineLimit(1).minimumScaleFactor(0.76)
            }
            .frame(width: min(metrics.actionWidth, width))
            .opacity(width >= 32 ? 1 : 0)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: alignment)
            .foregroundStyle(foreground)
            .frame(width: max(0, width))
            .background(color)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(horizontalActive || width < 32)
        .accessibilityHidden(width < 32)
    }
}

// Custom vector silhouettes for swipe actions.
private struct SwipeGlyph: View {
    enum Kind: Equatable { case read, unread, pin, unpin, more, trash, archive }
    let kind: Kind
    let color: Color
    var body: some View {
        Canvas { ctx, bounds in
            var c = ctx
            c.scaleBy(x: bounds.width / 24, y: bounds.height / 24)
            func polygon(_ points: [CGPoint]) -> Path {
                var p = Path()
                if let first = points.first {
                    p.move(to: first); for point in points.dropFirst() { p.addLine(to: point) }; p.closeSubpath()
                }
                return p
            }
            func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { .init(x: x, y: y) }
            func fill(_ path: Path) { c.fill(path, with: .color(color)) }
            func round(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat = 1) {
                fill(Path(roundedRect: CGRect(x:x,y:y,width:w,height:h), cornerRadius:r))
            }
            switch kind {
            case .read, .unread:
                var p = Path()
                p.move(to:pt(4,17));p.addCurve(to:pt(12,2),control1:pt(-4,9),control2:pt(5,2))
                p.addCurve(to:pt(17,18),control1:pt(24,0),control2:pt(27,16))
                p.addQuadCurve(to:pt(9,19),control:pt(14,20))
                p.addLine(to:pt(4,23));p.closeSubpath();fill(p)
                if kind == .unread {
                    c.fill(Path(ellipseIn:CGRect(x:15,y:0,width:9,height:9)),with:.color(Color(red:0.12,green:0.78,blue:0.35)))
                    c.stroke(Path(ellipseIn:CGRect(x:16,y:1,width:7,height:7)),with:.color(color),lineWidth:1.9)
                }
            case .pin, .unpin:
                var p = Path()
                p.move(to:pt(12,2));p.addQuadCurve(to:pt(14,2),control:pt(13,0))
                p.addLine(to:pt(22,10));p.addQuadCurve(to:pt(20,12),control:pt(23,13))
                p.addLine(to:pt(17,10));p.addLine(to:pt(13,14));p.addLine(to:pt(14,17))
                p.addLine(to:pt(12,19));p.addLine(to:pt(8,15));p.addLine(to:pt(2,22))
                p.addQuadCurve(to:pt(1,21),control:pt(0,23));p.addLine(to:pt(7,13));p.addLine(to:pt(3,9))
                p.addLine(to:pt(5,7));p.addLine(to:pt(8,8));p.addLine(to:pt(12,4));p.closeSubpath();fill(p)
                if kind == .unpin { var slash=Path();slash.move(to:pt(2,2));slash.addLine(to:pt(22,22));c.stroke(slash,with:.color(grayBacking),style:StrokeStyle(lineWidth:4,lineCap:.round));c.stroke(slash,with:.color(color),style:StrokeStyle(lineWidth:2,lineCap:.round)) }
            case .more:
                for x in [4.0,10.5,17.0] { fill(Path(ellipseIn:CGRect(x:x,y:10,width:3.2,height:3.2))) }
            case .trash:
                round(3,4,18,3);round(9,1,6,3)
                fill(polygon([pt(5,8),pt(19,8),pt(17.5,22),pt(6.5,22)]))
                for x in [9.0,14.0] { c.fill(Path(roundedRect:CGRect(x:x,y:10,width:1.2,height:9),cornerRadius:0.6),with:.color(Color(red:0.99,green:0.20,blue:0.30))) }
            case .archive:
                round(2,3,20,4);round(4,8,16,13,2)
                c.fill(Path(roundedRect:CGRect(x:9,y:11,width:6,height:1.9),cornerRadius:0.9),with:.color(Color(red:0.12,green:0.78,blue:0.35)))
            }
        }.accessibilityHidden(true)
    }
    private var grayBacking: Color { Color(red: 0.23, green: 0.25, blue: 0.25) }
}

struct ConversationSwipeMoreSheet: View {
    @EnvironmentObject private var model: PixelStore
    @Environment(\.dismiss) private var dismiss
    let id: UUID
    @State private var edit = false
    @State private var lists = false
    @State private var confirm: String? = nil
    @State private var report = false
    @State private var reportComplete=false
    @State private var changeLock=false
    private var chat: Conversation? { model.chat(id) }

    var body: some View {
        ScrollView {
            if let chat {
                VStack(spacing: 12) {
                    HStack(spacing: 10) {
                        Avatar(initials: chat.initials, color: chat.color, size: 34, photoJPEG: chat.groupPreferences?.photoJPEG)
                        Text(chat.title).font(.system(size: 17, weight: .semibold)).lineLimit(1)
                        Spacer(minLength: 0)
                        AccountCircleButton(icon: .close, label: "Fechar") { dismiss() }
                    }
                    AccountCard(sheet: true) {
                        if chat.isPerson { option("Editar contato", icon: "person.crop.circle.badge.plus") { edit = true }; divider }
                        option(chat.muted == true ? "Reativar som" : "Silenciar", icon: chat.muted == true ? "bell" : "bell.slash") { model.toggleMute(id); dismiss() }
                        divider
                        option(chat.locked == true ? "Destrancar conversa" : "Trancar conversa", asset: "GroupPNGLockChat") { changeLock=true }
                        divider
                        option(chat.favorite ? "Remover dos favoritos" : "Adicionar aos favoritos", icon: "heart") { model.toggleFavorite(id); dismiss() }
                        divider
                        option("Adicionar à lista", icon: "person.crop.rectangle.stack") { lists = true }
                        divider
                        option("Limpar conversa", icon: "xmark.circle") { confirm = "Limpar" }
                    }
                    AccountCard(sheet: true) {
                        if chat.isPerson{option("Denunciar ao Pixel", icon: "exclamationmark.triangle") { report = true }}
                        divider
                        if chat.isPerson{option(chat.blocked == true ? "Desbloquear " + chat.title : "Bloquear " + chat.title, icon: "nosign") { confirm = chat.blocked == true ? "Desbloquear" : "Bloquear" }}
                        divider
                        option("Apagar conversa", icon: "trash", destructive: true) { confirm = "Apagar" }
                    }
                }.padding(.horizontal, 16).padding(.top, 12).padding(.bottom, 18)
            }
        }
        .scrollIndicators(.hidden)
        .presentationDetents([.height(505), .large]).pixelBottomSheetLayout([.height(505), .large], radius: 34, grabber: false)
        .presentationDragIndicator(.hidden)
        .presentationCornerRadius(34)
        .pixelNativeSheetBackground(accountSheetBackground)
        .pixelBottomSheet(isPresented:$changeLock){LockChangeSheet(id:id){DispatchQueue.main.asyncAfter(deadline:.now()+0.25){dismiss()}}}
        .sheet(isPresented: $edit) { EditContactSheet(id: id) }
        .pixelBottomSheet(isPresented: $lists) { if let chat { ContextListsDemo(chat: chat) } }
        .confirmationDialog("Denunciar ao Pixel?",isPresented:$report,titleVisibility:.visible){
            Button("Denunciar",role:.destructive){model.reportSender(id,block:false);reportComplete=true}
            Button("Denunciar e bloquear",role:.destructive){model.reportSender(id,block:true);reportComplete=true}
            Button("Cancelar",role:.cancel){}
        }message:{Text("Demonstração local. Nenhuma mensagem será compartilhada.")}
        .alert("Denúncia registrada localmente",isPresented:$reportComplete){Button("OK",role:.cancel){}}
        .confirmationDialog((confirm ?? "") + " conversa?", isPresented: Binding(get: { confirm != nil }, set: { if !$0 { confirm = nil } }), titleVisibility: .visible) {
            Button(confirm ?? "Confirmar", role: .destructive) {
                switch confirm {
                case "Limpar": model.clearConversation(id)
                case "Bloquear", "Desbloquear": model.toggleBlock(id)
                case "Apagar": model.deleteConversation(id)
                default: break
                }
                confirm = nil; dismiss()
            }
            if confirm == "Apagar", chat?.group == false { Button("Apagar e bloquear", role: .destructive) { model.deleteAndBlockConversation(id); confirm = nil; dismiss() } }
            Button("Cancelar", role: .cancel) { confirm = nil }
        } message: { Text("A alteração afeta somente esta demonstração local.") }
    }

    private var divider: some View { Rectangle().fill(pixelDivider).frame(height: 0.5).padding(.leading, 47).padding(.trailing, 12) }
    private func option(_ title: String, icon: String = "", asset: String? = nil, destructive: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Group {
                    if let asset {
                        Image(asset).renderingMode(.template).resizable().scaledToFit().frame(width:24,height:24)
                    } else {
                        Image(systemName: icon).font(.system(size: 19))
                    }
                }.frame(width:24).accessibilityHidden(true)
                Text(title).font(.system(size: 15)).lineLimit(1)
                Spacer(minLength: 0)
            }.foregroundStyle(destructive ? .red : .white).padding(.horizontal, 14).frame(minHeight: 44).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
}
