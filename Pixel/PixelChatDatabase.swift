import Foundation
import SQLite3

/// Local, transactional storage. Conversation settings and individual messages
/// are persisted separately, so marking a chat read never rewrites its media.
final class PixelChatDatabase {
    private var db: OpaquePointer?
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()
    private static let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
    struct StorageError: Error { let operation: String }
    struct Changes { var chats = 0; var messages = 0; var deleted = 0 }

    init(url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        var handle: OpaquePointer?
        guard sqlite3_open_v2(url.path, &handle, SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX, nil) == SQLITE_OK else {
            if let handle { sqlite3_close(handle) }
            throw StorageError(operation: "open")
        }
        db = handle
        do {
            try execute("PRAGMA foreign_keys=ON")
            try execute("PRAGMA synchronous=FULL")
            try execute("CREATE TABLE IF NOT EXISTS chat (id TEXT PRIMARY KEY, position INTEGER NOT NULL, payload BLOB NOT NULL)")
            try execute("CREATE TABLE IF NOT EXISTS message (chat_id TEXT NOT NULL REFERENCES chat(id) ON DELETE CASCADE, id TEXT NOT NULL, position INTEGER NOT NULL, payload BLOB NOT NULL, PRIMARY KEY(chat_id,id))")
            try execute("CREATE INDEX IF NOT EXISTS message_order ON message(chat_id, position)")
            try execute("CREATE TABLE IF NOT EXISTS metadata (key TEXT PRIMARY KEY)")
        } catch { sqlite3_close(handle); db=nil; throw error }
    }
    deinit { if let db { sqlite3_close(db) } }
    private func execute(_ sql: String) throws {
        guard sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK else { throw StorageError(operation: sql) }
    }
    private func statement<T>(_ sql: String, _ work: (OpaquePointer) throws -> T) throws -> T {
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else { throw StorageError(operation: sql) }
        defer { sqlite3_finalize(stmt) }
        return try work(stmt)
    }
    private func bind(_ text: String, _ stmt: OpaquePointer, _ index: Int32) throws {
        guard text.withCString({ sqlite3_bind_text(stmt, index, $0, -1, Self.transient) }) == SQLITE_OK else { throw StorageError(operation: "bind text") }
    }
    private func bind(_ data: Data, _ stmt: OpaquePointer, _ index: Int32) throws {
        guard data.count <= Int(Int32.max) else { throw StorageError(operation: "payload size") }
        let result = data.withUnsafeBytes { sqlite3_bind_blob(stmt, index, $0.baseAddress, Int32($0.count), Self.transient) }
        guard result == SQLITE_OK else { throw StorageError(operation: "bind data") }
    }
    private func bind(_ position: Int, _ stmt: OpaquePointer, _ index: Int32) throws {
        guard sqlite3_bind_int64(stmt, index, Int64(position)) == SQLITE_OK else { throw StorageError(operation: "bind index") }
    }
    private func done(_ stmt: OpaquePointer) throws {
        guard sqlite3_step(stmt) == SQLITE_DONE else { throw StorageError(operation: "write") }
    }
    private func rows(_ stmt: OpaquePointer, _ read: () throws -> Void) throws {
        while true {
            let result = sqlite3_step(stmt)
            if result == SQLITE_DONE { return }
            guard result == SQLITE_ROW else { throw StorageError(operation: "read") }
            try read()
        }
    }
    private func text(_ stmt: OpaquePointer, _ column: Int32) throws -> String {
        guard let value = sqlite3_column_text(stmt, column) else { throw StorageError(operation: "missing key") }
        return String(cString: value)
    }
    private func data(_ stmt: OpaquePointer, _ column: Int32) throws -> Data {
        let count = Int(sqlite3_column_bytes(stmt, column))
        guard count > 0, let bytes = sqlite3_column_blob(stmt, column) else { throw StorageError(operation: "missing payload") }
        return Data(bytes: bytes, count: count)
    }

    func load() throws -> [Conversation]? {
        let initialized = try statement("SELECT 1 FROM metadata WHERE key='initialized'") { stmt -> Bool in
            let result = sqlite3_step(stmt)
            if result == SQLITE_ROW { return true }
            guard result == SQLITE_DONE else { throw StorageError(operation: "migration marker") }
            return false
        }
        guard initialized else { return nil }
        var chats: [Conversation] = []
        var indices: [UUID:Int] = [:]
        try statement("SELECT id,payload FROM chat ORDER BY position") { stmt in
            try rows(stmt) {
                let chat = try decoder.decode(Conversation.self, from: data(stmt, 1))
                guard try text(stmt, 0) == chat.id.uuidString, indices[chat.id] == nil, chat.messages.isEmpty else { throw StorageError(operation: "chat identity") }
                indices[chat.id] = chats.count
                chats.append(chat)
            }
        }
        try statement("SELECT chat_id,id,payload FROM message ORDER BY chat_id,position") { stmt in
            try rows(stmt) {
                guard let id = UUID(uuidString: try text(stmt, 0)), let index = indices[id] else { throw StorageError(operation: "message parent") }
                let message = try decoder.decode(Message.self, from: data(stmt, 2))
                guard try text(stmt, 1) == message.id.uuidString else { throw StorageError(operation: "message identity") }
                chats[index].messages.append(message)
            }
        }
        return chats
    }

    /// All changed rows, order changes and deletions commit as one transaction.
    /// Pass an empty previous snapshot for migration from legacy UserDefaults.
    @discardableResult func commit(previous: [Conversation], current: [Conversation]) throws -> Changes {
        var changes = Changes()
        var old: [UUID:(Int,Conversation)] = [:]
        for (index, chat) in previous.enumerated() { old[chat.id] = (index,chat) }
        let currentIDs = Set(current.map(\.id))
        guard currentIDs.count == current.count else { throw StorageError(operation: "duplicate chat") }
        try execute("BEGIN IMMEDIATE")
        do {
            for chat in previous where !currentIDs.contains(chat.id) {
                try statement("DELETE FROM chat WHERE id=?") { stmt in
                    try bind(chat.id.uuidString, stmt, 1); try done(stmt)
                }
                changes.deleted += 1
            }
            for (position, chat) in current.enumerated() {
                let prior = old[chat.id]
                if let prior, prior.0 == position, prior.1 == chat { continue }
                var metadata = chat; metadata.messages = []
                var priorMetadata = prior?.1; priorMetadata?.messages = []
                if priorMetadata != metadata || prior?.0 != position {
                    try statement("INSERT INTO chat(id,position,payload) VALUES(?,?,?) ON CONFLICT(id) DO UPDATE SET position=excluded.position,payload=excluded.payload") { stmt in
                        try bind(chat.id.uuidString, stmt, 1); try bind(position, stmt, 2)
                        try bind(encoder.encode(metadata), stmt, 3); try done(stmt)
                    }
                    changes.chats += 1
                }
                let previousMessages = prior?.1.messages ?? []
                if previousMessages == chat.messages { continue }
                var priorMessages: [UUID:(Int,Message)] = [:]
                for (index,message) in previousMessages.enumerated() { priorMessages[message.id] = (index,message) }
                let ids = Set(chat.messages.map(\.id))
                guard ids.count == chat.messages.count else { throw StorageError(operation: "duplicate message") }
                for message in previousMessages where !ids.contains(message.id) {
                    try statement("DELETE FROM message WHERE chat_id=? AND id=?") { stmt in
                        try bind(chat.id.uuidString, stmt, 1); try bind(message.id.uuidString, stmt, 2); try done(stmt)
                    }
                    changes.deleted += 1
                }
                for (index,message) in chat.messages.enumerated() {
                    if let old = priorMessages[message.id], old.1 == message {
                        if old.0 != index {
                            try statement("UPDATE message SET position=? WHERE chat_id=? AND id=?") { stmt in
                                try bind(index, stmt, 1); try bind(chat.id.uuidString, stmt, 2); try bind(message.id.uuidString, stmt, 3); try done(stmt)
                            }
                        }
                        continue
                    }
                    try statement("INSERT INTO message(chat_id,id,position,payload) VALUES(?,?,?,?) ON CONFLICT(chat_id,id) DO UPDATE SET position=excluded.position,payload=excluded.payload") { stmt in
                        try bind(chat.id.uuidString, stmt, 1); try bind(message.id.uuidString, stmt, 2); try bind(index, stmt, 3)
                        try bind(encoder.encode(message), stmt, 4); try done(stmt)
                    }
                    changes.messages += 1
                }
            }
            try execute("INSERT OR IGNORE INTO metadata(key) VALUES('initialized')")
            try execute("COMMIT")
            return changes
        } catch {
            try? execute("ROLLBACK")
            throw error
        }
    }
}
