import SwiftUI
import UIKit

// A single, aspect-fill crop calculation powers both the live preview and
// the JPEG stored after confirmation. No original photo or metadata is sent.
struct PixelWallpaperCropTransform:Equatable {
    var zoom:CGFloat=1
    var offset:CGSize = .zero
    func scaledSize(image:CGSize,viewport:CGSize)->CGSize {
        guard image.width>0,image.height>0,viewport.width>0,viewport.height>0 else{return .zero}
        let scale=max(viewport.width/image.width,viewport.height/image.height)*min(4,max(1,zoom))
        return CGSize(width:image.width*scale,height:image.height*scale)
    }
    func clamped(image:CGSize,viewport:CGSize)->Self{
        var value=self
        value.zoom=min(4,max(1,zoom.isFinite ? zoom:1))
        let size=value.scaledSize(image:image,viewport:viewport)
        let x=max(0,(size.width-viewport.width)/2),y=max(0,(size.height-viewport.height)/2)
        value.offset=CGSize(width:min(x,max(-x,offset.width.isFinite ? offset.width:0)),
                            height:min(y,max(-y,offset.height.isFinite ? offset.height:0)))
        return value
    }
    func adjusted(image:CGSize,viewport:CGSize,magnification:CGFloat,anchor:UnitPoint,translation:CGSize)->Self{
        let newZoom=min(4,max(1,zoom*magnification))
        let ratio=newZoom/max(1,zoom)
        let x=(anchor.x-0.5)*viewport.width
        let y=(anchor.y-0.5)*viewport.height
        return Self(zoom:newZoom,offset:CGSize(width:x+(offset.width-x)*ratio+translation.width,
                                             height:y+(offset.height-y)*ratio+translation.height))
            .clamped(image:image,viewport:viewport)
    }
    func render(image:UIImage,viewport:CGSize)->Data?{
        guard viewport.width>1,viewport.height>1,image.size.width>0,image.size.height>0 else{return nil}
        let value=clamped(image:image.size,viewport:viewport)
        let size=value.scaledSize(image:image.size,viewport:viewport)
        // Use the same viewport aspect ratio and crop rectangle; brightness
        // remains a separate theme setting, so it is never baked in twice.
        let outputScale=min(1800/max(viewport.width,viewport.height),3)
        let output=CGSize(width:max(1,(viewport.width*outputScale).rounded()),height:max(1,(viewport.height*outputScale).rounded()))
        let format=UIGraphicsImageRendererFormat();format.opaque=true;format.scale=1
        let rendered=UIGraphicsImageRenderer(size:output,format:format).image{ctx in
            ctx.cgContext.setFillColor(UIColor.black.cgColor);ctx.cgContext.fill(CGRect(origin:.zero,size:output))
            let sx=output.width/viewport.width,sy=output.height/viewport.height
            image.draw(in:CGRect(x:(viewport.width/2+value.offset.width-size.width/2)*sx,
                                 y:(viewport.height/2+value.offset.height-size.height/2)*sy,
                                 width:size.width*sx,height:size.height*sy))
        }
        return rendered.jpegData(compressionQuality:0.82)
    }
}

struct PixelPhotoWallpaperSurface:View {
    let image:UIImage
    let brightness:Double
    var parallax:Bool=true
    @Binding var transform:PixelWallpaperCropTransform
    @Binding var viewport:CGSize
    @State private var gestureBase:PixelWallpaperCropTransform?
    var body:some View{
        GeometryReader{geo in
            let current=transform.clamped(image:image.size,viewport:geo.size)
            let size=current.scaledSize(image:image.size,viewport:geo.size)
            ZStack{
                Color.black
                PixelWallpaperParallaxImage(image:image,enabled:parallax,motionViewport:geo.size)
                    .frame(width:size.width,height:size.height)
                    .position(x:geo.size.width/2+current.offset.width,y:geo.size.height/2+current.offset.height)
                    .allowsHitTesting(false)
                Color.black.opacity(brightness).allowsHitTesting(false)
            }
            .frame(width:geo.size.width,height:geo.size.height)
            .clipped().contentShape(Rectangle())
            .gesture(MagnifyGesture(minimumScaleDelta:0.01).simultaneously(with:DragGesture(minimumDistance:6))
                .onChanged{value in
                    let base=gestureBase ?? current
                    if gestureBase==nil{gestureBase=base}
                    transform=base.adjusted(image:image.size,viewport:geo.size,
                        magnification:value.first?.magnification ?? 1,
                        anchor:value.first?.startAnchor ?? .center,
                        translation:value.second?.translation ?? .zero)
                }.onEnded{_ in gestureBase=nil;transform=transform.clamped(image:image.size,viewport:geo.size)})
            .onAppear{viewport=geo.size;transform=current}
            .onChange(of:geo.size){_,size in viewport=size;transform=transform.clamped(image:image.size,viewport:size)}
            .accessibilityLabel("Enquadramento do papel de parede")
            .accessibilityHint("Faça pinça para ampliar ou arraste para posicionar")
            .accessibilityAction(named:Text("Ampliar")){transform.zoom=min(4,transform.zoom+0.25);transform=transform.clamped(image:image.size,viewport:geo.size)}
            .accessibilityAction(named:Text("Reduzir")){transform.zoom=max(1,transform.zoom-0.25);transform=transform.clamped(image:image.size,viewport:geo.size)}
            .accessibilityAction(named:Text("Centralizar")){transform=PixelWallpaperCropTransform()}
        }
    }
}

// The photo-mode brightness control has one vertical glass capsule with a
// white bottom fill, just like the supplied reference. The native setting
// is darkness (0...0.8), so the filled fraction represents visible brightness.
struct PixelPhotoBrightnessSlider:View{
    @Binding var brightness:Double
    var body:some View{
        GeometryReader{geo in
            let fraction=CGFloat(1-min(0.8,max(0,brightness))/0.8)
            ZStack(alignment:.bottom){
                Capsule().fill(.white.opacity(0.24))
                Rectangle().fill(.white).frame(height:geo.size.height*fraction)
                Image(systemName:"sun.max").font(.system(size:19,weight:.medium))
                    .foregroundStyle(fraction>0.22 ? .black:.white).padding(.bottom,15)
            }
            .clipShape(Capsule())
            .overlay{Capsule().strokeBorder(.white.opacity(0.20),lineWidth:1)}
            .contentShape(Capsule())
            .gesture(DragGesture(minimumDistance:0).onChanged{value in
                brightness=0.8*Double(min(1,max(0,value.location.y/max(1,geo.size.height))))
            })
        }.frame(width:50,height:170)
        .accessibilityLabel("Brilho do papel de parede")
        .accessibilityValue("\(Int((1-min(0.8,max(0,brightness))/0.8)*100)) por cento")
        .accessibilityAdjustableAction{direction in
            switch direction{
            case .increment:brightness=max(0,brightness-0.04)
            case .decrement:brightness=min(0.8,brightness+0.04)
            @unknown default:break
            }
        }
    }
}
