import Foundation

/// Themes contain only appearance preferences; no chat/account data is exported.
struct PixelTheme: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    var name: String
    var mode: String = "dark"
    var accent: Int = 0x1FC25C
    var sent: Int = 0x783c27
    var received: Int = -1
    var wallpaper: Int = 0
    var photo: Data = Data()
    var brightness: Double = 0.15
    var pattern: Bool = false
    var radius: Double = 20
    var spacing: Double = 4
    var fontSize: Double = 17
    var fontDesign: String = "standard"
    var iconStyle: String = "original"
    static let maxFileBytes = 5 * 1024 * 1024
    static let maxPhotoBytes = 2 * 1024 * 1024
    static let wallpaperColorBase = 0x1000000

    var validated: Bool {
        let title = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return !title.isEmpty && title.count <= 60 &&
            ["dark","light","system"].contains(mode) &&
            (0...0xffffff).contains(accent) && (0...0xffffff).contains(sent) &&
            (-1...0xffffff).contains(received) &&
            (wallpaper == -1 || (0...116).contains(wallpaper) || (Self.wallpaperColorBase...(Self.wallpaperColorBase+0xffffff)).contains(wallpaper)) &&
            photo.count <= Self.maxPhotoBytes && (wallpaper != -1 || !photo.isEmpty) &&
            (0...0.8).contains(brightness) && (8...30).contains(radius) &&
            (2...12).contains(spacing) && (14...23).contains(fontSize) &&
            ["standard","rounded","serif","monospaced"].contains(fontDesign) && ["original","system"].contains(iconStyle)
    }

    static func current(defaults: UserDefaults = .standard) -> PixelTheme {
        func value<T>(_ key: String, _ fallback: T) -> T { defaults.object(forKey: key) as? T ?? fallback }
        let wallpaper: Int = value("pixel.theme.wallpaper",0)
        return PixelTheme(name:"Personalizado",mode:value("pixel.theme.appearance","dark"),accent:value("pixel.theme.appColor",0x1FC25C),
            sent:value("pixel.theme.bubble",0x783c27),received:value("pixel.theme.received",-1),wallpaper:wallpaper,
            photo:wallpaper == -1 ? value("pixel.theme.photo",Data()) : Data(),brightness:value("pixel.theme.brightness",0.15),
            pattern:value("pixel.theme.pattern",false),radius:value("pixel.theme.radius",20.0),
            spacing:value("pixel.theme.spacing",4.0),fontSize:value("pixel.theme.fontSize",17.0),
            fontDesign:value("pixel.theme.fontDesign","standard"),iconStyle:value("pixel.theme.iconStyle","original"))
    }

    @discardableResult func apply(defaults: UserDefaults = .standard) -> Bool {
        guard validated else { return false }
        defaults.set(mode,forKey:"pixel.theme.appearance")
        defaults.set(accent,forKey:"pixel.theme.appColor")
        defaults.set(sent,forKey:"pixel.theme.bubble")
        defaults.set(received,forKey:"pixel.theme.received")
        defaults.set(wallpaper,forKey:"pixel.theme.wallpaper")
        defaults.set(wallpaper == -1 ? photo : Data(),forKey:"pixel.theme.photo")
        defaults.set(brightness,forKey:"pixel.theme.brightness")
        defaults.set(pattern,forKey:"pixel.theme.pattern")
        defaults.set(radius,forKey:"pixel.theme.radius")
        defaults.set(spacing,forKey:"pixel.theme.spacing")
        defaults.set(fontSize,forKey:"pixel.theme.fontSize")
        defaults.set(fontDesign,forKey:"pixel.theme.fontDesign")
        defaults.set(iconStyle,forKey:"pixel.theme.iconStyle")
        defaults.set(id.uuidString,forKey:"pixel.theme.activeID")
        return true
    }
    func matches(_ other: PixelTheme) -> Bool {
        var a = self, b = other
        a.id = b.id; a.name = b.name
        return a == b
    }
    func copied(name: String? = nil) -> PixelTheme {
        var copy = self
        copy.id = UUID()
        copy.name = String((name ?? self.name).prefix(60))
        return copy
    }
    static let presets: [PixelTheme] = [
        PixelTheme(id:UUID(uuidString:"66A8C149-0000-4000-8000-000000000001")!,name:"Noite azul",accent:0x4899FF,sent:0x205994,received:0x242A35,wallpaper:2,brightness:0,pattern:true),
        PixelTheme(id:UUID(uuidString:"66A8C149-0000-4000-8000-000000000002")!,name:"Aurora",accent:0xA391EE,sent:0x5E4494,received:0x2F2C45,wallpaper:Self.wallpaperColorBase+0x211A3D,brightness:0,pattern:true),
        PixelTheme(id:UUID(uuidString:"66A8C149-0000-4000-8000-000000000003")!,name:"Floresta",accent:0x64C8A0,sent:0x166846,received:0x20362F,wallpaper:Self.wallpaperColorBase+0x173C2E,brightness:0,pattern:true),
        PixelTheme(id:UUID(uuidString:"66A8C149-0000-4000-8000-000000000004")!,name:"Areia",mode:"light",accent:0xC78D50,sent:0xEBCD9C,received:0xEEE8DC,wallpaper:Self.wallpaperColorBase+0xD6C7A9,brightness:0,pattern:true),
        PixelTheme(id:UUID(uuidString:"66A8C149-0000-4000-8000-000000000005")!,name:"Rosa noite",accent:0xE696B9,sent:0x974463,received:0x402A36,wallpaper:Self.wallpaperColorBase+0x3A1D30,brightness:0,pattern:true),
        PixelTheme(id:UUID(uuidString:"66A8C149-0000-4000-8000-000000000006")!,name:"Oceano",accent:0x41C2D2,sent:0x16617A,received:0x223645,wallpaper:Self.wallpaperColorBase+0x183746,brightness:0,pattern:true)
    ]
}

struct PixelThemeCollection: Codable, Equatable {
    var created: [PixelTheme] = []
    var saved: Set<UUID> = []
    static let maxThemes = 40
    static func load(from url: URL) throws -> PixelThemeCollection {
        guard FileManager.default.fileExists(atPath:url.path) else { return .init() }
        let result = try JSONDecoder().decode(Self.self,from:Data(contentsOf:url))
        guard result.created.count <= maxThemes, result.created.allSatisfy(\.validated),
              Set(result.created.map(\.id)).count == result.created.count else { throw CocoaError(.fileReadCorruptFile) }
        return result
    }
    func write(to url: URL) throws {
        try FileManager.default.createDirectory(at:url.deletingLastPathComponent(),withIntermediateDirectories:true,attributes:nil)
        try JSONEncoder().encode(self).write(to:url,options:.atomic)
    }
    mutating func upsert(_ theme: PixelTheme) -> Bool {
        guard theme.validated, !PixelTheme.presets.contains(where:{$0.id == theme.id}) else { return false }
        if let i=created.firstIndex(where:{$0.id==theme.id}) { created[i]=theme; return true }
        guard created.count < Self.maxThemes else { return false }
        created.append(theme)
        return true
    }
    mutating func toggleSaved(_ id:UUID) {
        if saved.contains(id){saved.remove(id)}else{saved.insert(id)}
    }
    mutating func remove(_ id:UUID){created.removeAll{$0.id==id};saved.remove(id)}
}
