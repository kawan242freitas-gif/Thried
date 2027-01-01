import SwiftUI

/// Versioned, real settings announcements. This registry has no connection
/// to chat messages, unread counts, contacts or remote push notifications.
struct PixelConversationSettingsNotice:Identifiable{
    let id:String
    let title:String
    let detail:String
}
enum PixelConversationSettingsNotices{
    static let storageKey="pixel.settings.conversations.readNotices.v1"
    // Announce the actual new conversation capability delivered by this
    // update. Future genuine settings notices should add a stable new ID.
    static let current:[PixelConversationSettingsNotice]=[
        .init(id:"conversation.inlineVoice.v1",title:"Novo fluxo de mensagens de voz",
              detail:"Grave diretamente na conversa, deslize para travar ou cancelar, pause e ouça a prévia antes de salvar. O áudio continua local nesta versão.")
    ]
    private static func seen(_ data:Data)->Set<String>{
        Set((try? JSONDecoder().decode([String].self,from:data)) ?? [])
    }
    static func pending(in data:Data)->[PixelConversationSettingsNotice]{
        let read=seen(data)
        return current.filter{!read.contains($0.id)}
    }
    static func acknowledge(_ id:String,in data:Data)->Data{
        guard current.contains(where:{$0.id==id}) else{return data}
        var read=seen(data);read.insert(id)
        return (try? JSONEncoder().encode(read.sorted())) ?? data
    }
}
