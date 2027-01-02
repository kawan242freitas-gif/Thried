import SwiftUI
import UIKit

/// One session is retained while full screen, floating or transitioning. In
/// particular there is no second player or reconstruction on tapping the circle.
struct PixelFloatingStatusSession:Identifiable {
    let id=UUID()
    let story:UpdateStory
    let sequence:[UpdateStory]
    let segment:Int
    let originChatID:UUID?
    let entryFrame:CGRect?
}

@MainActor final class PixelStatusFloatingController:ObservableObject {
    enum Phase:Equatable {
        case opening,expanded,minimizing,floating,expanding
        var transitioning:Bool{self == .opening || self == .minimizing || self == .expanding}
        var pauses:Bool{self != .expanded}
        var compact:Bool{self == .minimizing || self == .floating}
    }
    @Published private(set) var session:PixelFloatingStatusSession?
    @Published private(set) var phase:Phase = .expanded
    @Published private(set) var morph:CGFloat=0
    @Published private(set) var position=CGPoint(x:0.72,y:0.65)
    private var transitionToken=UUID()
    private(set) var currentStoryID:Int?
    func displayedStory(_ id:Int){guard session != nil else{return};currentStoryID=id}
    func open(_ story:UpdateStory,sequence:[UpdateStory],segment:Int=0,originChatID:UUID?=nil,entryFrame:CGRect?=nil,reduceMotion:Bool){
        guard !story.channel,!story.archived,story.isActive() else{return}
        if phase == .floating,session?.story.id==story.id{expand(reduceMotion:reduceMotion);return}
        // A stale completion from a replaced session cannot change the new one.
        transitionToken=UUID()
        var transaction=Transaction(animation:nil);transaction.disablesAnimations=true
        withTransaction(transaction){
            phase = entryFrame != nil && !reduceMotion ? .opening:.expanded
            morph=phase == .opening ? 1:0
            position=CGPoint(x:0.72,y:0.65)
            currentStoryID=story.id
            session=PixelFloatingStatusSession(story:story,sequence:sequence,segment:segment,originChatID:originChatID,entryFrame:entryFrame)
        }
    }
    func completeOpening(_ id:UUID,reduceMotion:Bool){
        guard session?.id==id,phase == .opening else{return}
        transition(to:0,final:.expanded,duration:reduceMotion ? 0:0.34)
    }
    func minimize(reduceMotion:Bool){
        guard session != nil,phase == .expanded else{return}
        phase = .minimizing
        transition(to:1,final:.floating,duration:reduceMotion ? 0:0.38)
    }
    func expand(reduceMotion:Bool){
        guard phase == .floating,session != nil else{return}
        phase = .expanding
        transition(to:0,final:.expanded,duration:reduceMotion ? 0:0.38)
    }
    func move(to point:CGPoint){guard phase == .floating else{return};position=point}
    func close(){
        transitionToken=UUID()
        var transaction=Transaction(animation:nil);transaction.disablesAnimations=true
        withTransaction(transaction){session=nil;currentStoryID=nil;phase = .expanded;morph=0}
    }
    private func transition(to value:CGFloat,final:Phase,duration:Double){
        let token=UUID();transitionToken=token
        withAnimation(duration==0 ? nil:.easeInOut(duration:duration)){morph=value}
        if duration==0{phase=final;return}
        DispatchQueue.main.asyncAfter(deadline:.now()+duration){[weak self] in
            guard let self,self.transitionToken==token,self.session != nil else{return}
            self.phase=final
        }
    }
}

struct PixelStatusAvatarFrameKey:PreferenceKey {
    static var defaultValue:[UUID:CGRect]=[:]
    static func reduce(value:inout [UUID:CGRect],nextValue:()->[UUID:CGRect]){value.merge(nextValue(),uniquingKeysWith:{_,new in new})}
}

/// An animatable mask independent of the player layout. The full media retains
/// its original aspect-fill scale; the mask becomes a true circular crop.
private struct PixelStatusFloatingMask:Shape {
    var progress:CGFloat
    var animatableData:CGFloat { get{progress} set{progress=newValue} }
    func path(in rect:CGRect)->Path{
        let t=max(0,min(1,progress)),side=min(rect.width,rect.height)
        let w=rect.width+(side-rect.width)*t,h=rect.height+(side-rect.height)*t
        let bounds=CGRect(x:rect.midX-w/2,y:rect.midY-h/2,width:w,height:h)
        return Path(roundedRect:bounds,cornerRadius:side*t/2)
    }
}

struct PixelStatusFloatingHost<Content:View>:View {
    @EnvironmentObject private var controller:PixelStatusFloatingController
    @EnvironmentObject private var model:PixelStore
    @EnvironmentObject private var lock:PixelAppLockController
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let content:Content
    init(@ViewBuilder content:()->Content){self.content=content()}
    private var blocksBackground:Bool{controller.session != nil && controller.phase != .floating}
    var body:some View{
        content
            .blur(radius:controller.session != nil && controller.phase.transitioning && !reduceMotion ? 13:0)
            .animation(reduceMotion ? nil:.easeInOut(duration:0.16),value:controller.phase.transitioning)
            .allowsHitTesting(!blocksBackground)
            .accessibilityHidden(blocksBackground)
            .overlay(alignment:.topLeading){
                if let session=controller.session{
                    PixelStatusFloatingSurface(session:session).id(session.id)
                }
            }
            .onChange(of:lock.locked){_,locked in if locked{controller.close()}}
            .onChange(of:model.ownStatuses){_,stories in
                if let id=controller.currentStoryID,id<=0,!stories.contains(where:{$0.id==id}){controller.close()}
            }
            .onChange(of:model.statusInbox.stories){_,stories in
                if let id=controller.currentStoryID,id>0,!stories.contains(where:{$0.id==id}){controller.close()}
            }
    }
}

private struct PixelStatusFloatingSurface:View {
    let session:PixelFloatingStatusSession
    @EnvironmentObject private var controller:PixelStatusFloatingController
    @EnvironmentObject private var model:PixelStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @GestureState private var drag:CGSize = .zero
    private var window:UIWindow?{
        UIApplication.shared.connectedScenes.compactMap{$0 as? UIWindowScene}
            .filter{$0.activationState == .foregroundActive}.flatMap(\.windows).first{$0.isKeyWindow}
    }
    var body:some View{
        GeometryReader{geo in
            let origin=geo.frame(in:.global).origin
            let fallback=CGSize(width:geo.size.width+geo.safeAreaInsets.leading+geo.safeAreaInsets.trailing,
                                height:geo.size.height+geo.safeAreaInsets.top+geo.safeAreaInsets.bottom)
            let size=window?.bounds.size ?? fallback
            let safe=window?.safeAreaInsets ?? UIEdgeInsets(top:geo.safeAreaInsets.top,left:geo.safeAreaInsets.leading,bottom:geo.safeAreaInsets.bottom,right:geo.safeAreaInsets.trailing)
            let top=safe.top,left=safe.left,right=safe.right
            let bottom=max(safe.bottom,size.height-geo.frame(in:.global).maxY)
            let available=CGRect(x:left+7,y:top+7,width:max(1,size.width-left-right-14),height:max(1,size.height-top-bottom-14))
            let geometry=PixelStatusFloatingGeometry(window:size,safeRect:available)
            let compactBase=geometry.point(for:controller.position)
            let compactPoint=geometry.clamped(CGPoint(x:compactBase.x+drag.width,y:compactBase.y+drag.height))
            let source=controller.phase == .opening ? session.entryFrame:nil
            let targetPoint=source.map{CGPoint(x:$0.midX,y:$0.midY)} ?? compactPoint
            let targetDiameter=source.map{max(1,min($0.width,$0.height))} ?? geometry.diameter
            let target=geometry.target(targetPoint,morph:controller.morph,targetDiameter:targetDiameter)
            let scale=1+(targetDiameter/max(1,min(size.width,size.height))-1)*controller.morph
            let viewport=PixelStatusViewportGeometry(windowSize:size,contentOrigin:CGPoint(x:left,y:top))
            ZStack(alignment:.topLeading){
                StatusViewerDemo(initialStory:session.story,initialSegment:session.segment,sequence:session.sequence,
                    onClose:{controller.close()},onHide:{id in
                        if id<=0{model.removeOwnStatus(id)}else{model.hideIncomingStatus(id)}
                    },onPublish:{model.publishOwnStatus($0)},onViewSegment:{model.markStatusViewed($0,segment:$1)},
                    isLiked:{model.isIncomingStatusLiked($0,segment:$1)},onToggleLike:{model.toggleIncomingStatusLike($0,segment:$1)},
                    managedViewport:viewport,floatingPaused:controller.phase.pauses,
                    floatingChromeHidden:controller.phase.compact || controller.phase == .expanding || controller.phase == .opening,
                    onMinimize:{controller.minimize(reduceMotion:reduceMotion)},
                    onDisplayedStory:{controller.displayedStory($0)})
                    .environment(\.colorScheme,.dark)
                    .frame(width:max(1,size.width-left-right),height:max(1,size.height-top-bottom))
                    .padding(.top,top).padding(.bottom,bottom).padding(.leading,left).padding(.trailing,right)
                    .frame(width:size.width,height:size.height,alignment:.topLeading)
                    .mask{PixelStatusFloatingMask(progress:controller.morph)}
                    .scaleEffect(scale,anchor:.center)
                    .offset(x:target.midX-size.width/2,y:target.midY-size.height/2)
                    .allowsHitTesting(controller.phase == .expanded)
                    .accessibilityHidden(controller.phase != .expanded)
                if controller.phase == .floating {
                    // Only this circle participates in hit testing; the rest of
                    // the underlying app remains usable while media is paused.
                    Circle().fill(Color.clear).contentShape(Circle())
                        .frame(width:geometry.diameter,height:geometry.diameter)
                        .gesture(DragGesture(minimumDistance:6,coordinateSpace:.global)
                            .updating($drag){value,state,_ in state=value.translation}
                            .onEnded{value in
                                let point=CGPoint(x:compactBase.x+value.translation.width,y:compactBase.y+value.translation.height)
                                controller.move(to:geometry.normalized(point))
                            })
                        .onTapGesture{controller.expand(reduceMotion:reduceMotion)}
                        .contextMenu{Button("Fechar status",systemImage:"xmark"){controller.close()}}
                        .accessibilityLabel("Status flutuante")
                        .accessibilityHint("Toque para ampliar ou arraste para mover")
                        .accessibilityAddTraits(.isButton)
                        .accessibilityAction{controller.expand(reduceMotion:reduceMotion)}
                        .accessibilityAction(named:Text("Fechar status")){controller.close()}
                        .position(compactPoint)
                }
            }.frame(width:size.width,height:size.height,alignment:.topLeading)
                .offset(x:-origin.x,y:-origin.y)
        }
        .task(id:session.id){
            // Mount the initial circle before starting its expansion.
            try? await Task.sleep(for:.milliseconds(30))
            guard !Task.isCancelled else{return}
            controller.completeOpening(session.id,reduceMotion:reduceMotion)
        }
    }
}
