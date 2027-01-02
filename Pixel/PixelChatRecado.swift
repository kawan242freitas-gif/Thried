import Foundation
import CoreGraphics

/// A recado is profile metadata, not a chat-history message. Optional on
/// contact records so old local histories continue decoding unchanged.
struct PixelChatRecado:Codable,Equatable{
    let text:String
    var emoji:String=""
    var expiresAt:Date?=nil

    var display:String{
        let message=text.trimmingCharacters(in:.whitespacesAndNewlines)
        let symbol=emoji.trimmingCharacters(in:.whitespacesAndNewlines)
        return [symbol,message].filter{!$0.isEmpty}.joined(separator:" ")
    }
    func isActive(at now:Date)->Bool{
        !text.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty &&
        (expiresAt.map{$0>now} ?? true)
    }
    static func own(text:String,emoji:String,expiry:Double)->Self?{
        // The old default placeholder is not an actual published recado.
        guard !(expiry<=0 && text=="Disponível") else{return nil}
        let recado=Self(text:text,emoji:emoji,expiresAt:expiry>0 ? Date(timeIntervalSince1970:expiry):nil)
        return recado.text.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty ? nil:recado
    }
    /// Used ONLY for the explicitly labelled, local incoming-message demo.
    static let demo=Self(text:"Dormindo",emoji:"😴")
}

// The visible artwork is anchored to the avatar, not to the screen's
// left edge. The unread/back badge may change the avatar's actual position.
struct PixelChatRecadoPlacement:Equatable{
    let origin:CGPoint
    let capsuleWidth:CGFloat
    let capsuleHeight:CGFloat
    let dot:CGPoint
    let middle:CGPoint
    init(avatar:CGRect,viewportWidth:CGFloat,desiredWidth:CGFloat,height:CGFloat=31){
        let left=min(max(8,avatar.minX-16),max(8,viewportWidth-64))
        origin=CGPoint(x:left,y:avatar.maxY+6)
        capsuleWidth=max(48,min(desiredWidth,viewportWidth-left-12))
        capsuleHeight=max(31,height)
        dot=CGPoint(x:avatar.minX+8,y:avatar.maxY-3)
        middle=CGPoint(x:avatar.minX+2,y:avatar.maxY+6)
    }
    var capsuleCenter:CGPoint{
        CGPoint(x:origin.x+capsuleWidth/2,y:origin.y+capsuleHeight/2)
    }
    var expansionAnchor:CGFloat{
        min(1,max(0,(middle.x-origin.x)/capsuleWidth))
    }
}
