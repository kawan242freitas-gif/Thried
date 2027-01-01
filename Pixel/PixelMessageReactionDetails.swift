import SwiftUI

// Visible badge dimensions measured on the supplied 1179px / 393pt reference.
// The host adds a larger transparent hit target without changing the capsule.
struct PixelMessageReactionBadge:View{
    let emoji:String
    var scale:CGFloat=1
    var body:some View{
        Text(emoji)
            .font(.system(size:18.5*scale))
            .lineLimit(1)
            .minimumScaleFactor(0.65)
            .frame(width:36*scale,height:26.5*scale)
            .background(pixelAdaptiveColor(dark:0x222625,light:0xFFFFFF),in:Capsule())
            .overlay{Capsule().strokeBorder(pixelAdaptiveColor(dark:0x111313,light:0xD0D4D2),lineWidth:1.1*scale)}
            .accessibilityHidden(true)
    }
}

/// A conversation has only the current profile's real local reaction.
/// Keep the last chosen symbol available when the user removes it so the
/// zero-count state can be inspected or the reaction explicitly restored.
struct PixelMessageReactionDetails:View{
    let reaction:String?
    let previous:String
    let initials:String
    let profilePhoto:Data?
    let avatarIndex:Int
    let onOpenPicker:()->Void
    let onRemove:()->Void
    let onRestore:()->Void
    let onClose:()->Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var dragHeight:CGFloat=0

    private var displayed:String{reaction ?? previous}
    private var count:Int{reaction == nil ? 0:1}
    private var neutral:Color{pixelAdaptiveColor(dark:0x222625,light:0xECEEED)}

    var body:some View{
        GeometryReader{geo in
            let height=min(max(100,geo.size.height-12),376)
            VStack(spacing:0){
                Spacer(minLength:0)
                panel
                    .frame(height:height,alignment:.top)
                    .padding(.bottom,geo.safeAreaInsets.bottom)
                    .frame(maxWidth:.infinity)
                    .background{
                        UnevenRoundedRectangle(topLeadingRadius:36,topTrailingRadius:36)
                            .fill(accountSheetBackground).onTapGesture{}
                    }
                    .offset(y:dragHeight)
                    .accessibilityElement(children:.contain)
                    .accessibilityAction(.escape, onClose)
            }
            .frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.bottom)
            .ignoresSafeArea(.container,edges:[.top,.bottom])
        }
    }

    private var panel:some View{
        VStack(alignment:.leading,spacing:0){
            Capsule().fill(pixelInk.opacity(0.43)).frame(width:40,height:5)
                .frame(maxWidth:.infinity).padding(.top,5).padding(.bottom,11)
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance:8)
                    .onChanged{value in dragHeight=max(0,value.translation.height)}
                    .onEnded{value in
                        if value.translation.height>40 || value.predictedEndTranslation.height>95{onClose()}
                        else{withAnimation(reduceMotion ? nil:.snappy(duration:0.22)){dragHeight=0}}
                    })
                .accessibilityLabel("Fechar painel de reações")
                .accessibilityAction(.escape,onClose)
            Text("\(count) reação")
                .font(.system(size:17,weight:.semibold))
                .foregroundStyle(pixelInk)
                .padding(.horizontal,16)
                .accessibilityAddTraits(.isHeader)
            HStack(spacing:19){
                Button(action:onOpenPicker){
                    ZStack(alignment:.topTrailing){
                        Image(systemName:"face.smiling").font(.system(size:21,weight:.medium))
                        Image(systemName:"plus").font(.system(size:10,weight:.semibold))
                            .padding(1).background(neutral,in:Circle()).offset(x:3,y:-1)
                    }.foregroundStyle(pixelMuted)
                        .frame(width:76,height:34)
                        .background(neutral,in:Capsule())
                        .overlay{Capsule().strokeBorder(pixelInk.opacity(0.13),lineWidth:1)}
                        .frame(minHeight:44)
                        .contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityLabel("Escolher outra reação")
                Button{
                    if reaction==nil{onRestore()}
                }label:{
                    HStack(spacing:5){
                        Text(displayed).font(.system(size:20))
                        Text(String(count)).font(.system(size:15,weight:.semibold))
                            .foregroundStyle(count>0 ? pixelSelectionInk:pixelMuted)
                    }
                    .frame(width:76,height:34)
                    .background(count>0 ? pixelSelectionSurface:neutral,in:Capsule())
                    .overlay{Capsule().strokeBorder(pixelInk.opacity(0.09),lineWidth:1)}
                    .frame(minHeight:44).contentShape(Rectangle())
                }.buttonStyle(.plain)
                    .accessibilityLabel(count>0 ? "Filtro \(displayed), uma reação":"Restaurar reação \(displayed)")
                    .accessibilityAddTraits(count>0 ? .isSelected:[])
                Spacer(minLength:0)
            }.padding(.horizontal,16).padding(.top,7).padding(.bottom,11)
            if let reaction{
                Button(action:onRemove){
                    HStack(spacing:16){
                        Avatar(initials:initials,color:max(0,avatarIndex)%5,size:40,photoJPEG:profilePhoto)
                        VStack(alignment:.leading,spacing:2){
                            Text("Você").font(.system(size:17)).foregroundStyle(pixelInk)
                            Text("Toque para remover").font(.system(size:15)).foregroundStyle(pixelMuted)
                        }
                        Spacer(minLength:4)
                        Text(reaction).font(.system(size:25))
                    }.frame(minHeight:52).contentShape(Rectangle())
                }.buttonStyle(.plain)
                    .padding(.horizontal,16)
                    .accessibilityLabel("Você, \(reaction)")
                    .accessibilityHint("Toque para remover sua reação")
                    .transition(.opacity.combined(with:.offset(y:-5)))
            }
            Spacer(minLength:0)
        }
        .animation(reduceMotion ? nil:.easeInOut(duration:0.22),value:count)
    }
}
