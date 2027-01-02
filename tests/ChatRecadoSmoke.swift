import Foundation
import CoreGraphics

@main struct ChatRecadoSmoke{
    static func main() throws{
        let now=Date(timeIntervalSince1970:1000)
        let active=PixelChatRecado(text:" Dormindo ",emoji:"😴",expiresAt:now.addingTimeInterval(1))
        precondition(active.display=="😴 Dormindo")
        precondition(active.isActive(at:now) && !active.isActive(at:now.addingTimeInterval(1)))
        precondition(!PixelChatRecado(text:" ",emoji:"😴").isActive(at:now))
        precondition(PixelChatRecado.own(text:"Disponível",emoji:"",expiry:0)==nil)
        precondition(PixelChatRecado.own(text:"",emoji:"😴",expiry:1200)==nil)
        precondition(PixelChatRecado.own(text:"Disponível",emoji:"",expiry:1200)?.isActive(at:now)==true)
        let encoded=try JSONEncoder().encode(active)
        let decoded=try JSONDecoder().decode(PixelChatRecado.self,from:encoded)
        precondition(decoded==active)
        let avatar=CGRect(x:73,y:61,width:36,height:36)
        let place=PixelChatRecadoPlacement(avatar:avatar,viewportWidth:393,desiredWidth:115)
        precondition(place.origin==CGPoint(x:57,y:103))
        precondition(place.dot==CGPoint(x:81,y:94))
        precondition(place.middle==CGPoint(x:75,y:103))
        precondition(place.capsuleHeight==31 && place.capsuleWidth==115)
        precondition(place.expansionAnchor>0 && place.expansionAnchor<0.3)
        let moved=PixelChatRecadoPlacement(avatar:avatar.offsetBy(dx:28,dy:0),viewportWidth:393,desiredWidth:115)
        precondition(moved.origin.x-place.origin.x==28 && moved.dot.x-place.dot.x==28)
        let long=PixelChatRecadoPlacement(avatar:avatar,viewportWidth:320,desiredWidth:500,height:48)
        precondition(long.origin.x+long.capsuleWidth<=308 && long.capsuleHeight==48)
        print("PASS: real recado data, expiration, old placeholder, Codable, precise avatar anchors, three fixed components and safe widths.")
    }
}
