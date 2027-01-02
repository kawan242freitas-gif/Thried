import SwiftUI
import UIKit
import PhotosUI

// Measurements from the 393pt reference: 16pt margins, 51pt rows,
// 25pt group corners, 35pt inter-group spacing and 120pt portrait.
let accountSheetCard = pixelAdaptiveColor(dark: 0x212625, light: 0xECEFEC)
let accountSheetBackground = pixelAdaptiveColor(dark: 0x171717, light: 0xF7F7F7)

enum AccountIcon: String {
    case ellipsis, document, trash, bell, clock, folder, cloud, exit, envelope, search, qr, pencil, diamond, lists, broadcast, calendar, star, laptop, money, key, lock, chat, palette, notification, data, family, hand, help, infinity, plus, back, close, check, arrow, chevron, people, unread, pix, eye, send, reorder, heart, caseBag
}
// All root account categories use the approved semantic palette in
// both appearances. Other uses of AccountGlyph keep their original ink.
private extension AccountIcon {
    var shortcutBackground:Color? {
        let tint:PixelSettingsIconColor
        switch self {
        case .lists:tint = .blue
        case .broadcast:tint = .purple
        case .calendar:tint = .red
        case .star:tint = .amber
        case .laptop:tint = .teal
        case .money:tint = .green
        case .diamond:tint = .amber
        case .key:tint = .blue
        case .lock:tint = .green
        case .chat:tint = .blue
        case .palette:tint = .purple
        case .notification:tint = .red
        case .data:tint = .teal
        case .family:tint = .purple
        case .hand:tint = .orange
        case .help:tint = .documentBlue
        case .infinity:tint = .blue
        default:return nil
        }
        return tint.color
    }
}
struct AccountGlyph: View {
    var icon: AccountIcon
    var color: Color = pixelInk
    var size: CGFloat = 24
    var body: some View {
        Canvas { context, bounds in
            var g = context
            g.scaleBy(x: bounds.width/24, y: bounds.height/24)
            let stroke = StrokeStyle(lineWidth: 1.65, lineCap: .round, lineJoin: .round)
            func line(_ points: [(CGFloat,CGFloat)], closed: Bool = false) {
                guard let first=points.first else{return}
                var p=Path();p.move(to:CGPoint(x:first.0,y:first.1))
                for pt in points.dropFirst(){p.addLine(to:CGPoint(x:pt.0,y:pt.1))}
                if closed{p.closeSubpath()};g.stroke(p,with:.color(color),style:stroke)
            }
            func round(_ x:CGFloat,_ y:CGFloat,_ w:CGFloat,_ h:CGFloat,_ r:CGFloat=2) {g.stroke(Path(roundedRect:CGRect(x:x,y:y,width:w,height:h),cornerRadius:r),with:.color(color),style:stroke)}
            func circle(_ x:CGFloat,_ y:CGFloat,_ r:CGFloat, fill:Bool=false){let p=Path(ellipseIn:CGRect(x:x-r,y:y-r,width:r*2,height:r*2));if fill{g.fill(p,with:.color(color))}else{g.stroke(p,with:.color(color),style:stroke)}}
            func curve(_ path: Path){g.stroke(path,with:.color(color),style:stroke)}
            func star(_ radius:CGFloat=10, _ center:CGPoint=CGPoint(x:12,y:12), fill:Bool=false){
                var p=Path();for i in 0..<10{let a=Double(i)*Double.pi/5-Double.pi/2;let r=i%2==0 ? radius:radius*0.42;let pt=CGPoint(x:center.x+CGFloat(cos(a))*r,y:center.y+CGFloat(sin(a))*r);if i==0{p.move(to:pt)}else{p.addLine(to:pt)}};p.closeSubpath();if fill{g.fill(p,with:.color(color))}else{curve(p)}
            }
            func bubble(_ dot:Bool=false){var p=Path();p.move(to:CGPoint(x:5,y:18));p.addCurve(to:CGPoint(x:3,y:7),control1:CGPoint(x:-1,y:15),control2:CGPoint(x:0,y:10));p.addCurve(to:CGPoint(x:22,y:10),control1:CGPoint(x:7,y:0),control2:CGPoint(x:22,y:2));p.addCurve(to:CGPoint(x:10,y:20),control1:CGPoint(x:23,y:18),control2:CGPoint(x:15,y:21));p.addLine(to:CGPoint(x:4,y:23));p.addLine(to:CGPoint(x:5,y:18));curve(p);if dot{circle(20,4,2.6,fill:true)}}
            func person(_ x:CGFloat,_ y:CGFloat,_ scale:CGFloat=1){circle(x,y,2.9*scale);var p=Path();p.move(to:CGPoint(x:x-5.6*scale,y:y+8*scale));p.addQuadCurve(to:CGPoint(x:x+5.6*scale,y:y+8*scale),control:CGPoint(x:x,y:y+0.4*scale));p.addLine(to:CGPoint(x:x+5.6*scale,y:y+10*scale));p.addLine(to:CGPoint(x:x-5.6*scale,y:y+10*scale));p.closeSubpath();curve(p)}
            switch icon {
            case .ellipsis:for x in [5.0,12.0,19.0]{circle(x,12,1.8,fill:true)}
            case .document:line([(5,2),(14,2),(20,8),(20,22),(5,22),(5,2)],closed:true);line([(14,2),(14,8),(20,8)]);line([(8,13),(17,13)]);line([(8,17),(17,17)])
            case .trash:line([(4,6),(20,6)]);round(6,6,12,15,1);line([(9,6),(9,3),(15,3),(15,6)]);for x in [9.0,12.0,15.0]{line([(x,9),(x,18)])}
            case .bell:var p=Path();p.move(to:CGPoint(x:3,y:18));p.addQuadCurve(to:CGPoint(x:5,y:12),control:CGPoint(x:5,y:16));p.addQuadCurve(to:CGPoint(x:12,y:3),control:CGPoint(x:4,y:5));p.addQuadCurve(to:CGPoint(x:19,y:12),control:CGPoint(x:20,y:5));p.addQuadCurve(to:CGPoint(x:21,y:18),control:CGPoint(x:19,y:16));p.closeSubpath();curve(p);circle(12,20,2)
            case .clock:circle(12,12,9.5);line([(12,5),(12,12),(6,12)])
            case .folder:line([(2,20),(2,5),(10,5),(12,8),(22,8),(22,20),(2,20)],closed:true);line([(2,11),(22,11)])
            case .cloud:var p=Path();p.move(to:CGPoint(x:5,y:20));p.addCurve(to:CGPoint(x:4,y:10),control1:CGPoint(x:-3,y:20),control2:CGPoint(x:0,y:9));p.addCurve(to:CGPoint(x:17,y:10),control1:CGPoint(x:4,y:0),control2:CGPoint(x:17,y:0));p.addCurve(to:CGPoint(x:19,y:20),control1:CGPoint(x:26,y:8),control2:CGPoint(x:25,y:20));p.closeSubpath();curve(p)
            case .exit:round(3,3,13,18,2);line([(11,12),(23,12),(19,8)]);line([(23,12),(19,16)])
            case .envelope:round(2,4,20,16,2);line([(2,6),(12,13),(22,6)])
            case .search:circle(10,10,7);line([(15,15),(22,22)])
            case .qr:for (x,y) in [(2.0,2.0),(13.0,2.0),(2.0,13.0)] {round(x,y,8,8,1);g.fill(Path(CGRect(x:x+3,y:y+3,width:2,height:2)),with:.color(color))};for (x,y) in [(13,13),(18,13),(15,16),(20,17),(13,20),(19,21)]{g.fill(Path(CGRect(x:x,y:y,width:2,height:2)),with:.color(color))}
            case .pencil:line([(3,21),(4.5,16),(17,3.5),(20.5,7),(8,19.5),(3,21)],closed:true);line([(17,3.5),(18.5,2),(22,5.5),(20.5,7)])
            case .diamond:line([(5,2.5),(19,2.5),(23,8),(12,22),(1,8),(5,2.5)],closed:true);star(5,CGPoint(x:12,y:10),fill:true)
            case .lists:round(3,7,18,14,2);line([(5,4),(19,4)]);line([(7,1.5),(17,1.5)]);circle(12,12,3,fill:true);var p=Path();p.move(to:CGPoint(x:6,y:21));p.addQuadCurve(to:CGPoint(x:18,y:21),control:CGPoint(x:12,y:13));p.closeSubpath();g.fill(p,with:.color(color))
            case .broadcast:var p=Path();p.move(to:CGPoint(x:14,y:15));p.addLine(to:CGPoint(x:10,y:15));p.addLine(to:CGPoint(x:6,y:20));p.addLine(to:CGPoint(x:6,y:15));p.addLine(to:CGPoint(x:4,y:15));p.addQuadCurve(to:CGPoint(x:2,y:12),control:CGPoint(x:2,y:15));p.addLine(to:CGPoint(x:2,y:5));p.addQuadCurve(to:CGPoint(x:5,y:3),control:CGPoint(x:2,y:3));p.addLine(to:CGPoint(x:17,y:3));p.addQuadCurve(to:CGPoint(x:20,y:7),control:CGPoint(x:20,y:3));curve(p);circle(16,14,0.8,fill:true);for x in [18.0,21.0]{var q=Path();q.move(to:CGPoint(x:x,y:10));q.addQuadCurve(to:CGPoint(x:x,y:19),control:CGPoint(x:x+4,y:15));curve(q)}
            case .calendar:round(3,4,18,16,2);g.fill(Path(CGRect(x:4,y:5,width:16,height:3)),with:.color(color));for x in [7,11,15,18]{for y in [11,14,17]{circle(CGFloat(x),CGFloat(y),0.65,fill:true)}}
            case .star:star()
            case .laptop:round(3,5,18,13,0.9);line([(0.8,19),(23.2,19)])
            case .money:circle(12,12,9.5);g.draw(Text("R$").font(.system(size:10,weight:.medium)).foregroundColor(color),at:CGPoint(x:12,y:12))
            case .key:circle(12,6.5,5.3);circle(12,5.5,1,fill:true);line([(10,12),(10,21),(12,23),(15,20),(13,18),(16,15),(13,12)])
            case .lock:round(6,10,12,11,1.5);var p=Path();p.move(to:CGPoint(x:8,y:10));p.addLine(to:CGPoint(x:8,y:6));p.addQuadCurve(to:CGPoint(x:16,y:6),control:CGPoint(x:12,y:-1));p.addLine(to:CGPoint(x:16,y:10));curve(p)
            case .chat:bubble()
            case .unread:bubble(true)
            case .palette:var p=Path();p.move(to:CGPoint(x:19,y:16));p.addCurve(to:CGPoint(x:4,y:20),control1:CGPoint(x:27,y:25),control2:CGPoint(x:12,y:24));p.addCurve(to:CGPoint(x:1,y:10),control1:CGPoint(x:0,y:17),control2:CGPoint(x:0,y:14));p.addCurve(to:CGPoint(x:21,y:4),control1:CGPoint(x:5,y:0),control2:CGPoint(x:17,y:1));p.addQuadCurve(to:CGPoint(x:19,y:16),control:CGPoint(x:28,y:12));curve(p);for (x,y) in [(6.0,11.0),(10.0,6.0),(15.0,5.5),(19.5,8.5)]{circle(x,y,1.3,fill:true)};circle(11,16,2)
            case .notification:round(3,4,17,17,4);circle(19,4,3,fill:true)
            case .data:line([(6,21),(6,3),(1,8)]);line([(6,3),(11,8)]);line([(17,3),(17,21),(12,16)]);line([(17,21),(22,16)])
            case .family:line([(12,1.5),(20,5),(20,14),(18,18),(12,22),(6,18),(4,14),(4,5),(12,1.5)],closed:true);person(9,9,0.58);person(15,12,0.55)
            case .hand:line([(7,14),(2,9),(2,6),(4,5),(11,12),(4,4),(5,2),(7,2),(14,10),(8,3),(10,1),(12,2),(18,9),(17,5),(19,4),(22,12),(22,17),(18,21),(13,22),(8,19),(4,15),(4,13),(7,14)],closed:true)
            case .help:circle(12,12,10);g.draw(Text("?").font(.system(size:15,weight:.semibold)).foregroundColor(color),at:CGPoint(x:12,y:11.7))
            case .infinity:var p=Path();p.move(to:CGPoint(x:12,y:12));p.addCurve(to:CGPoint(x:2,y:16),control1:CGPoint(x:1,y:-4),control2:CGPoint(x:-2,y:22));p.addCurve(to:CGPoint(x:20,y:6),control1:CGPoint(x:9,y:17),control2:CGPoint(x:10,y:-1));p.addCurve(to:CGPoint(x:12,y:12),control1:CGPoint(x:26,y:18),control2:CGPoint(x:19,y:22));curve(p)
            case .plus:line([(12,3),(12,21)]);line([(3,12),(21,12)])
            case .back:line([(15,3),(6,12),(15,21)])
            case .close:line([(4,4),(20,20)]);line([(20,4),(4,20)])
            case .check:line([(3,12),(9,19),(21,4)])
            case .arrow:line([(5,19),(19,5),(19,14)]);line([(19,5),(10,5)])
            case .chevron:line([(9,5),(16,12),(9,19)])
            case .people:person(7,8,0.78);person(17,8,1)
            case .pix:line([(12,1.5),(22,12),(12,22.5),(2,12),(12,1.5)],closed:true);line([(4,9),(8,9),(12,13),(16,9),(20,9)]);line([(4,15),(8,15),(12,11),(16,15),(20,15)])
            case .eye:var p=Path();p.move(to:CGPoint(x:1,y:12));p.addQuadCurve(to:CGPoint(x:23,y:12),control:CGPoint(x:12,y:-3));p.addQuadCurve(to:CGPoint(x:1,y:12),control:CGPoint(x:12,y:27));curve(p);circle(12,12,3.8,fill:true)
            case .send:line([(2,3),(22,12),(2,21),(5,12),(2,3)],closed:true);line([(5,12),(15,12)])
            case .reorder:for y in [6.0,12.0,18.0]{line([(3,y),(21,y)])}
            case .heart:var p=Path();p.move(to:CGPoint(x:12,y:21));p.addCurve(to:CGPoint(x:12,y:7),control1:CGPoint(x:-10,y:8),control2:CGPoint(x:5,y:-3));p.addCurve(to:CGPoint(x:12,y:21),control1:CGPoint(x:19,y:-3),control2:CGPoint(x:34,y:8));p.closeSubpath();g.fill(p,with:.color(color))
            case .caseBag:round(2,7,20,14,2);round(8,2,8,6,2);line([(8,8),(8,21)]);line([(16,8),(16,21)])
            }
        }.frame(width:size,height:size).accessibilityHidden(true)
    }
}
struct AccountCircleButton: View {
    var icon: AccountIcon; var label:String; var tint:Color?=nil; var foreground:Color = pixelInk; var useAccentIconInk = true; var action:()->Void
    private var glyphInk: Color { tint != nil && useAccentIconInk ? pixelAccentActionIconInk : foreground }
    var body:some View {Button(action:action){AccountGlyph(icon:icon,color:glyphInk,size:24).frame(width:44,height:44).pixelGlass(Circle(),tint:tint,interactive:true)}.buttonStyle(.plain).accessibilityLabel(label)}
}
struct AccountPill: View {
    var text:String; var color:Color = pixelInk; var action:()->Void
    var body:some View {Button(action:action){Text(text).font(.body.weight(.medium)).foregroundStyle(color).multilineTextAlignment(.center).padding(.horizontal,16).padding(.vertical,8).frame(minHeight:44).pixelGlass(Capsule(),interactive:true)}.buttonStyle(.plain)}
}
struct AccountCard<Content:View>:View {
    var sheet=false; var content:Content
    init(sheet:Bool=false,@ViewBuilder content:()->Content){self.sheet=sheet;self.content=content()}
    var body:some View {VStack(spacing:0){content}.frame(maxWidth:.infinity,alignment:.leading).background(sheet ? accountSheetCard:pixelCard,in:RoundedRectangle(cornerRadius:25))}
}
struct AccountRow:View {
    var title:String; var icon:AccountIcon?=nil; var subtitle:String?=nil; var value:String?=nil; var arrow:Bool=true; var external:Bool=false; var color:Color = pixelInk; var circular:Bool=false; var notificationCount:Int=0; var iconBackground:Color?=nil
    var body:some View {HStack(spacing:16){
        if let icon{
            if let iconBackground{
                PixelSettingsIconTile(background:iconBackground){
                    AccountGlyph(icon:icon,color:.white,size:20)
                }
            }else{
                AccountGlyph(icon:icon,color:color,size:24).frame(width:circular ? 40:28,height:circular ? 40:28).background(circular ? pixelSurface(0.17):.clear,in:Circle())
            }
        }
        VStack(alignment:.leading,spacing:3){Text(title).font(.body).foregroundStyle(color).fixedSize(horizontal:false,vertical:true);if let subtitle{Text(subtitle).font(.footnote).foregroundStyle(pixelMuted).fixedSize(horizontal:false,vertical:true)}}
        Spacer(minLength:6)
        if let value{Text(value).font(.subheadline).foregroundStyle(pixelMuted).multilineTextAlignment(.trailing).fixedSize(horizontal:false,vertical:true)}
        if notificationCount>0{PixelAccountNoticeBadge(count:notificationCount)}
        if arrow{AccountGlyph(icon:external ? .arrow:.chevron,color:pixelMuted,size:17)}
    }.padding(.horizontal,20).padding(.vertical,subtitle == nil ? 9:10).frame(minHeight:51).contentShape(Rectangle())}
}
struct AccountDivider:View {var leading:CGFloat=20;var body:some View{Rectangle().fill(pixelDivider).frame(height:1/UIScreen.main.scale).padding(.leading,leading).padding(.trailing,16)}}
struct AccountSectionLabel:View {var title:String;var body:some View{Text(title).font(.system(size:17,weight:.semibold)).foregroundStyle(pixelMuted).frame(maxWidth:.infinity,alignment:.leading).padding(.horizontal,20).padding(.bottom,9)}}
struct AccountNote:View {var text:String;var centered=false;var body:some View{Text(text).font(.system(size:13.5)).foregroundStyle(pixelMuted).multilineTextAlignment(centered ? .center:.leading).fixedSize(horizontal:false,vertical:true).frame(maxWidth:.infinity,alignment:centered ? .center:.leading).padding(.horizontal,20).padding(.vertical,8)}}

// Center title against equal leading/trailing reservations measured from the
// actual controls rather than assuming both sides are 44 points.
struct AccountHeaderHeightKey:PreferenceKey {
    static var defaultValue:CGFloat=54
    static func reduce(value:inout CGFloat,nextValue:()->CGFloat){value=max(value,nextValue())}
}
struct AccountHeaderLayout:Layout {
    private func sizes(_ subviews:Subviews,width:CGFloat)->(CGSize,CGSize,CGSize,CGFloat) {
        let sideLimit=max(44,width*0.36)
        let leading=subviews[0].sizeThatFits(ProposedViewSize(width:sideLimit,height:nil))
        let trailing=subviews[2].sizeThatFits(ProposedViewSize(width:sideLimit,height:nil))
        let reserve=max(leading.width,trailing.width)+6
        let title=subviews[1].sizeThatFits(ProposedViewSize(width:max(0,width-2*reserve),height:nil))
        return (leading,title,trailing,reserve)
    }
    func sizeThatFits(proposal:ProposedViewSize,subviews:Subviews,cache:inout ())->CGSize{
        let proposed=proposal.width ?? 320
        let width=proposed.isFinite ? max(0,proposed):320
        guard subviews.count==3 else{return CGSize(width:width,height:54)}
        let (leading,title,trailing,_)=sizes(subviews,width:width)
        return CGSize(width:width,height:max(44,max(leading.height,max(title.height,trailing.height)))+10)
    }
    func placeSubviews(in bounds:CGRect,proposal:ProposedViewSize,subviews:Subviews,cache:inout ()){
        guard subviews.count==3 else{return}
        let (leading,title,trailing,reserve)=sizes(subviews,width:bounds.width)
        let y=bounds.midY-5
        subviews[0].place(at:CGPoint(x:bounds.minX,y:y),anchor:.leading,proposal:ProposedViewSize(width:leading.width,height:leading.height))
        subviews[1].place(at:CGPoint(x:bounds.midX,y:y),anchor:.center,proposal:ProposedViewSize(width:min(title.width,max(0,bounds.width-2*reserve)),height:title.height))
        subviews[2].place(at:CGPoint(x:bounds.maxX,y:y),anchor:.trailing,proposal:ProposedViewSize(width:trailing.width,height:trailing.height))
    }
}
struct AccountHeader<Right:View>:View {
    var title:String; var left:AccountIcon?; var leftLabel:String="Voltar"; var action:()->Void; var right:Right
    init(title:String,left:AccountIcon? = .back,leftLabel:String="Voltar",action:@escaping()->Void,@ViewBuilder right:()->Right){self.title=title;self.left=left;self.leftLabel=leftLabel;self.action=action;self.right=right()}
    var body:some View {AccountHeaderLayout{
        ZStack{if let left{AccountCircleButton(icon:left,label:leftLabel,action:action)}else{Color.clear.frame(width:0,height:44).accessibilityHidden(true)}}
        Text(title).font(.headline).lineLimit(2).minimumScaleFactor(0.8).multilineTextAlignment(.center).accessibilityAddTraits(.isHeader)
        HStack(spacing:5){right}
    }.padding(.horizontal,16)
        .background(PixelNativeBackGestureBridge().frame(width:0,height:0))
    }
}
struct AccountPage<Content:View,Right:View>:View {
    @Environment(\.dismiss) private var dismiss
    var title:String;var headerTopPadding:CGFloat;var headerBottomPadding:CGFloat;var right:Right;var content:Content
    // Legacy keepTab arguments are accepted for source compatibility. Every AccountPage is internal.
    @State private var offset:CGFloat=0
    @State private var headerHeight:CGFloat=54
    init(_ title:String,keepTab _:Bool=false,headerTopPadding:CGFloat=0,headerBottomPadding:CGFloat=0,@ViewBuilder right:()->Right,@ViewBuilder content:()->Content){self.title=title;self.headerTopPadding=headerTopPadding;self.headerBottomPadding=headerBottomPadding;self.right=right();self.content=content()}
    var body:some View {
        GeometryReader{geo in
            // A pushed page inside a sheet can report zero top safe area.
            // Keep a local configurable inset for its rounded upper edge.
            let top=geo.safeAreaInsets.top+headerTopPadding
            ZStack(alignment:.top){
                pixelBackground.ignoresSafeArea(.container)
                ScrollView{
                    VStack(alignment:.leading,spacing:0){
                        Color.clear.frame(height:top+headerHeight+headerBottomPadding+8)
                            .background{GeometryReader{g in
                                Color.clear.preference(key:PixelOffsetKey.self,value:-g.frame(in:.named("acct-page")).minY)
                            }}
                        content.padding(.horizontal,16)
                        Spacer(minLength:32)
                    }
                }
                .coordinateSpace(name:"acct-page").scrollIndicators(.hidden)
                .scrollClipDisabled().scrollBounceBehavior(.always,axes:.vertical)
                .modifier(PixelAccountScrollTracking(offset:$offset))
                VStack(spacing:0){
                    Color.clear.frame(height:top)
                    AccountHeader(title:title,action:{dismiss()}){right}
                        .background{GeometryReader{g in Color.clear.preference(key:AccountHeaderHeightKey.self,value:g.size.height)}}
                    Color.clear.frame(height:headerBottomPadding)
                }
                .background{PixelScrollHeaderBackdrop(offset:offset)}
                .zIndex(1)
            }
            .onPreferenceChange(AccountHeaderHeightKey.self){headerHeight=$0}
            .ignoresSafeArea(.container,edges:.top)
        }
        .background(pixelBackground.ignoresSafeArea(.container))
        .toolbar(.hidden,for:.navigationBar).toolbar(.hidden,for:.tabBar)
        .toolbarBackground(.hidden,for:.tabBar)
    }
}
// Keep the native tab bar hidden even when the parent TabView publishes
// .automatic. A distinct token for each screen preserves nested navigation;
// dismissing the last owner restores the main Conta bar.
struct PixelAccountTabHidden:ViewModifier {
    @EnvironmentObject private var model:PixelStore
    @State private var token=UUID()
    func body(content:Content)->some View {
        content.toolbar(.hidden,for:.tabBar)
            .onAppear { model.setMediaScreenVisible(token,true) }
            .onDisappear { model.setMediaScreenVisible(token,false) }
    }
}
// Publish both edges in one preference pass so changes in the header height,
// safe area and profile name are compared in the exact same coordinate space.
private struct AccountProfileHeaderGeometry:Equatable{
    var nameBottom:CGFloat?=nil
    var headerBottom:CGFloat?=nil
}
private struct AccountProfileHeaderGeometryKey:PreferenceKey{
    static var defaultValue=AccountProfileHeaderGeometry()
    static func reduce(value:inout AccountProfileHeaderGeometry,nextValue:()->AccountProfileHeaderGeometry){
        let next=nextValue()
        if let bottom=next.nameBottom{value.nameBottom=bottom}
        if let bottom=next.headerBottom{value.headerBottom=bottom}
    }
}

struct ProfileView:View {
    var onMainVisibilityChanged:(Bool)->Void = { _ in }
    @Environment(\.pixelAccent) private var pixelGreen
    
    @EnvironmentObject private var model:PixelStore
    @State private var offset:CGFloat=0
    @State private var headerHeight:CGFloat=54
    @State private var profileHeaderGeometry=AccountProfileHeaderGeometry()
    @State private var searching=false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var edit=false
    @State private var accountRoute:String?
    @StateObject private var accountBarIntent=PixelTabBarIntent()
    @State private var rootReturning=false
    @State private var moodSheet=false
    @State private var qr=false
    @State private var addAccount=false
    @AppStorage("pixel.profile.mood.emoji") private var moodEmoji="😁"
    @AppStorage("pixel.profile.mood.expiry") private var moodExpiry:Double=0
    @AppStorage("pixel.demo.avatar") private var avatarIndex=0
    @AppStorage(PixelConversationSettingsNotices.storageKey) private var seenConversationNotices=Data()
    @State private var photo=false
    private var first:[(String,AccountIcon)]=[("Listas",.lists),("Mensagens de transmissão",.broadcast),("Eventos",.calendar),("Favoritas",.star),("Dispositivos conectados",.laptop),("Pagamentos",.money)]
    private var second:[(String,AccountIcon)]=[("Conta",.key),("Privacidade",.lock),("Conversas",.chat),("Aparência",.palette),("Notificações",.notification),("Armazenamento e dados",.data),("Controle parental",.family)]
    // The compact name must not coexist with a readable name below the
    // glass. Measure the actual name (including two-line/Dynamic Type) and
    // the bottom edge of the complete header in the same viewport.
    private var compact:Double{
        guard offset>=24,let nameBottom=profileHeaderGeometry.nameBottom,
              let headerBottom=profileHeaderGeometry.headerBottom else{return 0}
        return Double(min(1,max(0,(headerBottom-nameBottom)/12)))
    }
    private var headerBlur:Double{Double(min(1,max(0,offset/24)))}
    private var mainMode:Bool{!searching && !moodSheet && !qr && !addAccount && !photo}
    private var rootVisible:Bool{mainMode && !edit && accountRoute==nil}
    private var rootBarVisible:Bool{rootVisible || (rootReturning && mainMode)}
    private func hideForAccountRoute(){
        accountBarIntent.hideBeforeNavigation()
        onMainVisibilityChanged(false)
    }
    var body:some View {
        Group {
            if searching {
                AccountSearchView(onClose:{withAnimation(reduceMotion ? nil:.snappy){searching=false;offset=0;profileHeaderGeometry=AccountProfileHeaderGeometry()}})
            } else {
                profileContent
            }
        }
        .background(PixelAccountTabBarAnchor(intent:accountBarIntent,rootVisible:rootVisible,allowReturn:mainMode,returning:$rootReturning).frame(width:0,height:0))
        .toolbar(.hidden,for:.navigationBar)
        .toolbar(rootBarVisible ? .visible:.hidden,for:.tabBar)
        .onAppear{onMainVisibilityChanged(rootBarVisible)}
        .onChange(of:rootBarVisible){_,visible in
            onMainVisibilityChanged(visible)
            if visible{accountBarIntent.showRoot()}
        }
        .navigationDestination(isPresented:$edit){EditProfileView().toolbar(.hidden,for:.tabBar)}
        .navigationDestination(item:$accountRoute){name in destination(name).toolbar(.hidden,for:.tabBar)}
    }
    private var profileContent:some View {GeometryReader{geo in
        let top=geo.safeAreaInsets.top
        ZStack(alignment:.top){
            pixelBackground.ignoresSafeArea()
            ScrollView{VStack(spacing:35){
                Color.clear.frame(height:top+headerHeight).background{GeometryReader{g in Color.clear.preference(key:PixelOffsetKey.self,value:-g.frame(in:.named("account-main")).minY)}}.padding(.bottom,-35)
                hero.padding(.bottom,-15)
                section([("Pixel Plus",.diamond)])
                section(first)
                section(second)
                section([("Convidar amigos",.hand)])
                section([("Ajuda e feedback",.help)])
                Group {
                    AccountCard{NavigationLink{AccountUnavailable(title:"Conta Pixel",detail:"O perfil e as preferências são salvos localmente neste protótipo.")}label:{AccountRow(title:"Conta Pixel",icon:.infinity,subtitle:"Gerencie suas experiências no Pixel e em seus dispositivos.",iconBackground:AccountIcon.infinity.shortcutBackground)}.buttonStyle(.plain)}
                    AccountCard{VStack(alignment:.leading,spacing:18){Text("Também do Pixel").font(.system(size:15));HStack(spacing:0){ForEach([("Conversas",AccountIcon.chat),("Eventos",.calendar),("Perfil",.lists)],id:\.0){item in NavigationLink{AccountUnavailable(title:item.0)}label:{VStack(spacing:9){PixelSettingsIconTile(background:item.1.shortcutBackground ?? PixelSettingsIconColor.gray.color,size:46,cornerRadius:11){AccountGlyph(icon:item.1,color:.white,size:24)};Text(item.0).font(.system(size:12)).lineLimit(1).minimumScaleFactor(0.75)}.frame(maxWidth:.infinity)}.buttonStyle(.plain)}}}.padding(16)}
                }
                Spacer(minLength:36)
            }.padding(.horizontal,16)}.coordinateSpace(name:"account-main").scrollIndicators(.hidden).modifier(PixelAccountScrollTracking(offset:$offset))
            VStack(spacing:0){
                Color.clear.frame(height:top)
                AccountHeader(title:"",left:.search,leftLabel:"Pesquisar",action:{hideForAccountRoute();withAnimation(reduceMotion ? nil:.snappy){searching=true}}){
                    HStack(spacing:5){Button{qr=true}label:{AccountGlyph(icon:.qr,size:22).frame(width:47,height:44)}.accessibilityLabel("QR code");Button{hideForAccountRoute();edit=true}label:{AccountGlyph(icon:.pencil,size:22).frame(width:47,height:44)}.accessibilityLabel("Editar perfil")}.buttonStyle(.plain).pixelGlass(Capsule(),interactive:true)
                }
                .overlay{
                    Text(model.profile.name).font(.headline).lineLimit(1).minimumScaleFactor(0.7)
                        .padding(.horizontal,110).opacity(compact).allowsHitTesting(false)
                        .accessibilityAddTraits(.isHeader).accessibilityHidden(compact<0.5)
                }
                .background{GeometryReader{g in Color.clear.preference(key:AccountHeaderHeightKey.self,value:g.size.height)}}
            }
            .background{
                // One continuous surface covers the status area and both top
                // controls. No opaque strip remains once scrolling starts.
                PixelHeaderBackdropSurface(progress:headerBlur,base:pixelBackground)
            }
            .background{
                GeometryReader{g in
                    Color.clear.preference(key:AccountProfileHeaderGeometryKey.self,
                        value:.init(headerBottom:g.frame(in:.named("account-viewport")).maxY))
                }
            }
        }
        .coordinateSpace(name:"account-viewport")
        .onPreferenceChange(AccountHeaderHeightKey.self){headerHeight=$0}
        .onPreferenceChange(AccountProfileHeaderGeometryKey.self){profileHeaderGeometry=$0}
        .ignoresSafeArea(edges:.top)
    }.toolbar(.hidden,for:.navigationBar).onAppear{migrateProfileRecado(model)}.sheet(isPresented:$moodSheet){AccountMoodSheet()}.sheet(isPresented:$qr){AccountPairingSheet(profileOnly:true)}.fullScreenCover(isPresented:$addAccount){SecurityAddAccount()}.pixelBottomSheet(isPresented:$photo){ProfilePhotoOptions()}}
    private var hero:some View {VStack(spacing:0){
        ZStack(alignment:.top){
            Button{photo=true}label:{Avatar(initials:pixelProfileInitials(model.profile.name),color:avatarIndex%5,size:120,photoJPEG:model.profile.photoJPEG).padding(.top,36)}.buttonStyle(.plain).accessibilityLabel("Alterar foto do perfil")
            Button{moodSheet=true}label:{VStack(spacing:0){PixelDeadlineView(deadline:moodExpiry>0 ? Date(timeIntervalSince1970:moodExpiry):nil){ now in Text(model.profile.bio.isEmpty || (moodExpiry>0 && moodExpiry<=now.timeIntervalSince1970) ? "Estou me sentindo…":moodEmoji+" "+model.profile.bio) }.font(.system(size:13.5)).foregroundStyle(pixelMuted).lineLimit(1).padding(.horizontal,13).frame(height:43).background(accountSheetCard,in:Capsule()).overlay{Capsule().strokeBorder(pixelInk.opacity(0.09),lineWidth:1)};Circle().fill(accountSheetCard).frame(width:18,height:18).offset(x:-28,y:-7);Circle().fill(accountSheetCard).frame(width:7,height:7).offset(x:-18,y:-9)}}.buttonStyle(.plain)
        }.frame(height:157)
        // Equal side reservations center the actual name on the avatar,
        // rather than centering the name and the add-account button as a pair.
        HStack(spacing:6) {
            Color.clear.frame(width:44,height:1).accessibilityHidden(true)
            Text(model.profile.name)
                .font(.title.weight(.semibold))
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.75)
                .fixedSize(horizontal:false,vertical:true)
                .layoutPriority(1)
                .background{
                    GeometryReader{g in
                        Color.clear.preference(key:AccountProfileHeaderGeometryKey.self,
                            value:.init(nameBottom:g.frame(in:.named("account-viewport")).maxY))
                    }
                }
                .accessibilityAddTraits(.isHeader)
                .accessibilityHidden(compact>=0.5)
            Button { addAccount=true } label: {
                AccountGlyph(icon:.plus,color:pixelGreen,size:10)
                    .frame(width:15,height:15)
                    .overlay { Circle().stroke(pixelGreen,lineWidth:1.8) }
                    .frame(width:44,height:44,alignment:.leading)
                    .contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityLabel("Adicionar conta")
        }.padding(.top,6)
        Text("@"+model.profile.handle).font(.system(size:17)).foregroundStyle(pixelMuted).padding(.top,3)
    }.frame(maxWidth:.infinity)}
    private func section(_ rows:[(String,AccountIcon)])->some View {
        Group{
            if !rows.isEmpty{
                AccountCard{
                    ForEach(Array(rows.enumerated()),id:\.offset){index,pair in
                        Button{hideForAccountRoute();accountRoute=pair.0}label:{
                            AccountRow(title:pair.0,icon:pair.1,
                                notificationCount:pair.0 == "Conversas" ? PixelConversationSettingsNotices.pending(in:seenConversationNotices).count:0,
                                iconBackground:pair.1.shortcutBackground)
                        }.buttonStyle(.plain)
                        if index<rows.count-1{AccountDivider(leading:68)}
                    }
                }
            }
        }
    }
    @ViewBuilder private func destination(_ name:String)->some View{
        switch name {
        case "Pixel Plus": PixelPlusView()
        case "Listas": AccountListsView()
        case "Mensagens de transmissão": AccountBroadcastView()
        case "Eventos": AccountEventsView()
        case "Favoritas": AccountStarredView()
        case "Dispositivos conectados": AccountDevicesView()
        case "Pagamentos": AccountPaymentsView()
        case "Privacidade": AccountLocalPrivacy()
        case "Conta": AccountLocalSettings()
        case "Notificações": AccountNotificationsView()
        case "Conversas": AccountConversationSettings()
        case "Aparência": AccountAppearanceView()
        case "Controle parental": AccountParentalView()
        case "Convidar amigos": AccountInviteView()
        case "Ajuda e feedback", "Ajuda": AccountHelpView()
        case "Armazenamento e dados": AccountStorageSettings()
        default: AccountUnavailable(title:name)
        }
    }
}
struct AccountUnavailable:View {var title:String;var detail:String="Esta função ainda não está conectada ao servidor do Pixel.";var body:some View{AccountPage(title,right:{EmptyView()}){AccountCard{AccountNote(text:detail,centered:true)}}}}

// A real backdrop, not a solid color strip or a blur applied to the title.
// The fade is driven only by vertical displacement and returns to zero at rest.
struct PixelScrollHeaderBackdrop:View{
    let offset:CGFloat
    var base:Color=pixelBackground
    private var progress:CGFloat{min(1,max(0,offset/24))}
    var body:some View{
        // Identical surface to the compact Atualizações header, without
        // a gradient mask: sample the actual color and texture beneath.
        PixelHeaderBackdropSurface(progress:Double(progress),base:base)
    }
}
struct PixelAccountScrollTracking:ViewModifier{
    @Binding var offset:CGFloat
    @ViewBuilder func body(content:Content)->some View{
        if #available(iOS 18.0,*) {
            content.onScrollGeometryChange(for:CGFloat.self){geometry in
                max(0,geometry.contentOffset.y+geometry.contentInsets.top)
            }action:{_,value in offset=value}
        }else{
            content.onPreferenceChange(PixelOffsetKey.self){value in offset=max(0,value)}
        }
    }
}
