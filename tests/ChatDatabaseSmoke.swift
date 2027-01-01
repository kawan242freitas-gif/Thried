import Foundation

// Stand-ins with the repository's exact structural requirements. The full
// app separately compiles the same repository against real Message/Conversation.
struct Message: Codable, Equatable {
    var id = UUID()
    var text:String
    var attachment:Data? = nil
}
struct Conversation: Codable, Equatable {
    var id = UUID()
    var title:String
    var unread:Int = 0
    var messages:[Message] = []
}
@main struct ChatDatabaseSmoke {
    static func main() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:folder) }
        let url = folder.appendingPathComponent("history.sqlite3")
        let db = try PixelChatDatabase(url:url)
        func loaded() throws -> [Conversation]? { try db.load() }
        let before = try loaded()
        precondition(before == nil)
        let media = Data(repeating: 42,count:1_000_000)
        let original = [Conversation(title:"A",unread:2,messages:[Message(text:"a",attachment:media),Message(text:"b")]),Conversation(title:"B",messages:[Message(text:"c")])]
        // Decode legacy blob first, just as the app does.
        let legacy = try JSONDecoder().decode([Conversation].self,from:JSONEncoder().encode(original))
        let migrated = try db.commit(previous:[],current:legacy)
        let first = try loaded()
        precondition(first == original && migrated.chats == 2 && migrated.messages == 3)
        var read = original; read[0].unread=0
        let marked = try db.commit(previous:original,current:read)
        precondition(marked.chats == 1 && marked.messages == 0)
        let afterRead = try loaded(); precondition(afterRead == read)
        var multi = read; multi[0].messages.append(Message(text:"new A")); multi[1].messages.append(Message(text:"new B"))
        let batch = try db.commit(previous:read,current:multi)
        precondition(batch.messages == 2 && batch.chats == 0)
        var changed = multi;changed[0].messages[1].text="edit";changed[1].messages.removeFirst();changed.swapAt(0,1)
        let edited = try db.commit(previous:multi,current:changed)
        precondition(edited.messages == 1 && edited.deleted == 1)
        let restored = try PixelChatDatabase(url:url).load()
        precondition(restored == changed)
        var invalid = changed;invalid[0].title="must roll back";invalid[1].messages.append(invalid[1].messages[0])
        do{try db.commit(previous:changed,current:invalid);fatalError("duplicate accepted")}catch{}
        let afterRollback = try loaded();precondition(afterRollback == changed)
        let empty = try db.commit(previous:changed,current:[])
        let afterEmpty = try loaded();precondition(empty.deleted == 2 && afterEmpty == [])
        print("PASS: history migration, no media rewrites on read, multi-chat commit, edits/deletes/order, reopen, rollback, and empty history")
    }
}
