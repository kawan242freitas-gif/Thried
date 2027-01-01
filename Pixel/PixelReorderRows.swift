import SwiftUI
import Combine
import UIKit

struct PixelReorderViewportKey:PreferenceKey {
    static var defaultValue:CGRect = .zero
    static func reduce(value:inout CGRect,nextValue:()->CGRect) { value=nextValue() }
}
private struct PixelReorderCardKey:PreferenceKey {
    static var defaultValue:CGRect = .zero
    static func reduce(value:inout CGRect,nextValue:()->CGRect) { value=nextValue() }
}

// UIKit owns touches that start on the visible reorder handle. A zero-delay
// long press remains attached to that original UIView while SwiftUI translates
// the row. The enclosing scroll view's pan waits for this touch only;
// ordinary scrolling remains available everywhere outside the handle.
private struct PixelNativeReorderHandle:UIViewRepresentable {
    let enabled:Bool
    let onBegin:(CGFloat)->Void
    let onChange:(CGFloat)->Void
    let onEnd:(CGFloat)->Void
    let onCancel:()->Void

    final class Coordinator:NSObject,UIGestureRecognizerDelegate {
        var parent:PixelNativeReorderHandle
        var initialWindowY:CGFloat?
        init(_ parent:PixelNativeReorderHandle){self.parent=parent}

        func gestureRecognizerShouldBegin(_ gestureRecognizer:UIGestureRecognizer)->Bool {
            parent.enabled
        }
        func gestureRecognizer(_ gestureRecognizer:UIGestureRecognizer,
                               shouldBeRequiredToFailBy otherGestureRecognizer:UIGestureRecognizer)->Bool {
            // Give the handle precedence over ancestor scroll/presentation pans.
            // Because this recognizer lives on the 44pt handle UIView, it is
            // absent from touch sequences that start on the rest of the list.
            otherGestureRecognizer is UIPanGestureRecognizer
        }
        func gestureRecognizer(_ gestureRecognizer:UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith otherGestureRecognizer:UIGestureRecognizer)->Bool {
            false
        }

        @objc func dragged(_ recognizer:UILongPressGestureRecognizer) {
            guard let view=recognizer.view else{return}
            // Window coordinates are invariant as the hosting view, card and row
            // move. Local coordinates would counteract the row's own offset.
            let y=recognizer.location(in:view.window).y
            switch recognizer.state {
            case .began:
                initialWindowY=y
                parent.onBegin(recognizer.location(in:view).y-view.bounds.midY)
            case .changed:
                guard let initialWindowY else{return}
                parent.onChange(y-initialWindowY)
            case .ended:
                guard let initialWindowY else{return}
                self.initialWindowY=nil
                parent.onEnd(y-initialWindowY)
            case .cancelled,.failed:
                guard initialWindowY != nil else{return}
                initialWindowY=nil
                parent.onCancel()
            default:break
            }
        }
    }

    func makeCoordinator()->Coordinator{Coordinator(self)}
    func makeUIView(context:Context)->UIView {
        let view=UIView(frame:.zero)
        view.backgroundColor = .clear
        view.isUserInteractionEnabled=true
        // The SwiftUI glyph retains VoiceOver label and move actions.
        view.isAccessibilityElement=false
        let gesture=UILongPressGestureRecognizer(target:context.coordinator,
                                                 action:#selector(Coordinator.dragged(_:)))
        gesture.minimumPressDuration=0
        gesture.allowableMovement = .greatestFiniteMagnitude
        gesture.numberOfTouchesRequired=1
        gesture.cancelsTouchesInView=true
        gesture.delaysTouchesBegan=false
        gesture.delaysTouchesEnded=true
        gesture.delegate=context.coordinator
        gesture.isEnabled=enabled
        view.addGestureRecognizer(gesture)
        return view
    }
    func updateUIView(_ view:UIView,context:Context) {
        context.coordinator.parent=self
        if let gesture=view.gestureRecognizers?.first,gesture.isEnabled != enabled {
            gesture.isEnabled=enabled
        }
    }
    static func dismantleUIView(_ view:UIView,coordinator:Coordinator) {
        // SwiftUI removes a handle when its card exits. Invalidate the native
        // tracking state without committing a half-completed move.
        if coordinator.initialWindowY != nil {
            coordinator.initialWindowY=nil
            let cancel=coordinator.parent.onCancel
            DispatchQueue.main.async{cancel()}
        }
    }
}

// Stable row identities remain in their original array while moving. Neighbors
// independently animate into the vacant slot; only the dragged layer tracks y.
struct PixelReorderRows:View {
    @Binding var order:[PixelChatList]
    @Binding var moving:Bool
    var viewport:CGRect
    var scrollTo:(Int,UnitPoint)->Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @ScaledMetric(relativeTo:.body) private var rowHeight:CGFloat=51
    @State private var cardFrame:CGRect = .zero
    @State private var activeID:String?
    @State private var origin:Int=0
    @State private var target:Int=0
    @State private var center:CGFloat=0
    @State private var fingerY:CGFloat=0
    @State private var grabOffset:CGFloat=0
    @State private var originalCardTop:CGFloat?
    @State private var latestTranslation:CGFloat=0
    @State private var dragToken:UUID?
    @State private var settling=false
    private var scrollClockActive:Bool{scenePhase == .active && activeID != nil && !settling}
    private let cardColor=pixelSurface(0.14)

    private var height:CGFloat { CGFloat(order.count)*rowHeight }
    private var motion:Animation? { reduceMotion ? nil:.easeInOut(duration:0.23) }

    var body:some View {
        ZStack(alignment:.top) {
            // The anchor views keep the scroll targets fixed even while visible
            // rows are translated through the drag layer.
            VStack(spacing:0) {
                ForEach(order.indices,id:\.self) { i in
                    Color.clear.frame(height:rowHeight).id("pixel-reorder-slot-\(i)")
                }
            }.allowsHitTesting(false).accessibilityHidden(true)
            ForEach(order) { item in
                if let i=order.firstIndex(where:{$0.id==item.id}) {
                    let slot=visualSlot(i)
                    let active=activeID==item.id
                    row(item,slot:slot,active:active)
                        .offset(y:active ? center-rowHeight/2 : CGFloat(slot)*rowHeight)
                        .zIndex(active ? 10:0)
                        .animation(active && !settling ? nil:motion,value:slot)
                        .transaction { transaction in
                            if active && !settling {
                                transaction.animation=nil
                                transaction.disablesAnimations=true
                            }
                        }
                }
            }
        }
        .frame(height:height,alignment:.top)
        .background {
            GeometryReader { geo in
                Color.clear.preference(key:PixelReorderCardKey.self,value:geo.frame(in:.global))
            }
        }
        .onPreferenceChange(PixelReorderCardKey.self) { frame in
            cardFrame=frame
            if activeID != nil && !settling {
                if originalCardTop==nil && frame.height>0 {originalCardTop=frame.minY}
                updatePosition(latestTranslation)
            }
        }
        .task(id:scrollClockActive){
            while !Task.isCancelled && scrollClockActive{
                do{try await Task.sleep(for:.milliseconds(200),tolerance:.milliseconds(20))}catch{return}
                guard !Task.isCancelled,scrollClockActive else{return}
                autoscroll()
            }
        }
        .onChange(of:scenePhase) { _,phase in
            if phase != .active {resetDrag()}
        }
        .onDisappear {resetDrag()}
    }

    private func visualSlot(_ i:Int)->Int {
        guard activeID != nil else { return i }
        if i==origin { return target }
        if origin<target && i>origin && i<=target { return i-1 }
        if target<origin && i>=target && i<origin { return i+1 }
        return i
    }

    private func row(_ item:PixelChatList,slot:Int,active:Bool)->some View {
        let top:CGFloat = !active && slot==0 ? 25:0
        let bottom:CGFloat = !active && slot==order.count-1 ? 25:0
        let shape=UnevenRoundedRectangle(topLeadingRadius:top,bottomLeadingRadius:bottom,bottomTrailingRadius:bottom,topTrailingRadius:top)
        return HStack(spacing:6) {
            Button {
                guard activeID==nil else { return }
                withAnimation(motion) { order.removeAll{$0.id==item.id} }
            } label: {
                Circle().fill(Color(red:1,green:0.23,blue:0.29))
                    .frame(width:22,height:22)
                    .overlay { Capsule().fill(.white).frame(width:11,height:1.7) }
                    .frame(width:44,height:44)
                    .contentShape(Rectangle())
            }.buttonStyle(.plain)
                .accessibilityLabel("Remover \(item.display)")
            Text(item.display)
                .font(.body)
                .foregroundStyle(pixelInk)
                .lineLimit(2)
                .minimumScaleFactor(0.75)
                .frame(maxWidth:.infinity,alignment:.leading)
            AccountGlyph(icon:.reorder,color:Color(white:0.40),size:23)
                .frame(width:44,height:44)
                .contentShape(Rectangle())
                .overlay {
                    PixelNativeReorderHandle(
                        enabled:activeID==nil || activeID==item.id,
                        onBegin:{localGrab in begin(item,grab:localGrab)},
                        onChange:{translation in change(item,translation:translation)},
                        onEnd:{translation in end(item,translation:translation)},
                        onCancel:{cancel(item)}
                    )
                    .frame(width:44,height:44)
                    .accessibilityHidden(true)
                }
                .accessibilityElement(children:.ignore)
                .accessibilityLabel("Reordenar \(item.display)")
                .accessibilityHint("Arraste pela alça para alterar a posição.")
                .accessibilityAction(named:Text("Mover para cima")) { accessibleMove(item,by:-1) }
                .accessibilityAction(named:Text("Mover para baixo")) { accessibleMove(item,by:1) }
        }.padding(.horizontal,10)
            .frame(height:rowHeight)
            .background(cardColor,in:shape)
            .overlay(alignment:.bottom) {
                if slot<order.count-1 && !active {
                    Rectangle().fill(pixelInk.opacity(0.12))
                        .frame(height:0.7).padding(.leading,56).padding(.trailing,16)
                }
            }
            .overlay {
                if active { shape.fill(.black.opacity(0.20)).allowsHitTesting(false) }
            }
            .shadow(color:.black.opacity(active ? 0.32:0),radius:active ? 4:0,x:0,y:active ? 3:0)
    }

    private func begin(_ item:PixelChatList,grab:CGFloat) {
        guard !settling,activeID==nil,let index=order.firstIndex(where:{$0.id==item.id}) else{return}
        origin=index;target=index
        center=(CGFloat(index)+0.5)*rowHeight
        grabOffset=grab
        originalCardTop=cardFrame.height>0 ? cardFrame.minY:nil
        latestTranslation=0
        dragToken=UUID()
        activeID=item.id
        moving=true
        updatePosition(0)
    }
    private func change(_ item:PixelChatList,translation:CGFloat) {
        guard activeID==item.id,!settling else{return}
        updatePosition(translation)
    }
    private func end(_ item:PixelChatList,translation:CGFloat) {
        guard activeID==item.id,!settling else{return}
        updatePosition(translation)
        finish(commit:true)
    }
    private func cancel(_ item:PixelChatList) {
        guard activeID==item.id,!settling else{return}
        finish(commit:false)
    }
    private func updatePosition(_ translation:CGFloat) {
        guard activeID != nil,!settling,!order.isEmpty else{return}
        latestTranslation=translation
        let startCenter=(CGFloat(origin)+0.5)*rowHeight
        // Dragging never depends on geometry preferences arriving. The delta
        // comes immediately from UIKit. If programmatic autoscroll moves the
        // card, compensate by the measured difference from its starting top.
        let scrollCompensation=originalCardTop.map {
            cardFrame.height>0 ? $0-cardFrame.minY:0
        } ?? 0
        let raw=startCenter+translation+scrollCompensation
        let first=rowHeight/2
        let last=height-rowHeight/2
        let nextCenter=min(last+rowHeight*0.12,max(first-rowHeight*0.12,raw))
        fingerY=(originalCardTop ?? cardFrame.minY)+startCenter+grabOffset+translation
        var immediate=Transaction(animation:nil)
        immediate.disablesAnimations=true
        withTransaction(immediate){center=nextCenter}
        // Only the neighbors animate their changed slots. Never animate the
        // active row in response to ordinary finger movement.
        let next=max(0,min(order.count-1,Int(((center-first)/rowHeight).rounded())))
        if next != target {withAnimation(motion){target=next}}
    }

    private func finish(commit:Bool) {
        guard let id=activeID,let token=dragToken,!settling else{return}
        settling=true
        let destination=commit ? target:origin
        let delay:Double=reduceMotion ? 0:0.20
        withAnimation(reduceMotion ? nil:.easeOut(duration:delay)) {
            target=destination
            center=(CGFloat(destination)+0.5)*rowHeight
        }
        let settle={
            guard activeID==id,dragToken==token else{return}
            var nextOrder=order
            if commit,let old=nextOrder.firstIndex(where:{$0.id==id}),destination != old {
                let item=nextOrder.remove(at:old)
                nextOrder.insert(item,at:min(destination,nextOrder.count))
            }
            var immediate=Transaction(animation:nil)
            immediate.disablesAnimations=true
            withTransaction(immediate) {
                if commit{order=nextOrder}
                resetDrag()
            }
        }
        if delay==0 {settle()}
        else{DispatchQueue.main.asyncAfter(deadline:.now()+delay,execute:settle)}
    }
    private func resetDrag() {
        dragToken=nil
        activeID=nil
        settling=false
        originalCardTop=nil
        latestTranslation=0
        moving=false
    }

    private func accessibleMove(_ item:PixelChatList,by delta:Int) {
        guard activeID==nil,let old=order.firstIndex(where:{$0.id==item.id}) else{return}
        let destination=min(order.count-1,max(0,old+delta))
        guard destination != old else{return}
        var nextOrder=order
        let moved=nextOrder.remove(at:old)
        nextOrder.insert(moved,at:destination)
        withAnimation(motion){order=nextOrder}
    }

    private func autoscroll() {
        guard activeID != nil,!settling,originalCardTop != nil,viewport.height>0,cardFrame.height>0 else{return}
        let threshold:CGFloat=32
        if fingerY>viewport.maxY-threshold,cardFrame.maxY>viewport.maxY+2 {
            let next=min(order.count-1,max(0,Int(ceil((viewport.maxY-cardFrame.minY)/rowHeight))))
            scrollTo(next,.bottom)
        } else if fingerY<viewport.minY+threshold,cardFrame.minY<viewport.minY-2 {
            let next=min(order.count-1,max(0,Int(floor((viewport.minY-cardFrame.minY)/rowHeight))-1))
            scrollTo(next,.top)
        }
    }
}
