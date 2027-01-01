import SwiftUI

/// Artwork redrawn as a vector based on the request icon's two signal arcs
/// and navigation arrow. No reference pixel is embedded in the application.
struct PixelLocationRequestGlyph:View{
    let ink:Color
    var body:some View{
        Canvas{context,size in
            let w=size.width,h=size.height
            func p(_ x:CGFloat,_ y:CGFloat)->CGPoint{CGPoint(x:x*w,y:y*h)}
            var signal=Path()
            signal.move(to:p(0.12,0.34))
            signal.addQuadCurve(to:p(0.72,0.10),control:p(0.26,-0.04))
            signal.move(to:p(0.30,0.40))
            signal.addQuadCurve(to:p(0.62,0.25),control:p(0.40,0.14))
            context.stroke(signal,with:.color(ink),style:StrokeStyle(lineWidth:w*0.075,lineCap:.round,lineJoin:.round))
            var arrow=Path()
            arrow.move(to:p(0.22,0.61))
            arrow.addQuadCurve(to:p(0.23,0.56),control:p(0.17,0.58))
            arrow.addLine(to:p(0.85,0.30))
            arrow.addQuadCurve(to:p(0.93,0.38),control:p(0.96,0.27))
            arrow.addLine(to:p(0.61,0.96))
            arrow.addQuadCurve(to:p(0.51,0.91),control:p(0.53,1.00))
            arrow.addLine(to:p(0.51,0.64))
            arrow.addLine(to:p(0.22,0.61))
            arrow.closeSubpath()
            context.fill(arrow,with:.color(ink))
        }.accessibilityHidden(true)
    }
}

/// Shared display for the actual conversation and its non-interactive peek.
/// All values are proportional to the existing bubble scale and color.
struct PixelLocationRequestBubble<Stamp:View>:View{
    let request:PixelLocationRequestMetadata
    let mine:Bool
    let width:CGFloat
    var scale:CGFloat=1
    let ink:Color
    let secondary:Color
    let cardFill:Color
    var onCancel:(()->Void)?
    @ViewBuilder let stamp:()->Stamp

    private var subtitle:String{
        if request.isCancelled{return "Pedido cancelado"}
        return mine ? "Você pediu a localização de "+request.recipientName+".":"Foi registrada uma solicitação da sua localização."
    }
    var body:some View{
        VStack(spacing:0){
            HStack(alignment:.top,spacing:8*scale){
                ZStack{
                    Circle().fill(Color.black.opacity(0.40))
                    PixelLocationRequestGlyph(ink:request.isCancelled ? .white.opacity(0.48):.white)
                        .frame(width:25*scale,height:25*scale)
                }.frame(width:44*scale,height:44*scale)
                VStack(alignment:.leading,spacing:3*scale){
                    Text("Pedido de localização")
                        .font(.system(size:16*scale,weight:.semibold))
                        .foregroundStyle(ink)
                        .fixedSize(horizontal:false,vertical:true)
                    ChatPeekTextLayout(text:subtitle,font:15*scale,maxContent:max(1,width-76*scale),gap:7*scale,fillsProposal:true){
                        Text(subtitle).font(.system(size:15*scale)).foregroundStyle(secondary)
                            .fixedSize(horizontal:false,vertical:true)
                        stamp()
                    }
                }.frame(maxWidth:.infinity,alignment:.leading)
            }
            .padding(8*scale)
            .background(cardFill,in:RoundedRectangle(cornerRadius:16*scale,style:.continuous))
            .padding(4*scale)
            if mine && !request.isCancelled{
                Rectangle().fill(ink.opacity(0.24)).frame(height:max(0.5,0.8*scale))
                if let onCancel{
                    Button(action:onCancel){
                        Text("Cancelar pedido").font(.system(size:17*scale)).foregroundStyle(ink)
                            .frame(maxWidth:.infinity,minHeight:44*scale).contentShape(Rectangle())
                    }.buttonStyle(.plain)
                        .accessibilityHint("Cancela o pedido registrado localmente")
                }else{
                    Text("Cancelar pedido").font(.system(size:17*scale)).foregroundStyle(ink)
                        .frame(maxWidth:.infinity,minHeight:43*scale)
                }
            }
        }.frame(width:max(1,width))
    }
}
