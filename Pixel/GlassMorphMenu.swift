import SwiftUI

enum PixelMorphAnchor: Equatable {
    case topLeading, topTrailing, bottomTrailing
    var alignment: Alignment {
        switch self {
        case .topLeading: return .topLeading
        case .topTrailing: return .topTrailing
        case .bottomTrailing: return .bottomTrailing
        }
    }
    var horizontal: CGFloat { self == .topLeading ? 1 : -1 }
    var vertical: CGFloat { self == .bottomTrailing ? -1 : 1 }
}

// Optional leading control for the group's combined QR + ellipsis capsule.
struct PixelMorphAccessory {
    var templateAsset: String? = nil
    let icon:AccountIcon
    let label:String
    let action:()->Void
}

// One persistent material surface. The button and menu are only the contents
// of that surface, not two overlapping glass views or a scaled rectangle.
struct PixelGlassMorphMenu<MenuContent: View>: View {
    @Binding var expanded: Bool
    var size: CGFloat = 44
    var menuWidth: CGFloat = 250
    var menuHeight: CGFloat = 142
    var anchor: PixelMorphAnchor = .topLeading
    var glyph: CGFloat = 24
    var label: String = "Mais opções"
    var accessory:PixelMorphAccessory?=nil
    var outlineTrigger=false
    var triggerColor:Color = pixelInk
    // Optional text trigger, used only on the approved Thried chat list.
    // Other pages retain the original ellipsis and dimensions.
    var triggerText:String?=nil
    var triggerWidth:CGFloat?=nil
    // Contact editor: the real close control owns the very same material.
    var triggerIcon:String?=nil
    var onTrigger:(()->Void)?=nil
    @ViewBuilder var content: () -> MenuContent
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        PixelGlassMorphSurface(
            progress: expanded ? 1 : 0,
            expanded: expanded, size: size, menuWidth: menuWidth,
            menuHeight: menuHeight, anchor: anchor, glyph: glyph,
            label: label, accessory:accessory, outlineTrigger:outlineTrigger,triggerColor:triggerColor,
            triggerText:triggerText,triggerWidth:triggerWidth,triggerIcon:triggerIcon,
            toggle:{if let onTrigger{onTrigger()}else{expanded.toggle()}},menuContent:content()
        )
        .animation(reduceMotion ? nil : .linear(duration: expanded ? 0.43 : 0.30), value: expanded)
    }
}

private struct PixelGlassMorphSurface<MenuContent: View>: View, Animatable {
    var progress: CGFloat
    var expanded: Bool
    var size: CGFloat
    var menuWidth: CGFloat
    var menuHeight: CGFloat
    var anchor: PixelMorphAnchor
    var glyph: CGFloat
    var label: String
    var accessory:PixelMorphAccessory?
    var outlineTrigger:Bool
    var triggerColor:Color
    var triggerText:String?
    var triggerWidth:CGFloat?
    var triggerIcon:String?
    var toggle: () -> Void
    var menuContent: MenuContent

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    private func clamp(_ value: CGFloat) -> CGFloat { min(1, max(0, value)) }
    var body: some View {
        let p = clamp(progress)
        // Reference: brief circular press enlargement, then rapid growth with
        // a rounded intermediate silhouette and a smaller final corner radius.
        let bump: CGFloat = p < 0.25 ? 9 * sin(p / 0.25 * .pi) : 0
        let t = clamp((p - 0.25) / 0.75)
        let morph = 1 - CGFloat(pow(Double(1 - t), 2.3))
        let collapsedWidth:CGFloat = accessory == nil ? max(size,triggerWidth ?? size) : 100
        let width = collapsedWidth + (menuWidth - collapsedWidth) * morph + bump
        let height = size + (menuHeight - size) * morph + bump
        let baseRadius = size / 2 + (30 - size / 2) * morph + bump / 2
        let radius = min(min(width, height) / 2, baseRadius + (min(width, height) / 2 - baseRadius) * sin(.pi * morph))
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let iconAlpha = 1 - clamp((p - 0.22) / 0.20)
        let menuAlpha = clamp((p - 0.43) / 0.39)
        let inward = sin(.pi * morph)
        let dx = anchor.horizontal * (4 * morph + inward * 7 - bump / 2)
        let dy = anchor.vertical * (inward * 15 - bump / 2)

        ZStack(alignment: anchor.alignment) {
            Color.clear
            menuContent
                .frame(width: menuWidth, height: menuHeight, alignment: .center)
                .blur(radius: (1 - menuAlpha) * 5)
                .opacity(menuAlpha)
                .allowsHitTesting(expanded && p > 0.94)
                .accessibilityHidden(!expanded)
            HStack(spacing:0){
                if let accessory{
                    Button(action:accessory.action){
                        Group {
                            if let asset = accessory.templateAsset {
                                Image(asset).renderingMode(.template).foregroundStyle(pixelInk).accessibilityHidden(true)
                            } else {
                                AccountGlyph(icon:accessory.icon,size:glyph)
                            }
                        }
                            .frame(width:(collapsedWidth+bump)/2,height:size+bump)
                            .contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityLabel(accessory.label)
                }
                Button(action:toggle){
                    Group{
                        if let triggerText,accessory == nil{
                            Text(triggerText).font(.body.weight(.medium)).foregroundStyle(triggerColor)
                                .lineLimit(1).minimumScaleFactor(0.75).padding(.horizontal,8)
                        }else if let triggerIcon{
                            PixelControlGlyph(name:triggerIcon,size:glyph,color:triggerColor)
                        }else if outlineTrigger{
                            Image(systemName:"ellipsis.circle").font(.system(size:glyph,weight:.regular)).foregroundStyle(triggerColor)
                        }else{
                            PixelControlGlyph(name:"ellipsis",size:glyph,color:triggerColor)
                        }
                    }.frame(width:accessory == nil ? collapsedWidth+bump : (collapsedWidth+bump)/2,
                               height:size+bump)
                        .contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityLabel(label)
            }
            .opacity(iconAlpha)
            .allowsHitTesting(!expanded && p < 0.15)
            .accessibilityHidden(expanded)
        }
        .frame(width: width, height: height, alignment: anchor.alignment)
        .clipShape(shape)
        .modifier(PixelMorphGlassSurfaceStyle(shape:shape,progress:p,outlineTrigger:outlineTrigger))
        .contentShape(shape)
        .offset(x: dx, y: dy)
    }
}


// For status viewers, retain the original outlined icon when closed and
// reveal the same glass material only as that icon begins to morph.
private struct PixelMorphGlassSurfaceStyle:ViewModifier{
    let shape:RoundedRectangle
    let progress:CGFloat
    let outlineTrigger:Bool
    @ViewBuilder func body(content:Content)->some View{
        if outlineTrigger{
            content.background{
                Color.clear.pixelGlass(shape,interactive:true)
                    .opacity(min(1,max(0,progress/0.22)))
            }
        }else{content.pixelGlass(shape,interactive:true)}
    }
}

// Header pages reserve a 44pt slot and draw the single morphing surface in an
// overlay, aligned with that slot. No independent popover or second glass.
private struct PixelAccountMorphAnchorKey:PreferenceKey{
    static var defaultValue:Anchor<CGRect>?{nil}
    static func reduce(value:inout Anchor<CGRect>?,nextValue:()->Anchor<CGRect>?){
        value=nextValue() ?? value
    }
}
struct PixelMorphMenuPlaceholder:View{
    var body:some View{
        Color.clear.frame(width:44,height:44)
            .anchorPreference(key:PixelAccountMorphAnchorKey.self,value:.bounds){$0}
            .accessibilityHidden(true)
    }
}
struct PixelMorphMenuRow:View{
    let title:String
    var icon:String="arrow.counterclockwise"
    var destructive=false
    let action:()->Void
    var body:some View{
        Button(action:action){
            HStack(spacing:13){
                Image(systemName:icon).font(.system(size:19,weight:.medium)).frame(width:27)
                Text(title).font(.system(size:16)).multilineTextAlignment(.leading)
                Spacer(minLength:0)
            }.foregroundStyle(destructive ? .red:pixelInk)
                .padding(.horizontal,18).padding(.vertical,10)
                .frame(minHeight:51).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
}
private struct PixelAccountMorphOverlay<MenuContent:View>:ViewModifier{
    @Binding var expanded:Bool
    let menuHeight:CGFloat
    let menuVerticalPadding:CGFloat
    @ViewBuilder var menuContent:()->MenuContent
    func body(content:Content)->some View{
        content.overlayPreferenceValue(PixelAccountMorphAnchorKey.self){anchor in
            GeometryReader{geo in
                if let anchor{
                    // Resolve the actual header slot rather than assuming the
                    // overlay starts at the same safe-area origin as the header.
                    let rect=geo[anchor]
                    let trailing=max(0,geo.size.width-rect.maxX)
                    let top=max(0,rect.minY)
                    let availableWidth=max(44,rect.maxX-16)
                    let availableHeight=max(44,geo.size.height-top-16)
                    ZStack(alignment:.topTrailing){
                        if expanded{
                            Color.black.opacity(0.002).ignoresSafeArea()
                                .contentShape(Rectangle())
                                .onTapGesture{expanded=false}
                                .accessibilityHidden(true).zIndex(1)
                        }
                        PixelGlassMorphMenu(expanded:$expanded,
                            size:44,menuWidth:min(260,availableWidth),
                            menuHeight:min(menuHeight,availableHeight),
                            anchor:.topTrailing,glyph:24){
                            ScrollView{
                                VStack(spacing:0){menuContent()}.padding(.vertical,menuVerticalPadding)
                            }.scrollIndicators(.hidden)
                        }
                        .padding(.top,top).padding(.trailing,trailing)
                        .frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.topTrailing)
                        .accessibilityAction(.escape){expanded=false}
                        .zIndex(2)
                    }.frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.topTrailing)
                }
            }
        }.onDisappear{expanded=false}
    }
}
extension View{
    func pixelAccountMorphMenu<MenuContent:View>(expanded:Binding<Bool>,menuHeight:CGFloat=76,
        @ViewBuilder content:@escaping()->MenuContent)->some View{
        modifier(PixelAccountMorphOverlay(expanded:expanded,menuHeight:menuHeight,menuVerticalPadding:7,menuContent:content))
    }
}

extension View {
    // Reset menus have one action. Retain the original 260pt width and
    // 51pt minimum tap target; remove only surplus vertical space.
    func pixelAccountResetMenu<MenuContent: View>(expanded: Binding<Bool>, multiline: Bool = false,
        @ViewBuilder content: @escaping () -> MenuContent) -> some View {
        modifier(PixelAccountMorphOverlay(expanded: expanded, menuHeight: multiline ? 70 : 58,
                                        menuVerticalPadding: 3, menuContent: content))
    }
}
