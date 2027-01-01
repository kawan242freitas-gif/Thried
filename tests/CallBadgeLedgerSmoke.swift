import Foundation
@main struct CallBadgeLedgerSmoke {
    private static func history(_ records:[(UUID,String)])->Data{
        try! JSONSerialization.data(withJSONObject:records.map{["id":$0.0.uuidString,"direction":$0.1,"other":"ignored"]})
    }
    static func main(){
        let a=UUID(),b=UUID(),c=UUID(),d=UUID()
        let before=history([(a,"Perdida"),(b,"Recebida"),(c,"Efetuada")])
        precondition(PixelCallBadgeLedger.count(history:before,seen:Data())==1)
        let read=PixelCallBadgeLedger.seenAfterOpening(history:before)!
        precondition(PixelCallBadgeLedger.count(history:before,seen:read)==0)
        let later=history([(a,"Perdida"),(d,"Perdida"),(b,"Recebida")])
        precondition(PixelCallBadgeLedger.count(history:later,seen:read)==1)
        let readLater=PixelCallBadgeLedger.seenAfterOpening(history:later)!
        precondition(PixelCallBadgeLedger.count(history:later,seen:readLater)==0)
        precondition(PixelCallBadgeLedger.count(history:history([(d,"Perdida")]),seen:readLater)==0)
        precondition(PixelCallBadgeLedger.count(history:Data(),seen:readLater)==0)
        precondition(PixelCallBadgeLedger.seenAfterOpening(history:Data("broken".utf8))==nil)
        print("PASS: missed-only count, persisted read IDs, new records, deletion, empty/malformed history.")
    }
}
