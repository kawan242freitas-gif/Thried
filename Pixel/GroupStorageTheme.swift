import SwiftUI
import PhotosUI
import UIKit
import ImageIO

// Only media/document message records belonging to this group are listed.
// There is no file server: illustrative attachment sizes are not counted as
// actual bytes on disk. The number shown is the encoded local message size.
private struct GroupStoredMedia: Identifiable {
    let message: Message
    var id: UUID { message.id }
    let bytes: Int64
    init(message:Message) {
        self.message=message
        self.bytes=Int64((try? JSONEncoder().encode(message).count) ?? 0)+Int64(message.allVideoMedia.reduce(0){$0+$1.bytes})
    }
    var kind: String { message.kind ?? (message.documentMetadata == nil ? "photo" : "document") }
    var isDocument: Bool { ["document","file"].contains(kind) || message.documentMetadata != nil }
    var isAudio: Bool { ["voice","audio"].contains(kind) }
    var name: String {
        let title = message.documentMetadata?.fileName ?? chatMessageSnippet(message)
        return title.isEmpty ? (isAudio ? "Áudio" : isDocument ? "Documento" : "Mídia") : title
    }
    var duration: String? {
        guard let duration = message.duration, duration >= 0 else { return nil }
        return String(format:"%d:%02d",duration/60,duration%60)
    }
    static func accepts(_ message: Message) -> Bool {
        message.documentMetadata != nil ||
        ["document","file","photo","image","video","gif","album","sticker","voice","audio"].contains(message.kind ?? "")
    }
}

private enum GroupStorageSort: String, CaseIterable {
    case size = "Tamanho"
    case recent = "Mais recente"
    case oldest = "Mais antiga"

    var menuLabel: String { self == .size ? "Maior" : rawValue }
}

struct GroupStorageView: View {
    @EnvironmentObject private var model: PixelStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.pixelAccent) private var pixelGreen
    let id: UUID
    @State private var mediaTabBarToken=UUID()
    @State private var sort = GroupStorageSort.size
    @State private var selecting = false
    @State private var selected = Set<UUID>()
    @State private var preview: GroupStoredMedia?
    @State private var confirmation = false
    @State private var headerHeight: CGFloat = 54
    @State private var scrollOffset:CGFloat=0

    private var chat: Conversation? {
        guard let conversation = model.chat(id) else { return nil }
        return conversation
    }
    private var items: [GroupStoredMedia] {
        (chat?.messages ?? []).filter(GroupStoredMedia.accepts).map{ GroupStoredMedia(message:$0) }
    }
    private var ordered: [GroupStoredMedia] {
        items.sorted { a,b in
            switch sort {
            case .size:
                if a.bytes != b.bytes { return a.bytes > b.bytes }
                return a.message.date > b.message.date
            case .recent: return a.message.date > b.message.date
            case .oldest: return a.message.date < b.message.date
            }
        }
    }
    private var totalBytes: Int64 { items.reduce(0){$0+$1.bytes} }
    private var activeSelection: Set<UUID> { selected.intersection(Set(items.map(\.id))) }
    private func format(_ bytes:Int64)->String { ByteCountFormatter.string(fromByteCount:bytes,countStyle:.file) }

    var body: some View {
        GeometryReader { geo in
            let top = geo.safeAreaInsets.top
            let bottom = geo.safeAreaInsets.bottom
            let side = max(1,(geo.size.width-4)/3)
            ZStack(alignment:.top) {
                pixelBackground.ignoresSafeArea()
                ScrollView {
                    VStack(alignment:.leading,spacing:0) {
                        Color.clear.frame(height:top+headerHeight+5)
                            .background{GeometryReader{g in
                                Color.clear.preference(key:PixelOffsetKey.self,value:-g.frame(in:.named("group-storage-scroll")).minY)
                            }}
                        Text(sort.rawValue).font(.subheadline.weight(.medium))
                            .foregroundStyle(pixelMuted)
                            .padding(.horizontal,16).padding(.vertical,10)
                            .accessibilityAddTraits(.isHeader)
                        if items.isEmpty {
                            ContentUnavailableView("Nenhum item armazenado",
                                systemImage:"photo.on.rectangle",
                                description:Text("As mídias e os documentos locais desta conversa aparecerão aqui."))
                                .frame(minHeight:max(150,geo.size.height*0.45))
                        } else {
                            LazyVGrid(columns:Array(repeating:GridItem(.fixed(side),spacing:2),count:3),spacing:2) {
                                ForEach(ordered) { item in
                                    Button {
                                        if selecting {
                                            if selected.contains(item.id){selected.remove(item.id)}
                                            else{selected.insert(item.id)}
                                        }else{preview=item}
                                    } label: {
                                        GroupStorageTile(item:item,
                                            selecting:selecting,isSelected:selected.contains(item.id))
                                            .frame(width:side,height:side)
                                    }.buttonStyle(.plain)
                                    .accessibilityLabel(item.name+", "+format(item.bytes))
                                    .accessibilityAddTraits(selected.contains(item.id) ? .isSelected : [])
                                }
                            }
                        }
                        AccountNote(text:"Tamanho aproximado dos registros locais. As mídias de demonstração não contêm arquivos originais.",centered:true)
                            .padding(.horizontal,16).padding(.top,18)
                        Color.clear.frame(height:bottom+80)
                    }
                }
                .coordinateSpace(name:"group-storage-scroll")
                .scrollIndicators(.hidden)
                .scrollClipDisabled()
                .scrollBounceBehavior(.always,axes:.vertical)
                .modifier(PixelAccountScrollTracking(offset:$scrollOffset))
                VStack(spacing:0) {
                    Color.clear.frame(height:top)
                    AccountHeader(title:selecting ? "\(activeSelection.count) selecionado(s)" : (chat?.title ?? "Grupo"),
                                  left:selecting ? .close:.back,leftLabel:selecting ? "Cancelar":"Voltar",
                                  action:{if selecting{finishSelection()}else{dismiss()}}) {
                        if selecting { AccountPill(text:"Concluir",action:finishSelection) }
                        else {
                            AccountPill(text:"Selecionar"){selecting=true}
                                .disabled(items.isEmpty).opacity(items.isEmpty ? 0.4:1)
                        }
                    }.background {
                        GeometryReader { inner in
                            Color.clear.preference(key:AccountHeaderHeightKey.self,value:inner.size.height)
                        }
                    }
                }
                .background {
                    PixelScrollHeaderBackdrop(offset:scrollOffset)
                }
                VStack(spacing:0) {
                    Spacer(minLength:0)
                    // Only the individual floating glass controls remain.
                    // Keep the media grid continuously visible underneath.
                    footer.padding(.top,18).padding(.bottom,bottom+10)
                }.frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.bottom)
            }.ignoresSafeArea(edges:[.top,.bottom])
            .onPreferenceChange(AccountHeaderHeightKey.self){headerHeight=$0}
        }
        .toolbar(.hidden,for:.navigationBar).toolbar(.hidden,for:.tabBar)
        .onAppear{model.setMediaScreenVisible(mediaTabBarToken,true)}
        .onDisappear{model.setMediaScreenVisible(mediaTabBarToken,false)}
        .sheet(item:$preview){ item in previewSheet(item) }
        .confirmationDialog("Apagar \(activeSelection.count) item(ns)?",isPresented:$confirmation,titleVisibility:.visible) {
            Button("Apagar itens locais",role:.destructive) {
                for messageID in activeSelection { model.removeMessage(messageID,from:id) }
                finishSelection()
            }
            Button("Cancelar",role:.cancel){}
        } message: {
            Text("Apenas as mensagens selecionadas deste grupo serão removidas do Pixel neste dispositivo. As fotos do iPhone e os demais grupos não serão alterados.")
        }
        .onChange(of:chat == nil){_,missing in if missing{dismiss()}}
    }
    private func finishSelection(){ selecting=false;selected.removeAll() }
    private var footer: some View {
        ZStack {
            if !selecting {
                Text(format(totalBytes)).font(.system(size:16,weight:.semibold))
                    .padding(.horizontal,18).frame(minHeight:44)
                    .pixelGlass(Capsule())
                    .accessibilityLabel("Dados locais: "+format(totalBytes))
            }
            HStack(spacing:12) {
                if selecting {
                    AccountPill(text:activeSelection.count==items.count ? "Desmarcar todos":"Selecionar todos"){
                        selected = activeSelection.count==items.count ? []:Set(items.map(\.id))
                    }.disabled(items.isEmpty)
                    Spacer(minLength:4)
                    PixelRoundButton(icon:"trash",color:.red,label:"Apagar selecionados"){confirmation=true}
                        .disabled(activeSelection.isEmpty).opacity(activeSelection.isEmpty ? 0.45:1)
                } else {
                    Menu {
                        ForEach(GroupStorageSort.allCases,id:\.rawValue){choice in
                            Button { sort=choice } label: {
                                if sort==choice { Label(choice.menuLabel,systemImage:"checkmark") }
                                else { Text(choice.menuLabel) }
                            }
                        }
                    } label: {
                        AccountGlyph(icon:.data,size:23).frame(width:44,height:44)
                            .pixelGlass(Circle(),interactive:true)
                    }.accessibilityLabel("Ordenar mídia")
                    Spacer(minLength:0)
                }
            }
        }.padding(.horizontal,20)
    }
    @ViewBuilder private func previewSheet(_ item:GroupStoredMedia)->some View {
        if item.message.isMediaAlbum{PixelAlbumViewer(message:item.message)}else{
        VStack(spacing:16) {
            AccountHeader(title:item.name,left:.close,leftLabel:"Fechar",action:{preview=nil}){EmptyView()}
                .padding(.top,12)
            if let movie=item.message.videoMedia{PixelMoviePlayer(media:movie,autoplay:true)}
            else{GroupStorageTile(item:item,selecting:false,isSelected:false)
                .aspectRatio(1,contentMode:.fit).frame(maxWidth:320).clipShape(RoundedRectangle(cornerRadius:20))}
            if let reportedBytes=item.message.documentMetadata?.bytes {
                Text("Tamanho informado do documento: "+format(Int64(max(0,reportedBytes))))
                    .font(.footnote).foregroundStyle(pixelMuted)
            }
            Text("Registro local: "+format(item.bytes)).font(.footnote)
            AccountNote(text:item.message.videoMedia != nil ? "Vídeo armazenado localmente.":"Prévia ilustrativa. O arquivo original não está armazenado neste protótipo.",centered:true)
            Spacer(minLength:12)
        }.padding(16).background(accountSheetBackground)
            .presentationDetents([.large]).presentationCornerRadius(38)
            .presentationDragIndicator(.hidden)
        }
    }
}

private struct GroupStorageTile: View {
    let item: GroupStoredMedia
    let selecting: Bool
    let isSelected: Bool
    @Environment(\.pixelAccent) private var pixelGreen
    var body: some View {
        GeometryReader { geometry in
            let side = min(geometry.size.width,geometry.size.height)
            ZStack {
                if item.isDocument || item.isAudio {
                    LinearGradient(colors:[Color(white:0.25),Color(white:0.38),Color(white:0.19)], startPoint:.topLeading,endPoint:.bottomTrailing)
                    Image(systemName:item.isAudio ? "waveform" : "doc.fill")
                        .font(.system(size:max(28,side*0.39),weight:.regular))
                        .foregroundStyle(pixelInk)
                        .shadow(color:.black.opacity(0.22),radius:3)
                } else {
                    DemoMediaThumbnail(message:item.message)
                }
                LinearGradient(colors:[.black.opacity(0.47),.clear,.clear,.black.opacity(0.54)],startPoint:.top,endPoint:.bottom)
                VStack(spacing:0) {
                    Text(ByteCountFormatter.string(fromByteCount:item.bytes,countStyle:.file))
                        .font(.system(size:12,weight:.medium)).lineLimit(1)
                        .minimumScaleFactor(0.75).frame(maxWidth:.infinity,alignment:.trailing)
                    Spacer(minLength:0)
                    HStack(spacing:4) {
                        if item.isDocument || item.isAudio {
                            Text(item.name).lineLimit(1).truncationMode(.middle)
                        } else if item.kind=="video" {
                            Image(systemName:"video.fill").font(.system(size:12))
                            if let duration=item.duration { Text(duration) }
                        } else if item.kind=="gif" {
                            PixelGIFBadge()
                        } else if item.message.isLivePhoto {
                            DemoLivePhotoBadge()
                        }
                        Spacer(minLength:0)
                        if selecting {
                            ZStack {
                                Circle().fill(isSelected ? pixelGreen : .black.opacity(0.24))
                                Circle().strokeBorder(pixelInk.opacity(0.9),lineWidth:1.5)
                                if isSelected { Image(systemName:"checkmark").font(.system(size:12,weight:.bold)).foregroundStyle(.black) }
                            }.frame(width:23,height:23)
                        }
                    }.font(.system(size:12,weight:.medium)).lineLimit(1)
                }.padding(6).foregroundStyle(pixelInk)
                if isSelected { Rectangle().strokeBorder(pixelGreen,lineWidth:3).allowsHitTesting(false) }
            }.frame(width:geometry.size.width,height:geometry.size.height).clipped()
        }.accessibilityHidden(true)
    }
}

// The resolution chain is per-field: an unset group option inherits the global
// preference, while edits write only to this group and never update @AppStorage.
private struct GroupThemeValues {
    var wallpaper: Int
    var bubble: Int
    var photo: Data
    var brightness: Double
    var pattern: Bool
    var parallax: Bool
}

private struct GroupThemeDefaults: DynamicProperty {
    @AppStorage("pixel.theme.wallpaper") private var wallpaper = 0
    @AppStorage("pixel.theme.bubble") private var bubble = 0x783c27
    @AppStorage("pixel.theme.photo") private var photo = Data()
    @AppStorage("pixel.theme.brightness") private var brightness = 0.15
    @AppStorage("pixel.theme.pattern") private var pattern = false
    @AppStorage("pixel.theme.parallax") private var parallax = true

    func resolving(_ prefs: DemoGroupPreferences) -> GroupThemeValues {
        let effectiveWallpaper = prefs.themeWallpaper ?? wallpaper
        let effectivePhoto = prefs.themeWallpaper == nil ? photo : (prefs.themePhoto ?? Data())
        return GroupThemeValues(wallpaper:effectiveWallpaper,bubble:prefs.themeBubble ?? bubble,
                                photo:effectiveWallpaper == -1 ? effectivePhoto : Data(),
                                brightness:prefs.themeBrightness ?? brightness,pattern:prefs.themePattern ?? pattern,
                                parallax:prefs.themeParallax ?? parallax)
    }
}

@MainActor private func modifyGroupTheme(_ model: PixelStore, id: UUID,
                                         _ action: (inout DemoGroupPreferences)->Void) {
    guard let conversation=model.chat(id),conversation.group else{return}
    var preferences=conversation.groupPreferences ?? DemoGroupPreferences()
    action(&preferences)
    model.setGroupPreferences(id,preferences)
}

private struct GroupThemePreviewRequest: Identifiable {
    let id = UUID()
    let choice: Int
    var photo = Data()
}

struct GroupChatThemeView: View {
    @EnvironmentObject private var model: PixelStore
    let id: UUID
    private var defaults = GroupThemeDefaults()
    @State private var preview: GroupThemePreviewRequest?
    @State private var morphMenu=false
    private var prefs:DemoGroupPreferences { model.chat(id)?.groupPreferences ?? DemoGroupPreferences() }
    private var current:GroupThemeValues { defaults.resolving(prefs) }
    private var color:Binding<Int> {
        Binding(get:{current.bubble},set:{value in modifyGroupTheme(model,id:id){$0.themeBubble=value}})
    }
    var body: some View {
        AccountPage("Tema da conversa",right:{
            PixelMorphMenuPlaceholder()
        }) {
            HStack(spacing:35) {
                NavigationLink { AccountBubblePalette(selection:color).modifier(PixelGroupTabHidden()) } label: {
                    VStack {
                        AccountGlyph(icon:.chat,color:appearanceColor(current.bubble),size:35)
                            .frame(width:57,height:46).pixelGlass(Capsule(),interactive:true)
                        Text("Balão de conversa").font(.system(size:12))
                    }
                }.buttonStyle(.plain)
                NavigationLink { GroupWallpaperThemeView(id:id).modifier(PixelGroupTabHidden()) } label:{
                    VStack {
                        PixelWallpaper(choice:current.wallpaper,imageData:current.photo,brightness:current.brightness,pattern:current.pattern)
                            .frame(width:24,height:29).clipShape(RoundedRectangle(cornerRadius:4))
                            .frame(width:57,height:46).pixelGlass(Capsule(),interactive:true)
                        Text("Papel de parede").font(.system(size:12))
                    }
                }.buttonStyle(.plain)
            }.frame(maxWidth:.infinity).padding(.vertical,20)
            AccountNote(text:"Somente você pode ver esse tema.",centered:true)
            ForEach([("Em destaque",[0,1,2,3,4]),("Natureza",[5,6,8,0]),("Urbano",[7]),("Live",PixelLiveWallpaperCatalog.ids),("Mínimo",[20,21,22,23]),("Doodle",[30,31,32,33]),("Edições especiais",pixelSpecialWallpaperIDs)],id:\.0) { title,items in
                VStack(spacing:0) {
                    AccountSectionLabel(title:title)
                    AccountCard {
                        ScrollView(.horizontal) {
                            HStack(spacing:12) {
                                ForEach(items,id:\.self){choice in
                                    Button{preview=GroupThemePreviewRequest(choice:choice)}label:{
                                        ThemeTile(choice:choice,bubble:choice==0 ? current.bubble:bubblePalette[choice%bubblePalette.count],
                                                  selected:current.wallpaper==choice,showBubble:true)
                                    }.buttonStyle(.plain).accessibilityLabel("Tema \(choice+1)")
                                }
                            }.padding(16)
                        }.scrollIndicators(.hidden)
                    }
                }.padding(.top,26)
            }
        }.pixelAccountResetMenu(expanded:$morphMenu){PixelMorphMenuRow(title:"Redefinir tema"){
                morphMenu=false
                modifyGroupTheme(model,id:id){$0.themeBubble=nil;$0.themeWallpaper=nil;$0.themeBrightness=nil;$0.themePattern=nil;$0.themeParallax=nil;$0.themePhoto=nil}
            }
        }.sheet(item:$preview){request in
            GroupThemePreview(id:id,request:request,chooseBubble:true)
        }
    }
}

private struct GroupWallpaperThemeView: View {
    @EnvironmentObject private var model: PixelStore
    @Environment(\.pixelAccent) private var pixelGreen
    let id: UUID
    private var defaults = GroupThemeDefaults()
    @State private var preview: GroupThemePreviewRequest?
    @State private var morphMenu=false
    @State private var picker: PhotosPickerItem?
    @State private var loading = false
    @State private var failed = false
    private var current:GroupThemeValues { defaults.resolving(model.chat(id)?.groupPreferences ?? DemoGroupPreferences()) }
    var body: some View {
        AccountPage("Papel de parede",right:{
            PixelMorphMenuPlaceholder()
        }) {
            HStack(spacing:55) {
                PhotosPicker(selection:$picker,matching:.images) {
                    VStack {
                        Image(systemName:"photo.on.rectangle").font(.system(size:26)).foregroundStyle(pixelGreen)
                            .frame(width:57,height:46).pixelGlass(Capsule(),interactive:true)
                        Text("Fotos").font(.system(size:13))
                    }
                }.buttonStyle(.plain).disabled(loading)
                NavigationLink{GroupSolidThemeView(id:id).modifier(PixelGroupTabHidden())}label:{
                    VStack {
                        Circle().fill(LinearGradient(colors:[.cyan,.blue],startPoint:.topTrailing,endPoint:.bottomLeading))
                            .frame(width:28,height:28).frame(width:57,height:46).pixelGlass(Capsule(),interactive:true)
                        Text("Cor").font(.system(size:13))
                    }
                }.buttonStyle(.plain)
            }.frame(maxWidth:.infinity).padding(.vertical,20)
            if loading { ProgressView("Carregando foto…").frame(maxWidth:.infinity).padding(.vertical,10) }
            AccountSectionLabel(title:"Em destaque").padding(.top,20)
            AccountCard {
                LazyVGrid(columns:[GridItem(.adaptive(minimum:89),spacing:8)],spacing:12) {
                    ForEach(0..<6){choice in tile(choice)}
                }.padding(12)
            }
            ForEach([("Live",PixelLiveWallpaperCatalog.ids),("Natureza",[5,0,6,8]),("Urbano",[7]),("Vibrante",[4,8,3]),("Degradê",[4,5,1])],id:\.0) { title,items in
                VStack(spacing:0) {
                    AccountSectionLabel(title:title)
                    AccountCard {
                        ScrollView(.horizontal) {
                            HStack(spacing:12){ForEach(items,id:\.self){choice in tile(choice)}}.padding(16)
                        }.scrollIndicators(.hidden)
                    }
                }.padding(.top,26)
            }
            AccountNote(text:"Somente você pode ver esse tema.",centered:true).padding(.top,12)
        }
        .pixelAccountResetMenu(expanded:$morphMenu,multiline:true){PixelMorphMenuRow(title:"Redefinir papel de parede"){
                morphMenu=false
                modifyGroupTheme(model,id:id){$0.themeWallpaper=nil;$0.themePhoto=nil;$0.themePattern=nil;$0.themeParallax=nil;$0.themeBrightness=nil}
            }
        }
        .sheet(item:$preview,onDismiss:{picker=nil}){request in GroupThemePreview(id:id,request:request,chooseBubble:false)}
        .task(id:picker) {
            guard let item=picker else{return}
            loading=true
            defer{loading=false}
            do {
                guard let bytes=try await item.loadTransferable(type:Data.self),let image=wallpaperJPEG(bytes) else{
                    if !Task.isCancelled{failed=true};return
                }
                guard !Task.isCancelled else{return}
                preview=GroupThemePreviewRequest(choice:-1,photo:image)
            } catch { if !Task.isCancelled{failed=true} }
        }
        .alert("Não foi possível abrir a foto",isPresented:$failed){Button("OK",role:.cancel){picker=nil}}
    }
    private func tile(_ choice:Int)->some View {
        Button {preview=GroupThemePreviewRequest(choice:choice)} label:{
            ThemeTile(choice:choice,bubble:current.bubble,selected:current.wallpaper==choice,showBubble:false)
        }.buttonStyle(.plain).accessibilityLabel("Papel de parede \(choice+1)")
    }
}

private struct GroupSolidThemeView: View {
    @EnvironmentObject private var model: PixelStore
    let id: UUID
    private var defaults=GroupThemeDefaults()
    @State private var preview:GroupThemePreviewRequest?
    private var current:GroupThemeValues {defaults.resolving(model.chat(id)?.groupPreferences ?? DemoGroupPreferences())}
    var body:some View {
        AccountPage("Cor sólida",right:{EmptyView()}) {
            LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:12),count:3),spacing:12) {
                ForEach(wallpaperPalette.indices,id:\.self){index in
                    Button {preview=GroupThemePreviewRequest(choice:100+index)} label:{
                        RoundedRectangle(cornerRadius:16).fill(appearanceColor(wallpaperPalette[index]))
                            .aspectRatio(0.56,contentMode:.fit)
                            .overlay(alignment:.bottom){if current.wallpaper==100+index{
                                Image(systemName:"checkmark.circle.fill").foregroundStyle(pixelInk).font(.title2).padding(10)
                            }}
                    }.buttonStyle(.plain).accessibilityLabel("Cor \(index+1)")
                }
            }.padding(.vertical,16)
        }.sheet(item:$preview){request in GroupThemePreview(id:id,request:request,chooseBubble:false)}
    }
}

private struct GroupThemePreview: View {
    @EnvironmentObject private var model:PixelStore
    let id: UUID
    let request:GroupThemePreviewRequest
    let chooseBubble:Bool
    @State private var croppedPhoto:Data?
    private var defaults=GroupThemeDefaults()
    private var current:GroupThemeValues {defaults.resolving(model.chat(id)?.groupPreferences ?? DemoGroupPreferences())}
    var body:some View {
        ThemePreview(initial:request.choice,chooseBubble:chooseBubble,photo:request.photo,
                     startingBubble:chooseBubble && request.choice != 0 && request.choice != current.wallpaper
                     ? bubblePalette[max(0,request.choice)%bubblePalette.count] : current.bubble,
                     startingBrightness:current.brightness,startingPattern:current.pattern,startingParallax:current.parallax,
                     scopeNote:"Somente você pode ver esse tema.",onPhotoCommit:{croppedPhoto=$0}) { wallpaper,bubble,brightness,pattern,parallax in
            modifyGroupTheme(model,id:id){
                $0.themeWallpaper=wallpaper;$0.themeBrightness=brightness;$0.themePattern=pattern;$0.themeParallax=parallax
                $0.themePhoto=wallpaper == -1 ? (croppedPhoto ?? request.photo) : nil
                if chooseBubble || wallpaper == -1{$0.themeBubble=bubble}
            }
        }
    }
}

// Only an explicitly chosen photo is loaded. The original asset is never
// persisted: normalize orientation and downsample the local wallpaper.
private func wallpaperJPEG(_ bytes: Data)->Data? {
    guard let source=CGImageSourceCreateWithData(bytes as CFData,nil) else{return nil}
    let options:[CFString:Any]=[
        kCGImageSourceCreateThumbnailFromImageAlways:true,
        kCGImageSourceCreateThumbnailWithTransform:true,
        kCGImageSourceThumbnailMaxPixelSize:1600,
        kCGImageSourceShouldCacheImmediately:true
    ]
    guard let image=CGImageSourceCreateThumbnailAtIndex(source,0,options as CFDictionary) else{return nil}
    return UIImage(cgImage:image).jpegData(compressionQuality:0.78)
}
