import SwiftUI
import UIKit

func pixelUnreadLabel(_ count:Int)->String { count>99 ? "99+" : String(max(0,count)) }

// One continuous native glass capsule; a white count sits INSIDE the button.
struct PixelChatBackButton:View {
    let count:Int
    let action:()->Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body:some View {
        Button(action:action){
            HStack(spacing:3){
                PixelControlGlyph(name:"chevron.left",size:23,color:pixelInk)
                if count>0{
                    Text(pixelUnreadLabel(count)).font(.system(size:13,weight:.regular))
                        .foregroundStyle(.black)
                        .monospacedDigit().padding(.horizontal,3)
                        .frame(minWidth:18,minHeight:18)
                        .background(.white,in:Capsule())
                        .contentTransition(.numericText())
                }
            }.padding(.horizontal,count>0 ? 8:0)
                .frame(minWidth:44,minHeight:44)
                .pixelGlass(Capsule(),interactive:true)
                .contentShape(Capsule())
        }.buttonStyle(.plain)
            .animation(reduceMotion ? nil:.easeOut(duration:0.12),value:count)
            .accessibilityLabel("Voltar")
            .accessibilityValue(count>0 ? "\(count) mensagens não lidas em outras conversas":"")
    }
}

// iOS's standard tab badge is red. Render only the icon+indicator as an
// original-colour asset, leaving the actual native glass tab bar and taps intact.
struct PixelUnreadTabIcon:View {
    let asset:String
    let count:Int
    let dotOnly:Bool
    let accent:Color
    var hybridChats=false
    var systemName:String?=nil
    var badgeInk:Color?=nil
    var separatedCallBadge=false
    @Environment(\.colorScheme) private var scheme
    private var callBadgeInk:Color{
        let trait=UITraitCollection(userInterfaceStyle:scheme == .dark ? .dark:.light)
        let color=UIColor(accent).resolvedColor(with:trait)
        var r:CGFloat=0,g:CGFloat=0,b:CGFloat=0,a:CGFloat=0
        guard color.getRed(&r,green:&g,blue:&b,alpha:&a) else{return badgeInk ?? .white}
        func linear(_ value:CGFloat)->CGFloat{value<=0.04045 ? value/12.92:pow((value+0.055)/1.055,2.4)}
        let luminance=0.2126*linear(r)+0.7152*linear(g)+0.0722*linear(b)
        return luminance<=0.19 ? .white:.black
    }
    @ViewBuilder var body:some View {
        if separatedCallBadge && count>0{
            let layout=PixelCallBadgeGeometry(count:count)
            ZStack(alignment:.topLeading){
                (systemName.map{Image(systemName:$0)} ?? Image(asset)).renderingMode(.template)
                    .foregroundStyle(scheme == .dark ? Color.white:Color.black)
                    .frame(width:layout.iconWidth,height:layout.iconHeight)
                    .offset(x:layout.iconX,y:layout.iconY)
                Text(pixelUnreadLabel(count)).font(.system(size:11,weight:.medium))
                    .foregroundStyle(callBadgeInk).monospacedDigit()
                    .frame(width:layout.badgeWidth,height:layout.badgeHeight)
                    .background(accent,in:Capsule())
                    .offset(x:layout.badgeX,y:layout.badgeY)
            }.frame(width:layout.width,height:layout.height,alignment:.topLeading)
        }else{
        ZStack(alignment:.topTrailing){
            (systemName.map{Image(systemName:$0)} ?? Image(asset)).renderingMode(.template)
                .foregroundStyle(hybridChats && asset == "NavChatsSelected" ? accent:(scheme == .dark ? Color.white:Color.black)).frame(width:32,height:28)
                .frame(width:38,height:32)
            if dotOnly {
                if count > 0 || asset == "NavUpdatesSelected" {
                    Circle().fill(count > 0 ? accent : (scheme == .dark ? Color.white : Color.black))
                        .frame(width: 6, height: 6)
                        .offset(x: -7.67, y: 4.67)
                }
            }else if count>0{
                Text(pixelUnreadLabel(count)).font(.system(size:11,weight:.medium))
                    .foregroundStyle(badgeInk ?? (hybridChats ? Color.white:Color.black)).monospacedDigit().padding(.horizontal,3)
                    .frame(minWidth:20,minHeight:20)
                    .background(hybridChats ? Color(red:0.86,green:0.14,blue:0.23):accent,in:Capsule())
                    .offset(x:0,y:0)
            }
        }.frame(width:38,height:32)
        }
    }
    @MainActor static func image(asset:String,count:Int,dotOnly:Bool,accent:Color,scheme:ColorScheme,hybridChats:Bool=false,systemName:String?=nil,badgeInk:Color?=nil,separatedCallBadge:Bool=false)->Image{
        let renderer=ImageRenderer(content:Self(asset:asset,count:count,dotOnly:dotOnly,accent:accent,hybridChats:hybridChats,systemName:systemName,badgeInk:badgeInk,separatedCallBadge:separatedCallBadge).environment(\.colorScheme,scheme))
        renderer.scale=3
        if let image=renderer.uiImage{return Image(uiImage:image.withRenderingMode(.alwaysOriginal)).renderingMode(.original)}
        return (systemName.map{Image(systemName:$0)} ?? Image(asset)).renderingMode(.template)
    }
}

// Settings notice indicators are distinct from the chat unread counter.
struct PixelAccountNoticeBadge:View {
    let count:Int
    @Environment(\.colorScheme) private var scheme
    var body:some View {
        Text(pixelUnreadLabel(count))
            .font(.system(size:15,weight:.medium)).monospacedDigit()
            .foregroundStyle(scheme == .dark ? Color.black:Color(white:0.13))
            .padding(.horizontal,4)
            .frame(minWidth:22,minHeight:22)
            .background(scheme == .dark ? Color(white:0.57):Color(white:0.73),in:Capsule())
            .fixedSize()
            .accessibilityLabel("\(count) "+(count == 1 ? "novidade em Conversas":"novidades em Conversas"))
    }
}

struct PixelAccountAvatarDot:View {
    let accent:Color
    @Environment(\.colorScheme) private var scheme
    var body:some View {
        Circle().fill(accent).frame(width:11,height:11)
            .overlay{Circle().strokeBorder(scheme == .dark ? Color(white:0.095):Color.white,lineWidth:1)}
            .accessibilityHidden(true)
    }
}
