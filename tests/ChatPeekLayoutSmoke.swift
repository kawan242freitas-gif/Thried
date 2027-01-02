import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif

@main struct ChatPeekLayoutSmoke {
    static func main(){
        // Native viewports include SE, Dynamic Island, landscape and split iPad.
        for (w,h,t,b,side) in [(320,568,20,0,0),(375,667,20,0,0),(393,852,59,34,0),
                                (440,956,62,34,0),(852,393,0,21,59),(507,1194,24,20,0),
                                (1024,1366,24,20,0),(1366,1024,24,20,0)]{
            let size=CGSize(width:w-2*side,height:h-t-b)
            let g=PixelChatPeekGeometry(viewport:size,top:CGFloat(t),bottom:CGFloat(b),
                                        leading:CGFloat(side),trailing:CGFloat(side))
            precondition(g.sourceWidth==CGFloat(w) && g.sourceHeight==CGFloat(h))
            precondition(g.cardWidth<=410.001 && g.scale>0 && g.scale<1)
            precondition(abs(g.cardWidth/CGFloat(w)-g.cardHeight/CGFloat(h))<0.00001)
            precondition(abs(g.cardHeight/g.scale-g.top-g.bottom-size.height)<0.00001)
            precondition(PixelChatPresentationGeometry.bubbleWidth(screenWidth:size.width)*g.scale<=g.cardWidth)
        }

        let kinds=["text","voice","image","photo","video","album","gif","sticker","document",
                   "link","contact","location","liveLocation","locationRequest","poll","event","deleted","call"]
        var chats=[Conversation]()
        for (i,count) in [0,1,2,7,8,9,15,16,17,80,10000].enumerated(){
            let messages=(0..<count).map{index in
                Message(text:"\(i).\(index)",mine:index%3==1,kind:kinds[index%kinds.count])
            }
            var chat=Conversation(title:i==2 ? "Minhas notas":"Conversa \(i)",initials:"C",color:i%5,
                                  group:i%2==0 && i>2,messages:messages)
            chat.archived=i%4==3
            chat.unread=i==2 ? 0 : min(340,count)
            if count==1{chat.unknownSender=true}
            if count>8{chat.pinnedMessageID=messages[1].id}
            chats.append(chat)
            let history=PixelChatHistory(chat.messages,excluding:[],boundary:chat.unreadBoundary)
            let split=history.unreadIndex ?? history.endIndex
            let before=history[..<split].map(\.element.id)
            let after=history[split...].map(\.element.id)
            precondition(before+after==messages.map(\.id))
            precondition(after.first==chat.unreadBoundary?.incomingIDs.first)
            precondition(history.unreadQuantity==(chat.unreadBoundary?.count ?? 0))
            precondition(history.count==count && history.messages==messages)
            for (index,message) in history{
                precondition(message.id==messages[index].id && message.kind==kinds[index%kinds.count])
            }
            let ids=messages.filter{!$0.mine}.map(\.id)
            precondition((chat.unreadBoundary?.incomingIDs ?? [])==Array(ids.suffix(chat.unread)))
            if count==1{
                precondition(chat.shouldShowSafetyReview && chat.unreadBoundary?.incomingIDs.first==messages[0].id)
                chat.trustedSender=true
                precondition(!chat.shouldShowSafetyReview)
            }
            if count==10000{
                precondition(chat.group && chat.unreadBoundary?.count==340)
                let hidden:Set<UUID>=[messages[1].id,messages[count-1].id]
                let filtered=PixelChatHistory(chat.messages,excluding:hidden,boundary:chat.unreadBoundary,captured:true)
                precondition(filtered.unreadQuantity==339)
                let unread=chat.unreadBoundary!
                let removed=PixelChatHistory(chat.messages,excluding:[unread.incomingIDs[0]],boundary:unread,captured:true)
                precondition(removed.unreadAnchor==unread.incomingIDs[1] && removed.unreadQuantity==339)
                precondition(filtered.count==count-2 && filtered[1].element.id==messages[2].id)
                precondition(history.count==count && chat.messages.last==messages.last)
            }
        }
        // Keep the row UUID through a reorder and a message arriving after row creation.
        let id=chats[1].id
        let incoming=Message(text:"mensagem recebida agora",mine:false,kind:"photo")
        chats[1].messages.append(incoming)
        chats[1].unread+=1
        chats.reverse()
        let store=Store(conversations:chats)
        let snapshot=store.conversations
        for i in 0..<500{
            let chat=chats[(i*7)%chats.count]
            let selected=store.chat(chat.id)!
            let history=PixelChatHistory(selected.messages,excluding:[])
            precondition(selected.id==chat.id && history.first?.element.id==chat.messages.first?.id)
            precondition(history.last?.element.id==chat.messages.last?.id)
            if chat.id==id{
                precondition(history.last?.element.id==incoming.id && selected.shouldShowSafetyReview)
                precondition(selected.unreadBoundary?.incomingIDs.count==2)
            }
        }
        precondition(store.chat(UUID())==nil && store.conversations==snapshot)
        print("PASS: 8 viewports, 11 histories through 10,000 rows, 18 kinds, safety, unread, receipt, 500 UUID switches")
    }
}
