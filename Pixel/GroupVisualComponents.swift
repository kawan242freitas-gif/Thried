import SwiftUI

func pixelGroupMemberSubtitle(_ chat:Conversation,conversations:[Conversation])->String{
    let members=chat.groupPreferences?.members ?? []
    let names=members.compactMap{id in conversations.first(where:{$0.id==id})?.title}
    if !names.isEmpty{return (names+["Você"]).joined(separator:", ")}
    if let count=chat.groupPreferences?.communityMemberCount{return "Grupo · \(count) membros"}
    if chat.groupPreferences?.membersKnown==true{return "Você"}
    return "Grupo"
}
struct GroupVideoChevron:View{
    var color:Color=pixelInk
    var body:some View{HStack(spacing:1){
        PixelControlGlyph(name:"video",size:24,color:color)
        Image(systemName:"chevron.down").font(.system(size:9,weight:.semibold)).foregroundStyle(color)
    }.accessibilityHidden(true)}
}
struct GroupMicrophoneGlyph:View{
    var body:some View{
        Canvas{g,b in
            let sx=b.width/24,sy=b.height/26
            func p(_ x:CGFloat,_ y:CGFloat)->CGPoint{CGPoint(x:x*sx,y:y*sy)}
            g.fill(Path(roundedRect:CGRect(x:8*sx,y:2*sy,width:8*sx,height:15*sy),cornerRadius:4*sx),with:.foreground)
            var path=Path();path.move(to:p(5,12));path.addLine(to:p(5,14));path.addQuadCurve(to:p(12,21),control:p(5,21));path.addQuadCurve(to:p(19,14),control:p(19,21));path.addLine(to:p(19,12));path.move(to:p(12,21));path.addLine(to:p(12,25))
            g.stroke(path,with:.foreground,style:StrokeStyle(lineWidth:1.7,lineCap:.round,lineJoin:.round))
        }.accessibilityHidden(true)
    }
}

// Draw the status and square-share controls with the same outline vocabulary
// as the camera/back glyphs. Search reuses the existing custom lens.
struct GroupQuickGlyph:View{
    let icon:String
    var body:some View{
        if icon=="magnifyingglass"{AccountGlyph(icon:.search,size:25)}
        else{
            Canvas{g,b in
                // One uniform coordinate scale preserves circles, curves and
                // stroke width even when the enclosing label is constrained.
                let scale=min(b.width,b.height)/28
                let ox=(b.width-28*scale)/2,oy=(b.height-28*scale)/2
                func p(_ x:CGFloat,_ y:CGFloat)->CGPoint{CGPoint(x:ox+x*scale,y:oy+y*scale)}
                let line=StrokeStyle(lineWidth:1.85*scale,lineCap:.round,lineJoin:.round)
                func stroke(_ path:Path){g.stroke(path,with:.color(pixelInk),style:line)}
                if icon=="group.status"{
                    let center=p(13,15)
                    let inner:CGFloat=6.6*scale
                    stroke(Path(ellipseIn:CGRect(x:center.x-inner,y:center.y-inner,width:inner*2,height:inner*2)))
                    // Independent outer arcs with intentionally round ends;
                    // the plus occupies the upper-right gap rather than
                    // overlapping or being clipped by the outer ring.
                    for (a,z) in [(198.0,277.0),(-10.0,70.0),(87.0,183.0)]{
                        var arc=Path()
                        arc.addArc(center:center,radius:10.7*scale,startAngle:.degrees(a),endAngle:.degrees(z),clockwise:false)
                        stroke(arc)
                    }
                    var plus=Path()
                    plus.move(to:p(22.8,1.9));plus.addLine(to:p(22.8,9.1))
                    plus.move(to:p(19.2,5.5));plus.addLine(to:p(26.4,5.5))
                    stroke(plus)
                }else{
                    // Open-top square with equal corner radii and balanced
                    // shoulders, plus a separately drawn upward share arrow.
                    var box=Path()
                    box.move(to:p(10,9.9));box.addLine(to:p(7.5,9.9))
                    box.addQuadCurve(to:p(4.7,12.7),control:p(4.7,9.9))
                    box.addLine(to:p(4.7,23))
                    box.addQuadCurve(to:p(7.5,25.8),control:p(4.7,25.8))
                    box.addLine(to:p(20.5,25.8))
                    box.addQuadCurve(to:p(23.3,23),control:p(23.3,25.8))
                    box.addLine(to:p(23.3,12.7))
                    box.addQuadCurve(to:p(20.5,9.9),control:p(23.3,9.9))
                    box.addLine(to:p(18,9.9))
                    stroke(box)
                    var arrow=Path()
                    arrow.move(to:p(14,17.7));arrow.addLine(to:p(14,2.3))
                    arrow.move(to:p(10,6.3));arrow.addLine(to:p(14,2.3));arrow.addLine(to:p(18,6.3))
                    stroke(arrow)
                }
            }.accessibilityHidden(true)
        }
    }
}
