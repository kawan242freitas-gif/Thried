import Foundation

@main struct MarketplaceCatalogSmoke {
    static func main() throws {
        precondition(PixelMarketplaceListing.parsePrice("R$ 1.234,56") == 123456)
        precondition(PixelMarketplaceListing.parsePrice("120.50") == 12050)
        precondition(PixelMarketplaceListing.parsePrice("12,5") == 1250)
        precondition(PixelMarketplaceListing.parsePrice("0") == 0)
        precondition(PixelMarketplaceListing.parsePrice("-10") == nil)
        precondition(PixelMarketplaceListing.parsePrice("5,123") == nil)
        precondition(PixelMarketplaceListing.parsePrice("1.2.300") == nil)
        precondition(PixelMarketplaceListing.parsePrice("999999999999") == nil)

        var catalog = PixelMarketplaceCatalog.demo()
        let first = catalog.listings[0]
        precondition(catalog.listings.count == 4)
        precondition(catalog.listings.allSatisfy(\.validated))
        precondition(catalog.explore(query: "eletronicos").count == 1)
        precondition(catalog.explore(category: .games).count == 1)
        precondition(catalog.explore(condition: .new).count == 1)
        precondition(catalog.explore(cheapest: true).first?.priceCents == 8500)
        precondition(catalog.toggleSaved(first.id))
        precondition(catalog.saved.contains(first.id))
        precondition(!catalog.remove(first.id))
        precondition(!catalog.setSold(first.id, true))

        var own = PixelMarketplaceListing(sellerID: UUID(), sellerName: "Tester", title: "Livro",
            priceCents: 2000, category: .books, condition: .good, description: "Livro de demonstração.",
            photos: [Data([1, 2, 3])], isOwn: true)
        precondition(catalog.publish(own))
        precondition(!catalog.publish(own))
        precondition(!catalog.toggleSaved(own.id))
        precondition(catalog.explore(query: "Livro").contains(where: { $0.id == own.id }))
        own.title = "Livro revisado"
        precondition(catalog.edit(own))
        precondition(catalog.setSold(own.id, true))
        precondition(!catalog.explore().contains(where: { $0.id == own.id }))
        precondition(catalog.setSold(own.id, false))
        precondition(catalog.explore().contains(where: { $0.id == own.id }))

        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let persistence = PixelMarketplacePersistence(url: folder.appendingPathComponent("market.json"))
        try persistence.save(catalog)
        let reloaded = try persistence.load()
        precondition(reloaded == catalog)
        precondition(catalog.remove(own.id))
        precondition(!catalog.listings.contains(where: { $0.id == own.id }))
        // Corruption raises an error, never writes an empty replacement.
        let corrupt = Data("not json".utf8)
        try corrupt.write(to: persistence.url)
        do { _ = try persistence.load(); preconditionFailure("Invalid file must not be replaced") }
        catch {}
        let untouched = try Data(contentsOf: persistence.url)
        precondition(untouched == corrupt)
        print("PASS: local listings, price parsing, search, favourites, edit/sold/delete, persistence and corruption protection")
    }
}
