import Foundation

@main struct ThemeCollectionSmoke {
    static func main() throws {
        let directory=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer{try? FileManager.default.removeItem(at:directory)}
        let file=directory.appendingPathComponent("themes.json")
        let empty=try PixelThemeCollection.load(from:file); precondition(empty == PixelThemeCollection())
        precondition(PixelTheme.presets.allSatisfy(\.validated))
        var collection=PixelThemeCollection()
        let preset=PixelTheme.presets[0]
        precondition(!collection.upsert(preset))
        var new=preset.copied(name:"Teste")
        new.fontDesign="rounded";new.radius=14;new.spacing=6;new.fontSize=19
        new.received=0x123456
        precondition(collection.upsert(new))
        collection.toggleSaved(preset.id)
        try collection.write(to:file)
        let reloaded=try PixelThemeCollection.load(from:file)
        precondition(reloaded == collection)
        let bytes=try JSONEncoder().encode(new)
        let decoded=try JSONDecoder().decode(PixelTheme.self,from:bytes)
        precondition(decoded == new && decoded.validated)
        let suite="ThriedThemeTest-"+UUID().uuidString
        let defaults=UserDefaults(suiteName:suite)!
        defer {defaults.removePersistentDomain(forName:suite)}
        defaults.set("keep-chat-data",forKey:"unrelated.key")
        precondition(new.apply(defaults:defaults))
        precondition(PixelTheme.current(defaults:defaults).matches(new))
        precondition(defaults.string(forKey:"unrelated.key") == "keep-chat-data")
        var invalid=new;invalid.radius=500
        precondition(!invalid.validated && !invalid.apply(defaults:defaults))
        precondition(PixelTheme.current(defaults:defaults).matches(new))
        var badWallpaper=new;badWallpaper.wallpaper = -1
        precondition(!badWallpaper.validated)
        collection.remove(new.id);precondition(collection.created.isEmpty)
        print("PASS: presets, local theme collection, save/import round trip, applying preferences without chat data changes, validation")
    }
}
