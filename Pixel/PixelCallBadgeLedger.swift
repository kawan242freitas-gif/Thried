import Foundation

/// Derive the badge from the existing local call history, not from a fixed
/// count. Seen IDs are stored separately from call records.
enum PixelCallBadgeLedger {
    static let historyKey="pixel.calls.history.demo"
    static let seenKey="pixel.calls.seenMissed.demo.v1"
    private struct Entry:Decodable {
        let id:UUID
        let direction:String
    }
    static func missedIDs(history:Data)->Set<UUID>? {
        guard !history.isEmpty else{return []}
        guard let entries=try? JSONDecoder().decode([Entry].self,from:history) else{return nil}
        return Set(entries.filter{$0.direction=="Perdida"}.map(\.id))
    }
    static func seenIDs(_ data:Data)->Set<UUID> {
        Set((try? JSONDecoder().decode([UUID].self,from:data)) ?? [])
    }
    static func count(history:Data,seen:Data)->Int {
        guard let missed=missedIDs(history:history) else{return 0}
        return missed.subtracting(seenIDs(seen)).count
    }
    static func seenAfterOpening(history:Data)->Data? {
        guard let missed=missedIDs(history:history) else{return nil}
        return try? JSONEncoder().encode(missed.sorted{$0.uuidString<$1.uuidString})
    }
}
