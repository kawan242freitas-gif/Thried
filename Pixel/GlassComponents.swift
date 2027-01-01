import SwiftUI
import Foundation
import UIKit

// Adaptive colors preserve every original dark value while supplying a
// light counterpart. UIColor resolves the palette in the current view trait,
// including native sheets, navigation bars and system appearance changes.
func pixelAdaptiveColor(dark: UInt32, light: UInt32) -> Color {
    func uiColor(_ hex: UInt32) -> UIColor {
        UIColor(red: CGFloat((hex >> 16) & 255) / 255,
                green: CGFloat((hex >> 8) & 255) / 255,
                blue: CGFloat(hex & 255) / 255, alpha: 1)
    }
    let darkColor = uiColor(dark)
    let lightColor = uiColor(light)
    return Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark ? darkColor : lightColor
    })
}
func pixelSurface(_ dark: Double) -> Color {
    let light = max(0.76, min(0.99, 1.06 - dark))
    let darkColor = UIColor(white: CGFloat(dark), alpha: 1)
    let lightColor = UIColor(white: CGFloat(light), alpha: 1)
    return Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? darkColor : lightColor })
}
let pixelBackground = pixelAdaptiveColor(dark: 0x0A0A0A, light: 0xF5F5F5)
let pixelMuted = pixelAdaptiveColor(dark: 0x999999, light: 0x606060)
let pixelInk = pixelAdaptiveColor(dark: 0xFFFFFF, light: 0x171717)
// Ink for accent-filled primary actions: keep original dark appearance,
// while contrasting against the darker accessible accent in light mode.
let pixelAccentButtonInk = pixelAdaptiveColor(dark: 0x000000, light: 0xFFFFFF)
let pixelDefaultAccent = 0x1FC25C
let pixelSelectionSurface = pixelAdaptiveColor(dark: 0x0D3026, light: 0xD9F1E6)
let pixelSelectionInk = pixelAdaptiveColor(dark: 0xD1FAD1, light: 0x165B40)

enum PixelAppAppearanceMode: String, CaseIterable, Identifiable {
    case light, dark, system
    static let storageKey = "pixel.theme.appearance"
    var id: String { rawValue }
    var title: String {
        switch self {
        case .light: return "Claro"
        case .dark: return "Escuro"
        case .system: return "Sistema"
        }
    }
    var symbol: String {
        switch self {
        case .light: return "sun.max"
        case .dark: return "moon"
        case .system: return "circle.lefthalf.filled"
        }
    }
    var scheme: ColorScheme? {
        switch self {
        case .light: return .light
        case .dark: return .dark
        case .system: return nil
        }
    }
}

// Preserve the selected hue, adapting its luminance for visible controls.
func pixelAccessibleAccent(_ hex:Int) -> Color {
    let rgb=[Double((hex>>16)&255)/255,Double((hex>>8)&255)/255,Double(hex&255)/255]
    func luma(_ c:[Double])->Double {
        let linear=c.map{$0<=0.04045 ? $0/12.92:pow(($0+0.055)/1.055,2.4)}
        return linear[0]*0.2126+linear[1]*0.7152+linear[2]*0.0722
    }
    func shade(_ value:[Double]) -> UIColor {
        UIColor(red:CGFloat(value[0]),green:CGFloat(value[1]),blue:CGFloat(value[2]),alpha:1)
    }
    var dark=rgb.map{$0*0.5+0.5}
    for step in 0...20 {
        let blend=Double(step)/40
        let value=rgb.map{$0+(1-$0)*blend}
        if (luma(value)+0.05)/(luma([0.09,0.09,0.09])+0.05)>=4.5 { dark=value;break }
    }
    // Keep text/icons visible on white while retaining sufficient contrast
    // for the existing black labels on accent-filled buttons.
    var low=0.0,high=1.0
    let lighten=luma(rgb)<0.18
    for _ in 0..<24 {
        let mid=(low+high)/2
        let value=rgb.map{lighten ? $0+(1-$0)*mid:$0*(1-mid)}
        if (luma(value)<0.18)==lighten { low=mid } else { high=mid }
    }
    let blend=(low+high)/2
    let light=rgb.map{lighten ? $0+(1-$0)*blend:$0*(1-blend)}
    let darkAccent=shade(dark),lightAccent=shade(light)
    return Color(uiColor:UIColor{ $0.userInterfaceStyle == .dark ? darkAccent:lightAccent })
}
var pixelGreen: Color {
    pixelAccessibleAccent(UserDefaults.standard.object(forKey: "pixel.theme.appColor") as? Int ?? pixelDefaultAccent)
}
private struct PixelAccentKey: EnvironmentKey {
    static let defaultValue = Color(red: 0.12, green: 0.76, blue: 0.36)
}
extension EnvironmentValues {
    var pixelAccent: Color {
        get { self[PixelAccentKey.self] }
        set { self[PixelAccentKey.self] = newValue }
    }
}
let pixelCard = pixelAdaptiveColor(dark: 0x171717, light: 0xFFFFFF)
let pixelDivider = pixelAdaptiveColor(dark: 0x292929, light: 0xE3E3E3)

struct PixelGlass<S: Shape>: ViewModifier {
    let shape: S
    var tint: Color? = nil
    var interactive = false
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.glassEffect(.regular.tint(tint).interactive(interactive), in: shape)
        } else {
            content.background(.ultraThinMaterial,in:shape).overlay { shape.strokeBorderCompat(pixelInk.opacity(0.12)) }
        }
    }
}
private extension Shape { func strokeBorderCompat(_ color: Color) -> some View { stroke(color, lineWidth: 0.7) } }
extension View {
    func pixelGlass<S: Shape>(_ shape: S, tint: Color? = nil, interactive: Bool = false) -> some View { modifier(PixelGlass(shape: shape,tint:tint,interactive:interactive)) }
}
struct PixelRoundButton: View {
    let icon: String; var size: CGFloat = 44; var glyph: CGFloat = 23; var color: Color = pixelInk; var tint: Color? = nil
    let label: String; let action: () -> Void
    private var glyphColor:Color{
        // A tinted pink add button uses a white plus in both appearances.
        // Neutral composer add buttons retain the current adaptive ink.
        guard icon=="plus",let tint else{return color}
        var hue:CGFloat=0,saturation:CGFloat=0,brightness:CGFloat=0,alpha:CGFloat=0
        if UIColor(tint).getHue(&hue,saturation:&saturation,brightness:&brightness,alpha:&alpha),
           hue>=0.86,saturation>=0.20,brightness>=0.30{return .white}
        return color
    }
    var body: some View {
        Button(action: action) { PixelControlGlyph(name:icon,size:glyph,color:glyphColor).frame(width:size,height:size).pixelGlass(Circle(),tint:tint,interactive:true).frame(minWidth:44,minHeight:44).contentShape(Rectangle()) }
            .buttonStyle(.plain).accessibilityLabel(label)
    }
}
// Shared shape vocabulary for frequent controls, preserving the same drawing
// in toolbar, glass menu and search. Unmapped system affordances remain native.
struct PixelControlGlyph: View {
    let name:String
    var size:CGFloat=24
    var color:Color = pixelInk
    var body:some View {
        if let glyph = mapped { AccountGlyph(icon:glyph,color:color,size:size) }
        else if ["camera.fill","camera","video","video.fill","phone","phone.fill","archivebox","bell.slash","bell.slash.fill","calendar.badge.magnifyingglass"].contains(name) {
            Canvas { ctx,bounds in
                var g=ctx;g.scaleBy(x:bounds.width/24,y:bounds.height/24)
                let style=StrokeStyle(lineWidth:1.8,lineCap:.round,lineJoin:.round)
                func stroke(_ p:Path){g.stroke(p,with:.color(color),style:style)}
                func rounded(_ x:CGFloat,_ y:CGFloat,_ w:CGFloat,_ h:CGFloat,_ r:CGFloat){stroke(Path(roundedRect:CGRect(x:x,y:y,width:w,height:h),cornerRadius:r))}
                func poly(_ points:[CGPoint],closed:Bool=false){guard let start=points.first else{return};var p=Path();p.move(to:start);for point in points.dropFirst(){p.addLine(to:point)};if closed{p.closeSubpath()};stroke(p)}
                switch name {
                case "camera","camera.fill":
                    var p=Path();p.move(to:CGPoint(x:3,y:5));p.addLine(to:CGPoint(x:7,y:5));p.addLine(to:CGPoint(x:9,y:2.5));p.addLine(to:CGPoint(x:15,y:2.5));p.addLine(to:CGPoint(x:17,y:5));p.addLine(to:CGPoint(x:21,y:5));p.addQuadCurve(to:CGPoint(x:23,y:7),control:CGPoint(x:23,y:5));p.addLine(to:CGPoint(x:23,y:19));p.addQuadCurve(to:CGPoint(x:21,y:21),control:CGPoint(x:23,y:21));p.addLine(to:CGPoint(x:3,y:21));p.addQuadCurve(to:CGPoint(x:1,y:19),control:CGPoint(x:1,y:21));p.addLine(to:CGPoint(x:1,y:7));p.addQuadCurve(to:CGPoint(x:3,y:5),control:CGPoint(x:1,y:5));p.closeSubpath();stroke(p);stroke(Path(ellipseIn:CGRect(x:7.5,y:8.5,width:9,height:9)))
                case "video","video.fill":rounded(1.5,5,14,14,3);poly([CGPoint(x:15.5,y:10),CGPoint(x:22,y:6),CGPoint(x:22,y:18),CGPoint(x:15.5,y:14)])
                case "phone","phone.fill":
                    var p=Path();p.move(to:CGPoint(x:5,y:2));p.addQuadCurve(to:CGPoint(x:3,y:9),control:CGPoint(x:0,y:5));p.addQuadCurve(to:CGPoint(x:15,y:21),control:CGPoint(x:7,y:19));p.addQuadCurve(to:CGPoint(x:22,y:19),control:CGPoint(x:21,y:24));p.addLine(to:CGPoint(x:18,y:15));p.addQuadCurve(to:CGPoint(x:14,y:16),control:CGPoint(x:17,y:14));p.addQuadCurve(to:CGPoint(x:8,y:10),control:CGPoint(x:10,y:14));p.addQuadCurve(to:CGPoint(x:9,y:6),control:CGPoint(x:10,y:8));p.addLine(to:CGPoint(x:5,y:2));stroke(p)
                case "archivebox":rounded(2,3,20,5,1);rounded(4,8,16,13,1.5);poly([CGPoint(x:9,y:12),CGPoint(x:15,y:12)])
                case "calendar.badge.magnifyingglass":
                    // Custom calendar/search mark, rather than relying on an
                    // SF Symbol name that renders blank on the installed OS.
                    // Open lower-right calendar edge leaves a clean gap for
                    // the magnifier, mirroring the supplied reference.
                    var calendar=Path()
                    calendar.move(to:CGPoint(x:13.1,y:19.8))
                    calendar.addLine(to:CGPoint(x:3.3,y:19.8))
                    calendar.addQuadCurve(to:CGPoint(x:1.6,y:18.1),control:CGPoint(x:1.6,y:19.8))
                    calendar.addLine(to:CGPoint(x:1.6,y:4.9))
                    calendar.addQuadCurve(to:CGPoint(x:3.3,y:3.2),control:CGPoint(x:1.6,y:3.2))
                    calendar.addLine(to:CGPoint(x:18.7,y:3.2))
                    calendar.addQuadCurve(to:CGPoint(x:20.4,y:4.9),control:CGPoint(x:20.4,y:3.2))
                    calendar.addLine(to:CGPoint(x:20.4,y:11.3))
                    stroke(calendar)
                    g.fill(Path(roundedRect:CGRect(x:1.6,y:3.2,width:18.8,height:4.1),cornerRadius:1.4),with:.color(color))
                    poly([CGPoint(x:6.8,y:0.9),CGPoint(x:6.8,y:4.0)])
                    poly([CGPoint(x:15.1,y:0.9),CGPoint(x:15.1,y:4.0)])
                    stroke(Path(ellipseIn:CGRect(x:14.0,y:13.1,width:7.6,height:7.6)))
                    poly([CGPoint(x:20.5,y:19.6),CGPoint(x:23.1,y:22.8)])
                default:
                    var p=Path();p.move(to:CGPoint(x:3,y:18));p.addQuadCurve(to:CGPoint(x:5,y:12),control:CGPoint(x:5,y:16));p.addQuadCurve(to:CGPoint(x:12,y:3),control:CGPoint(x:4,y:5));p.addQuadCurve(to:CGPoint(x:19,y:12),control:CGPoint(x:20,y:5));p.addQuadCurve(to:CGPoint(x:21,y:18),control:CGPoint(x:19,y:16));p.closeSubpath();stroke(p);stroke(Path(ellipseIn:CGRect(x:10,y:18,width:4,height:4)));poly([CGPoint(x:2,y:2),CGPoint(x:22,y:22)])
                }
            }.frame(width:size,height:size).accessibilityHidden(true)
        } else { Image(systemName:name).font(.system(size:size,weight:.medium)).foregroundStyle(color).accessibilityHidden(true) }
    }
    private var mapped:AccountIcon? {
        switch name {
        case "ellipsis":return .ellipsis
        case "chevron.left":return .back
        case "chevron.right":return .chevron
        case "xmark":return .close
        case "checkmark":return .check
        case "plus":return .plus
        case "magnifyingglass":return .search
        case "trash":return .trash
        case "bell":return .bell
        case "clock":return .clock
        case "lock":return .lock
        case "heart.fill":return .heart
        case "bubble.left":return .chat
        default:return nil
        }
    }
}
struct PixelDoubleCheck: Shape {
    func path(in rect: CGRect) -> Path {
        let sx=rect.width/18, sy=rect.height/14
        var p=Path(); p.move(to:CGPoint(x:1*sx,y:7*sy));p.addLine(to:CGPoint(x:5*sx,y:11*sy));p.addLine(to:CGPoint(x:14*sx,y:1*sy));p.move(to:CGPoint(x:8*sx,y:11*sy));p.addLine(to:CGPoint(x:17*sx,y:1*sy));return p
    }
}
struct PixelFlower: View {
    var body: some View { ZStack { ForEach(0..<8,id:\.self) { i in Capsule().fill(LinearGradient(colors:[Color(red:0.84,green:0.28,blue:0.99),Color(red:0.35,green:0.20,blue:0.97)],startPoint:.top,endPoint:.bottom)).frame(width:7,height:10).offset(y:-10).rotationEffect(.degrees(Double(i)*45)) } }.frame(width:32,height:32) }
}
struct PixelOffsetKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat,nextValue: () -> CGFloat) { value=nextValue() }
}
struct PixelHeaderSnap: ScrollTargetBehavior {
    func updateTarget(_ target: inout ScrollTarget, context: TargetContext) {
        guard context.axes.contains(.vertical) else { return }
        // Use the starting position, not just the nearest resting point. A deliberate
        // 10pt drag must advance one stage rather than spring back to the same state.
        let maximum = max(0, context.contentSize.height - context.containerSize.height)
        let y = target.rect.minY
        target.rect.origin.y = CGFloat(pixel_header_snap(Double(context.originalTarget.rect.minY), Double(y), Double(maximum)))
    }
}
// The title and the top edge of the search capsule stay stationary during
// the first stage of scrolling. The capsule itself loses height from its
// bottom edge; its glyphs fade before the available height becomes too small.
// Keep the underlying 54pt slot stable: resizing that slot in response to the
// measured scroll offset would feed back into the scroll view's geometry.
struct PixelSearchCollapseGeometry {
    static let height:CGFloat=44
    static let travel:CGFloat=54
    let offset:CGFloat
    private var distance:CGFloat{offset.isFinite ? max(0,offset):0}
    var lift:CGFloat{min(distance,Self.travel)}
    var visibleHeight:CGFloat{max(0,Self.height-distance)}
    var labelOpacity:Double{Double(min(1,max(0,(visibleHeight-19)/19)))}
    var interactive:Bool{visibleHeight>=30}
}
// Only the search travel is snapped. Long list scrolling keeps the
// system's normal target and deceleration, including the compact title.
enum PixelSearchSnapRule{
    static func target(start:CGFloat,proposed:CGFloat,maximum:CGFloat)->CGFloat{
        let travel=PixelSearchCollapseGeometry.travel
        guard proposed.isFinite,start.isFinite,maximum.isFinite,
              proposed>0,proposed<travel else{return proposed}
        guard maximum>=travel else{return 0}
        // Upward: any deliberate movement from the expanded state tucks
        // the capsule away. Downward: open as soon as its label is visible.
        if proposed-start>4{return travel}
        if start<=1,proposed<=4{return 0}
        let search=PixelSearchCollapseGeometry(offset:proposed)
        return search.labelOpacity>0 ? 0:travel
    }
}

struct PixelSearchSnapTarget:ScrollTargetBehavior{
    var enabled:Bool
    func updateTarget(_ target:inout ScrollTarget,context:TargetContext){
        guard enabled,context.axes.contains(.vertical) else{return}
        let maximum=max(0,context.contentSize.height-context.containerSize.height)
        target.rect.origin.y=PixelSearchSnapRule.target(
            start:context.originalTarget.rect.minY,proposed:target.rect.minY,maximum:maximum)
    }
}

/// Native release snap plus a single idle-phase fallback for a very slow
/// drag that stops without decelerating. Do not run while a finger is down,
/// while another programmatic scroll is animating, or outside search travel.
struct PixelSearchSnapScroll:ViewModifier{
    var enabled=true
    @ViewBuilder func body(content:Content)->some View{
        if #available(iOS 18.0,*){
            content.scrollTargetBehavior(PixelSearchSnapTarget(enabled:enabled))
                .modifier(PixelSearchIdleSnap(enabled:enabled))
        }else{
            content.scrollTargetBehavior(PixelSearchSnapTarget(enabled:enabled))
        }
    }
}
@available(iOS 18.0,*)
private struct PixelSearchIdleSnap:ViewModifier{
    let enabled:Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var position=ScrollPosition(idType:Never.self)
    @State private var gestureStart:CGFloat?
    func body(content:Content)->some View{
        content.scrollPosition($position)
            .onScrollPhaseChange{_,phase,context in
                let geometry=context.geometry
                let y=max(0,geometry.contentOffset.y+geometry.contentInsets.top)
                if phase == .tracking{
                    gestureStart=y
                }else if phase == .interacting{
                    if gestureStart==nil{gestureStart=y}
                }else if phase == .idle{
                    guard let start=gestureStart else{return}
                    gestureStart=nil
                    guard enabled,y>0.5,y<PixelSearchCollapseGeometry.travel-0.5 else{return}
                    let maximum=max(0,geometry.contentSize.height-geometry.containerSize.height+geometry.contentInsets.top+geometry.contentInsets.bottom)
                    let destination=PixelSearchSnapRule.target(start:start,proposed:y,maximum:maximum)
                    guard abs(y-destination)>0.5 else{return}
                    withAnimation(reduceMotion ? nil:.snappy(duration:0.25)){
                        if destination==0{position.scrollTo(edge:.top)}
                        else{position.scrollTo(y:destination)}
                    }
                }
            }
            .onChange(of:enabled){_,active in if !active{gestureStart=nil}}
    }
}

struct PixelCollapsingSearchBar<Label:View>:View{
    let offset:CGFloat
    @ViewBuilder var label:()->Label
    var body:some View{
        let geometry=PixelSearchCollapseGeometry(offset:offset)
        label()
            .frame(height:PixelSearchCollapseGeometry.height)
            .opacity(geometry.labelOpacity)
            // Center the label inside the shrinking capsule; keep glyphs
            // legible at the start and reappearance of the transition.
            .frame(height:geometry.visibleHeight,alignment:.center)
            .clipped()
            .background(pixelSurface(0.135),in:Capsule())
            .clipShape(Capsule())
            .opacity(geometry.visibleHeight>0 ? 1:0)
            .contentShape(Capsule())
            .allowsHitTesting(geometry.interactive)
            .accessibilityHidden(!geometry.interactive)
            .frame(height:PixelSearchCollapseGeometry.travel,alignment:.top)
            .offset(y:geometry.lift)
    }
}
struct PixelSearchField: View {
    @Binding var text: String; var placeholder: String; var glass=false
    // Only the large-title scroll screens opt in; ordinary search fields in
    // sheets or detail pages keep their original, fixed 44pt layout.
    var scrollOffset:CGFloat?=nil
    private var entry: some View { HStack(spacing:10){ PixelControlGlyph(name:"magnifyingglass",size:18,color:pixelMuted);TextField(placeholder,text:$text).font(.body).autocorrectionDisabled().foregroundStyle(pixelInk);if !text.isEmpty {Button{ text="" }label:{Image(systemName:"xmark.circle.fill").foregroundStyle(pixelMuted).frame(width:44,height:44).contentShape(Rectangle())}.buttonStyle(.plain).accessibilityLabel("Limpar pesquisa")} }.padding(.leading,14).padding(.trailing,text.isEmpty ? 14:0).frame(minHeight:44) }
    var body: some View {
        if let scrollOffset {
            PixelCollapsingSearchBar(offset:scrollOffset){entry}
        }else if glass { entry.pixelGlass(Capsule()) } else { entry.background(pixelSurface(0.135),in:Capsule()) }
    }
}
