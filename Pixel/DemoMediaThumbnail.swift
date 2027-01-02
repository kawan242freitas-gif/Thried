import SwiftUI
import UIKit
import Combine

// Original illustrative local media. The reference's personal photos and
// screenshots are NOT copied into Pixel. Future attachment assets can replace this.
struct DemoMediaThumbnail:View {
    let message:Message
    var showPlayButton=false
    var body:some View{
        GeometryReader{geo in
            let index=max(0,message.demoMediaIndex ?? 0)
            ZStack{
                if let data=message.albumMedia?.first?.thumbnail ?? message.videoMedia?.thumbnail ?? message.photoJPEG,let image=PixelImageCache.image(data){
                    Image(uiImage:image).resizable().scaledToFill().frame(width:geo.size.width,height:geo.size.height).clipped()
                }else if message.isMediaAlbum{
                    Color(white:0.15)
                    Image(systemName:"photo.stack").font(.title2).foregroundStyle(pixelMuted)
                }else if message.kind=="gif"{
                    DemoGIFArtwork(index:index)
                }else if index>=7 && message.kind != "video"{
                    notePreview(index)
                }else if index.isMultiple(of:3){
                    Image("DemoDesertThumbnail").resizable().scaledToFill()
                        .hueRotation(.degrees(Double(index)*8))
                        .frame(width:geo.size.width,height:geo.size.height).clipped()
                }else{
                    scenicPreview(index)
                }
                if message.kind=="video" && showPlayButton{
                    Image(systemName:"play.fill").foregroundStyle(.white).font(.title2).frame(width:42,height:42).background(.black.opacity(0.45),in:Circle())
                }
            }.frame(width:geo.size.width,height:geo.size.height).clipped()
        }.accessibilityHidden(true)
    }
    private func scenicPreview(_ index:Int)->some View{
        Canvas{context,b in
            let palettes:[[Color]]=[
                [Color(red:0.26,green:0.43,blue:0.58),Color(red:0.91,green:0.72,blue:0.43),Color(red:0.13,green:0.29,blue:0.34)],
                [Color(red:0.68,green:0.55,blue:0.72),Color(red:1,green:0.76,blue:0.52),Color(red:0.30,green:0.25,blue:0.42)],
                [Color(red:0.27,green:0.52,blue:0.46),Color(red:0.79,green:0.85,blue:0.55),Color(red:0.15,green:0.31,blue:0.23)]
            ]
            let p=palettes[index%palettes.count]
            context.fill(Path(CGRect(origin:.zero,size:b)),with:.linearGradient(Gradient(colors:[p[0],p[1]]),startPoint:.zero,endPoint:CGPoint(x:b.width,y:b.height)))
            let sun=b.width*0.24
            context.fill(Path(ellipseIn:CGRect(x:b.width*0.65,y:b.height*0.16,width:sun,height:sun)),with:.color(.white.opacity(0.55)))
            for i in 0..<3 {
                let y=b.height*(0.44+CGFloat(i)*0.14)
                var peaks=Path();peaks.move(to:CGPoint(x:0,y:b.height));peaks.addLine(to:CGPoint(x:0,y:y+b.height*0.12))
                for j in 0...5{
                    let wave=CGFloat((j*13+index*7+i*11)%19)/19
                    peaks.addLine(to:CGPoint(x:b.width*CGFloat(j)/5,y:y-wave*b.height*0.28))
                }
                peaks.addLine(to:CGPoint(x:b.width,y:b.height));peaks.closeSubpath()
                context.fill(peaks,with:.color(p[2].opacity(0.5+Double(i)*0.2)))
            }
            // Add a quiet foreground graphic variation to each illustrative photo.
            if index%2==0{
                let shadow=Path(ellipseIn:CGRect(x:b.width*0.15,y:b.height*0.82,width:b.width*0.7,height:b.height*0.12))
                context.fill(shadow,with:.color(.black.opacity(0.18)))
            }
        }
    }
    private func notePreview(_ index:Int)->some View{
        GeometryReader{g in
            let scale=g.size.width/130
            VStack(alignment:.leading,spacing:4*scale){
                Text(index.isMultiple(of:2) ? "Ideias para o Pixel":"Notas de design").font(.system(size:8*scale,weight:.bold)).foregroundStyle(.white).lineLimit(1)
                ForEach(0..<13,id:\.self){row in
                    HStack(spacing:3*scale){
                        Circle().fill(.white.opacity(0.46)).frame(width:2*scale,height:2*scale)
                        RoundedRectangle(cornerRadius:0.6).fill(.white.opacity(row.isMultiple(of:4) ? 0.72:0.40)).frame(width:(43+CGFloat((row*17+index*13)%58))*scale,height:2*scale)
                        Spacer(minLength:0)
                    }
                }
                Spacer(minLength:0)
            }.padding(7*scale).frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.topLeading).background(Color(white:0.035))
        }
    }
}
struct DemoLivePhotoBadge:View {
    var body:some View{
        ZStack{
            Circle().fill(.black.opacity(0.30))
            Circle().strokeBorder(.white.opacity(0.90),lineWidth:0.8).padding(1)
            Circle().strokeBorder(.white,lineWidth:0.8).padding(3.1)
            Circle().fill(.white).padding(5.5)
        }.frame(width:14,height:14).accessibilityHidden(true)
    }
}

// Display-only original loops for the local GIF examples. The animation is
// procedural and honors Reduce Motion; no user GIF or video is included.
private struct DemoGIFArtwork:View{
    @Environment(\.pixelChatPassive) private var passive
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var visible=false
    @State private var lowPower=ProcessInfo.processInfo.isLowPowerModeEnabled
    let index:Int
    private var paused:Bool{reduceMotion || !visible || scenePhase != .active || lowPower}
    var body:some View{
        if passive{frameArt(phase:0)}
        else{loop}
    }
    private var loop:some View{
        TimelineView(.animation(minimumInterval:1.0/18,paused:paused)){timeline in
            frameArt(phase:reduceMotion ? 0.0:timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy:2.8)/2.8)
        }.accessibilityHidden(true)
            .onAppear{visible=true;lowPower=ProcessInfo.processInfo.isLowPowerModeEnabled}
            .onDisappear{visible=false}
            .onReceive(NotificationCenter.default.publisher(for:.NSProcessInfoPowerStateDidChange)){_ in lowPower=ProcessInfo.processInfo.isLowPowerModeEnabled}
    }
    private func frameArt(phase:Double)->some View{
        Canvas{g,b in
            let dark=Color(red:0.08,green:0.10,blue:0.16)
            let palettes:[[Color]]=[
                [Color(red:0.45,green:0.21,blue:0.74),Color(red:0.30,green:0.80,blue:0.92)],
                [Color(red:0.98,green:0.60,blue:0.25),Color(red:0.95,green:0.31,blue:0.43)],
                [Color(red:0.26,green:0.69,blue:0.55),Color(red:0.78,green:0.93,blue:0.38)]
            ]
            let colors=palettes[index%palettes.count]
            let background=index%3==2 ? Color(red:0.94,green:0.93,blue:0.86):dark
            g.fill(Path(CGRect(origin:.zero,size:b)),with:.color(background))
            let t=phase*Double.pi*2
            let unit=min(b.width,b.height)
            switch index%3{
            case 0:
                // Three softly orbiting orbs.
                for i in 0..<3{
                    let angle=t+Double(i)*Double.pi*2/3
                    let radius=unit*(0.14+CGFloat(i)*0.025)
                    let x=b.width/2+CGFloat(cos(angle))*b.width*0.22-radius/2
                    let y=b.height/2+CGFloat(sin(angle))*b.height*0.24-radius/2
                    g.fill(Path(ellipseIn:CGRect(x:x,y:y,width:radius,height:radius)),with:.color(colors[i%2]))
                }
                g.stroke(Path(ellipseIn:CGRect(x:b.width*0.27,y:b.height*0.23,width:b.width*0.46,height:b.height*0.54)),with:.color(.white.opacity(0.12)),lineWidth:1)
            case 1:
                // Repeating synth-like abstract bands.
                for row in 0..<5{
                    var path=Path()
                    for step in 0...30{
                        let x=CGFloat(step)*b.width/30
                        let y=b.height*(0.24+CGFloat(row)*0.13)+CGFloat(sin(Double(step)/4+t+Double(row)*0.72))*unit*0.09
                        if step==0{path.move(to:CGPoint(x:x,y:y))}else{path.addLine(to:CGPoint(x:x,y:y))}
                    }
                    g.stroke(path,with:.color(colors[row%2].opacity(0.7)),style:StrokeStyle(lineWidth:unit*0.035,lineCap:.round))
                }
            default:
                // Friendly original geometric character with a bouncing star.
                let radius=unit*0.36
                let lift=CGFloat(sin(t))*unit*0.055
                let x=b.width/2-radius/2,y=b.height*0.48-radius/2+lift
                g.fill(Path(roundedRect:CGRect(x:x,y:y,width:radius,height:radius),cornerRadius:radius*0.26),with:.color(colors[1]))
                for dx in [0.28,0.65]{g.fill(Path(ellipseIn:CGRect(x:x+radius*dx,y:y+radius*0.37,width:radius*0.11,height:radius*0.13)),with:.color(dark))}
                var smile=Path();smile.move(to:CGPoint(x:x+radius*0.34,y:y+radius*0.65));smile.addQuadCurve(to:CGPoint(x:x+radius*0.66,y:y+radius*0.65),control:CGPoint(x:x+radius*0.5,y:y+radius*0.82))
                g.stroke(smile,with:.color(dark),style:StrokeStyle(lineWidth:max(1,radius*0.035),lineCap:.round))
                let spark=Path(ellipseIn:CGRect(x:b.width*0.73,y:b.height*0.2-lift,width:unit*0.10,height:unit*0.10))
                g.fill(spark,with:.color(colors[0]))
            }
        }
    }
}
/// Normal chat photo/video footprint, measured once and reused by the
/// long-press conversation card. Scale refers to the card's entire canvas,
/// not arbitrarily smaller image thumbnails.
enum PixelChatMediaGeometry{
    static func aspect(_ message:Message)->CGFloat{
        if let data=message.videoMedia?.thumbnail ?? message.photoJPEG,
           let ratio=PixelImageCache.aspect(data){
            return max(0.56,min(1.8,ratio))
        }
        return message.kind=="video" ? 0.64:message.kind=="gif" ? 1.6:1.2
    }
    static func size(_ message:Message,maximumWidth:CGFloat,scale:CGFloat=1,visual:Bool=true)->CGSize{
        let a=aspect(message)
        let width=visual ? min(maximumWidth,(a<0.8 ? 210:250)*scale):min(maximumWidth,142*scale)
        let height=visual ? min(380*scale,width/a):width
        return CGSize(width:max(1,width),height:max(1,height))
    }
    static func rowWidth(screenWidth:CGFloat,quickForward:Bool)->CGFloat{
        let maximum=min(292,max(150,screenWidth*0.82))
        return quickForward ? max(120,maximum-30):maximum
    }
}

/// The media artwork, play/Live indicators, and integrated timestamp are
/// identical in both the chat and its preview; only the whole canvas scales.
struct PixelChatMediaContent<Stamp:View>:View{
    let message:Message
    let size:CGSize
    var scale:CGFloat=1
    let hasThumbnail:Bool
    let visual:Bool
    let ink:Color
    @ViewBuilder let stamp:()->Stamp
    var body:some View{
        ZStack{
            if hasThumbnail{DemoMediaThumbnail(message:message,showPlayButton:false)}
            else{
                RoundedRectangle(cornerRadius:12*scale).fill(ink.opacity(0.09))
                Image(systemName:"photo.fill").font(.system(size:58*scale)).foregroundStyle(ink)
            }
            if message.kind=="video"{
                Image(systemName:"play.fill").font(.system(size:26*scale)).foregroundStyle(.black.opacity(0.75))
                    .frame(width:52*scale,height:52*scale).background(.white.opacity(0.9),in:Circle())
            }
            if message.isLivePhoto{
                VStack{HStack{DemoLivePhotoBadge().scaleEffect(scale);Spacer()};Spacer()}.padding(6*scale)
            }
            if visual{
                VStack{
                    Spacer(minLength:0)
                    HStack(spacing:4*scale){
                        if message.kind=="video"{
                            Image(systemName:"video.fill")
                            Text(chatDuration(message.videoMedia?.duration ?? message.duration))
                        }else if message.kind=="gif"{PixelGIFBadge(size:9*scale)}
                        Spacer(minLength:4*scale)
                        stamp()
                    }.font(.system(size:12*scale)).foregroundStyle(.white)
                        .padding(.horizontal,8*scale).padding(.bottom,6*scale).padding(.top,18*scale)
                        .background(LinearGradient(colors:[.clear,.black.opacity(0.64)],startPoint:.top,endPoint:.bottom))
                }
            }
        }.frame(width:size.width,height:size.height).clipped()
    }
}

/// The catalog, compact bubble and full-screen viewer all use the same
/// aspect for a GIF. Existing original demo loops have distinct compositions;
/// a real local image uses its actual dimensions.
enum PixelGIFGeometry{
    static func aspect(_ message:Message)->CGFloat{
        if let data=message.videoMedia?.thumbnail ?? message.photoJPEG,
           let ratio=PixelImageCache.aspect(data){
            return min(4,max(0.25,ratio))
        }
        let ratios:[CGFloat]=[1.42,0.82,1.24,1.18,1.12,1.35,1.0]
        let index=max(0,message.demoMediaIndex ?? 0)%ratios.count
        return ratios[index]
    }
    static func fit(aspect:CGFloat,maximum:CGSize)->CGSize{
        let a=max(0.25,min(4,aspect))
        let w=max(1,maximum.width),h=max(1,maximum.height)
        let height=min(h,w/a)
        return CGSize(width:height*a,height:height)
    }
    static func bubble(_ message:Message,maximumWidth:CGFloat,scale:CGFloat=1)->CGSize{
        // Reference: about 130pt tall for square and short landscape loops.
        // Wide or tall GIFs retain their proportions rather than stretching.
        fit(aspect:aspect(message),maximum:CGSize(width:min(250*scale,max(1,maximumWidth)),height:130*scale))
    }
}

/// Shared picture and timestamp placement for conversation and long-press
/// preview. No separate colored metadata strip or GIF logo covers the artwork.
struct PixelGIFBubbleContent<Stamp:View>:View{
    let message:Message
    let size:CGSize
    var scale:CGFloat=1
    @ViewBuilder let stamp:()->Stamp
    var body:some View{
        DemoMediaThumbnail(message:message)
            .frame(width:size.width,height:size.height)
            .overlay(alignment:.bottomTrailing){
                LinearGradient(colors:[.clear,.black.opacity(0.46)],startPoint:.top,endPoint:.bottom)
                    .frame(height:min(size.height,31*scale)).allowsHitTesting(false)
                stamp().foregroundStyle(.white)
                    .padding(.trailing,10*scale).padding(.bottom,6*scale)
            }
            .clipShape(RoundedRectangle(cornerRadius:20*scale,style:.continuous))
    }
}

struct PixelGIFBadge:View{
    var fill:Color = .white
    var ink:Color = .black
    var size:CGFloat = 9
    var body:some View{
        Text("GIF").font(.system(size:size,weight:.black)).foregroundStyle(ink)
            .padding(.horizontal,2.5).padding(.vertical,1.5).background(fill,in:RoundedRectangle(cornerRadius:3,style:.continuous))
            .accessibilityLabel("GIF")
    }
}
