import SwiftUI

struct PixelComposerFlightOriginKey:PreferenceKey{
    static var defaultValue:CGRect?=nil
    static func reduce(value:inout CGRect?,nextValue:()->CGRect?){
        if let next=nextValue(),!next.isEmpty,!next.isNull{value=next}
    }
}

struct PixelOutgoingSendState:Identifiable{
    let message:Message
    let globalSource:CGRect
    var id:UUID{message.id}
}

/// Calibrated from a 30 fps native Messages recording: width collapses first
/// towards the trailing edge, then the pill rises and settles into the real
/// bubble. SwiftUI owns rendering; no external app, private API or bitmap.
enum PixelSendFlightGeometry{
    static let duration:TimeInterval=0.50
    private static func sample(_ progress:CGFloat,_ points:[(CGFloat,CGFloat)])->CGFloat{
        let p=min(1,max(0,progress))
        for index in 1..<points.count{
            let a=points[index-1],b=points[index]
            if p<=b.0{
                let t=(p-a.0)/max(0.001,b.0-a.0)
                return a.1+(b.1-a.1)*t
            }
        }
        return points.last?.1 ?? 1
    }
    static func frame(source:CGRect,target:CGRect,progress:CGFloat)->CGRect{
        // The observed pill loses most of its length in the first ~0.18s.
        // Slight compression and rebound during the vertical settling phase.
        let widthProgress=sample(progress,[(0,0),(0.067,0.09),(0.133,0.31),(0.20,0.61),(0.267,0.86),(0.33,1.0),(0.43,1.04),(0.65,1.02),(0.84,1),(1,1)])
        let vertical=sample(progress,[(0,0),(0.13,0.006),(0.20,0.08),(0.27,0.23),(0.34,0.41),(0.40,0.57),(0.47,0.71),(0.54,0.82),(0.60,0.91),(0.70,0.98),(0.84,1.01),(1,1)])
        let right=source.maxX+(target.maxX-source.maxX)*vertical
        let width=max(1,source.width+(target.width-source.width)*widthProgress)
        let height=max(1,source.height+(target.height-source.height)*vertical)
        let centerY=source.midY+(target.midY-source.midY)*vertical
        return CGRect(x:right-width,y:centerY-height/2,width:width,height:height)
    }
}

/// A render-only overlay. The real message is already in local storage and
/// reserves its final layout position; the source text field stays focused.
struct PixelOutgoingSendFlight<Final:View>:View{
    let source:CGRect
    let target:CGRect?
    let text:String
    let font:CGFloat
    var fontDesign:String="standard"
    let fill:Color
    let ink:Color
    let onFinished:()->Void
    @ViewBuilder let final:()->Final
    @State private var start:Date?

    var body:some View{
        TimelineView(.animation(minimumInterval:1.0/60.0)){context in
            let p=CGFloat(min(1,max(0,start.map{context.date.timeIntervalSince($0)/PixelSendFlightGeometry.duration} ?? 0)))
            let destination=target ?? source
            let frame=PixelSendFlightGeometry.frame(source:source,target:destination,progress:p)
            let blend=max(0,min(1,(p-0.76)/0.24))
            ZStack{
                RoundedRectangle(cornerRadius:min(frame.height/2,22),style:.continuous)
                    .fill(fill)
                    .overlay(alignment:.leading){
                        Text(text).font(.system(size:font,design:PixelTheme.fontDesign(fontDesign))).foregroundStyle(ink)
                            .lineLimit(4).padding(.horizontal,12)
                    }
                    .frame(width:frame.width,height:frame.height)
                    .clipped()
                    .position(x:frame.midX,y:frame.midY)
                    .opacity(Double(1-blend))
                if target != nil,p>0.76{
                    // Crossfade to the real tail/text/timestamp at the exact
                    // measured extent and hide the replica at completion.
                    final()
                        .frame(width:destination.width,height:destination.height)
                        .position(x:destination.midX,y:destination.midY)
                        .opacity(Double(blend))
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .task(id:target != nil){
            guard target != nil,start==nil else{return}
            // The first layout pass reserves the final message and, if
            // needed, follows the conversation to the end before flying.
            try? await Task.sleep(for:.milliseconds(28))
            guard !Task.isCancelled else{return}
            start=Date()
            try? await Task.sleep(for:.seconds(PixelSendFlightGeometry.duration+0.025))
            guard !Task.isCancelled else{return}
            onFinished()
        }
        .task{
            // If the destination never materializes (e.g. navigation or
            // an offscreen row), reveal the stored message instead of hiding it.
            try? await Task.sleep(for:.milliseconds(800))
            guard !Task.isCancelled else{return}
            onFinished()
        }
    }
}
