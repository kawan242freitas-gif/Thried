import Foundation

enum PixelMarketplaceCategory: String, CaseIterable, Codable, Identifiable {
    case electronics = "Eletrônicos", fashion = "Moda", home = "Casa e decoração"
    case games = "Games", sports = "Esportes", books = "Livros", other = "Outros"
    var id: String { rawValue }
}

enum PixelMarketplaceCondition: String, CaseIterable, Codable, Identifiable {
    case new = "Novo", likeNew = "Como novo", good = "Ótimo estado", used = "Usado"
    var id: String { rawValue }
}

struct PixelMarketplaceListing: Codable, Equatable, Identifiable {
    var id = UUID()
    var sellerID: UUID
    var sellerName: String
    var title: String
    var priceCents: Int
    var category: PixelMarketplaceCategory
    var condition: PixelMarketplaceCondition
    var description: String
    var photos: [Data] = []
    var isOwn = false
    var sold = false
    var createdAt = Date()
    var demoAsset: Int? = nil

    static let photoLimit = 3
    static let maxPhotoBytes = 350_000
    static let titleLimit = 70
    static let descriptionLimit = 1000

    var validated: Bool {
        let clean = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let detail = description.trimmingCharacters(in: .whitespacesAndNewlines)
        return !clean.isEmpty && clean.count <= Self.titleLimit &&
            !detail.isEmpty && detail.count <= Self.descriptionLimit &&
            priceCents >= 0 && priceCents <= 1_000_000_000 &&
            !sellerName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            photos.count <= Self.photoLimit &&
            photos.allSatisfy { !$0.isEmpty && $0.count <= Self.maxPhotoBytes } &&
            (demoAsset != nil || !photos.isEmpty)
    }

    var priceText: String {
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "pt_BR")
        formatter.numberStyle = .currency
        formatter.minimumFractionDigits = priceCents % 100 == 0 ? 0 : 2
        formatter.maximumFractionDigits = 2
        return formatter.string(from: NSNumber(value: Double(priceCents) / 100)) ?? "R$ \(priceCents / 100)"
    }

    static func parsePrice(_ input: String) -> Int? {
        var text = input.replacingOccurrences(of: "R$", with: "").filter { !$0.isWhitespace }
        guard !text.isEmpty, text.allSatisfy({ $0.isASCII && ($0.isNumber || $0 == "," || $0 == ".") }) else { return nil }
        if text.contains(",") {
            let parts = text.split(separator: ",", omittingEmptySubsequences: false)
            guard parts.count == 2, parts[1].count <= 2, !parts[1].isEmpty,
                  parts[1].allSatisfy(\.isNumber) else { return nil }
            let whole = parts[0].replacingOccurrences(of: ".", with: "")
            guard !whole.isEmpty, whole.allSatisfy(\.isNumber) else { return nil }
            text = whole + "." + String(parts[1])
        } else if text.contains(".") {
            let parts = text.split(separator: ".", omittingEmptySubsequences: false)
            guard parts.allSatisfy({ !$0.isEmpty && $0.allSatisfy(\.isNumber) }) else { return nil }
            if parts.count > 2 || parts.last?.count == 3 {
                guard parts.dropFirst().allSatisfy({ $0.count == 3 }) else { return nil }
                text = parts.joined()
            } else if parts.count != 2 || (parts.last?.count ?? 3) > 2 { return nil }
        }
        let parts = text.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count <= 2, let amount = Int(parts[0]), amount >= 0, amount <= 10_000_000 else { return nil }
        let fraction: Int
        if parts.count == 2 {
            let tail = String(parts[1])
            guard (1...2).contains(tail.count), let cents = Int(tail) else { return nil }
            fraction = tail.count == 1 ? cents * 10 : cents
        } else { fraction = 0 }
        let cents = amount * 100 + fraction
        return cents <= 1_000_000_000 ? cents : nil
    }
}

struct PixelMarketplaceCatalog: Codable, Equatable {
    var listings: [PixelMarketplaceListing]
    var saved: Set<UUID> = []
    static let ownLimit = 40
    static let maxBytes = 18_000_000

    static let sampleSellerIDs: [UUID] = [
        UUID(uuidString: "E20CB8B0-0000-4000-8000-000000000001")!,
        UUID(uuidString: "E20CB8B0-0000-4000-8000-000000000002")!,
        UUID(uuidString: "E20CB8B0-0000-4000-8000-000000000003")!,
        UUID(uuidString: "E20CB8B0-0000-4000-8000-000000000004")!
    ]

    static func demo() -> Self {
        let examples: [(String, String, Int, PixelMarketplaceCategory, PixelMarketplaceCondition, String)] = [
            ("Marina", "Fone Bluetooth", 12000, .electronics, .good, "Em ótimo estado e funcionando normalmente. Acompanha estojo e cabo de carregamento."),
            ("Rafael", "Controle sem fio", 18000, .games, .used, "Controle conservado para jogos. Consulte os detalhes pelo chat."),
            ("Luiza", "Tênis casual", 15000, .fashion, .new, "Tênis novo, tamanho 40."),
            ("Pedro", "Luminária de mesa", 8500, .home, .likeNew, "Luminária compacta em ótimo estado.")
        ]
        let now = Date()
        return .init(listings: examples.enumerated().map { index, item in
            PixelMarketplaceListing(id: UUID(uuidString: "E20CB8B1-0000-4000-8000-00000000000\(index+1)")!,
                sellerID: sampleSellerIDs[index], sellerName: item.0, title: item.1, priceCents: item.2,
                category: item.3, condition: item.4, description: item.5,
                createdAt: now.addingTimeInterval(Double(-index * 600)), demoAsset: index)
        })
    }

    mutating func publish(_ listing: PixelMarketplaceListing) -> Bool {
        guard listing.isOwn, listing.demoAsset == nil, listing.validated,
              !listings.contains(where: { $0.id == listing.id }),
              listings.filter(\.isOwn).count < Self.ownLimit else { return false }
        listings.insert(listing, at: 0)
        return true
    }

    mutating func edit(_ draft: PixelMarketplaceListing) -> Bool {
        guard draft.isOwn, draft.demoAsset == nil, draft.validated,
              let index = listings.firstIndex(where: { $0.id == draft.id && $0.isOwn }) else { return false }
        var edited = draft
        edited.sellerID = listings[index].sellerID
        edited.createdAt = listings[index].createdAt
        edited.sold = listings[index].sold
        listings[index] = edited
        return true
    }

    mutating func setSold(_ id: UUID, _ sold: Bool) -> Bool {
        guard let index = listings.firstIndex(where: { $0.id == id && $0.isOwn }) else { return false }
        listings[index].sold = sold
        return true
    }

    mutating func remove(_ id: UUID) -> Bool {
        guard listings.contains(where: { $0.id == id && $0.isOwn }) else { return false }
        listings.removeAll { $0.id == id }
        saved.remove(id)
        return true
    }

    mutating func toggleSaved(_ id: UUID) -> Bool {
        guard listings.contains(where: { $0.id == id && !$0.isOwn }) else { return false }
        if saved.contains(id) { saved.remove(id) } else { saved.insert(id) }
        return true
    }

    func explore(query: String = "", category: PixelMarketplaceCategory? = nil,
                 condition: PixelMarketplaceCondition? = nil, cheapest: Bool = false) -> [PixelMarketplaceListing] {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let filtered = listings.filter {
            !$0.sold && (category == nil || $0.category == category) &&
                (condition == nil || $0.condition == condition) &&
                (text.isEmpty || [$0.title, $0.description, $0.category.rawValue, $0.sellerName].contains { value in
                    value.range(of: text, options: [.caseInsensitive, .diacriticInsensitive]) != nil
                })
        }
        return filtered.sorted {
            if cheapest && $0.priceCents != $1.priceCents { return $0.priceCents < $1.priceCents }
            return $0.createdAt > $1.createdAt
        }
    }
}

struct PixelMarketplacePersistence {
    let url: URL
    func load() throws -> PixelMarketplaceCatalog {
        guard FileManager.default.fileExists(atPath: url.path) else { return .demo() }
        let data = try Data(contentsOf: url, options: .mappedIfSafe)
        guard data.count <= PixelMarketplaceCatalog.maxBytes else { throw CocoaError(.fileReadTooLarge) }
        let catalog = try JSONDecoder().decode(PixelMarketplaceCatalog.self, from: data)
        guard catalog.listings.count <= PixelMarketplaceCatalog.ownLimit + 4,
              catalog.listings.allSatisfy(\.validated),
              Set(catalog.listings.map(\.id)).count == catalog.listings.count else { throw CocoaError(.fileReadCorruptFile) }
        return catalog
    }

    func save(_ catalog: PixelMarketplaceCatalog) throws {
        let data = try JSONEncoder().encode(catalog)
        guard data.count <= PixelMarketplaceCatalog.maxBytes else { throw CocoaError(.fileWriteOutOfSpace) }
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url, options: .atomic)
    }
}
