import SwiftUI

/// A foreground-only banner. Two independently animated layers reproduce the
/// reference: the blurred shell appears first, then avatar and text descend.
struct PixelIncomingMessageBanner:View {
    let event:PixelIncomingMessageEvent
    let title:String
    let preview:String
    let initials:String
    let color:Int
    var photoJPEG:Data?
    let onOpen:()->Void
    let onDismiss:()->Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme
    @ScaledMetric(relativeTo:.subheadline) private var avatarSize:CGFloat=44
    @State private var surfaceVisible=false
    @State private var contentsVisible=false
    @State private var swipeOffset:CGFloat=0
    @State private var closing=false
    private let shape=RoundedRectangle(cornerRadius:22,style:.continuous)

    var body:some View {
        ZStack(alignment:.bottom) {
            HStack(spacing:12){
                Avatar(initials:initials,color:color,size:avatarSize,photoJPEG:photoJPEG)
                VStack(alignment:.leading,spacing:4){
                    Text(title).font(.subheadline.weight(.semibold)).lineLimit(1)
                    Text(preview).font(.subheadline).lineLimit(2)
                }.frame(maxWidth:.infinity,alignment:.leading)
                Spacer(minLength:0)
            }.foregroundStyle(pixelInk)
                .padding(.horizontal,14).padding(.top,10).padding(.bottom,19)
                .frame(maxWidth:.infinity,minHeight:72,alignment:.leading)
                .opacity(contentsVisible ? 1:0)
                .offset(y:contentsVisible || reduceMotion ? 0:-94)
                .clipped()
            Capsule().fill(pixelInk.opacity(0.27)).frame(width:38,height:3)
                .padding(.bottom,7).accessibilityHidden(true)
        }
        .background{
            // Native Liquid Glass on supported iOS, live material fallback.
            shape.fill(scheme == .dark ? Color.black.opacity(0.25):Color.white.opacity(0.22))
                .pixelGlass(shape,tint:scheme == .dark ? .black.opacity(0.22):.white.opacity(0.14),interactive:true)
                .overlay{shape.strokeBorder(pixelInk.opacity(0.12),lineWidth:0.7)}
                .accessibilityHidden(true)
        }
        .contentShape(shape)
        .opacity(surfaceVisible ? 1:0)
        .offset(y:(surfaceVisible || reduceMotion ? 0:-18)+swipeOffset)
        .onTapGesture{guard !closing,contentsVisible else{return};onOpen()}
        .gesture(DragGesture(minimumDistance:8).onChanged{value in
            guard !closing,!reduceMotion else{return}
            swipeOffset=min(0,value.translation.height)
        }.onEnded{value in
            if value.translation.height < -24 || value.predictedEndTranslation.height < -55{startDismissal()}
            else{withAnimation(reduceMotion ? nil:.easeOut(duration:0.15)){swipeOffset=0}}
        })
        .accessibilityElement(children:.ignore)
        .accessibilityLabel("Nova mensagem de "+title)
        .accessibilityValue(preview)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction{onOpen()}
        .accessibilityAction(named:Text("Dispensar notificação")){startDismissal()}
        .task(id:event.id){
            guard !Task.isCancelled else{return}
            if reduceMotion{
                surfaceVisible=true;contentsVisible=true
            }else{
                // Give the initially hidden layer one render cycle before
                // changing its position and opacity.
                do{try await Task.sleep(for:.milliseconds(16))}catch{return}
                guard !Task.isCancelled,!closing else{return}
                withAnimation(.easeOut(duration:PixelIncomingMessageMotion.surfaceDuration)){surfaceVisible=true}
                do{try await Task.sleep(for:.seconds(PixelIncomingMessageMotion.contentsDelay))}catch{return}
                guard !Task.isCancelled,!closing else{return}
                withAnimation(.spring(response:PixelIncomingMessageMotion.contentsResponse,dampingFraction:PixelIncomingMessageMotion.contentsDamping)){contentsVisible=true}
            }
            do{try await Task.sleep(for:.seconds(PixelIncomingMessageMotion.bannerLifetime))}catch{return}
            guard !Task.isCancelled else{return}
            startDismissal()
        }
    }
    private func startDismissal(){
        guard !closing else{return}
        closing=true
        if reduceMotion{onDismiss();return}
        withAnimation(.easeIn(duration:PixelIncomingMessageMotion.dismissalDuration)){
            contentsVisible=false;surfaceVisible=false;swipeOffset = -84
        }
        // The root checks the event ID, so a newer notification can't be
        // accidentally removed by this one's delayed completion.
        DispatchQueue.main.asyncAfter(deadline:.now()+PixelIncomingMessageMotion.dismissalDuration){
            onDismiss()
        }
    }
}
