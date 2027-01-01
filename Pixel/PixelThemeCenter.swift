import SwiftUI
import PhotosUI
import UniformTypeIdentifiers
import UIKit
import ImageIO

extension PixelTheme {
    static func fontDesign(_ value: String) -> Font.Design {
        switch value {
        case "rounded": return .rounded
        case "serif": return .serif
        case "monospaced": return .monospaced
        default: return .default
        }
    }
    static func uiFont(_ size: CGFloat, design: String) -> UIFont {
        let original=UIFont.systemFont(ofSize:size)
        let style:UIFontDescriptor.SystemDesign
        switch design {
        case "rounded":style = .rounded
        case "serif":style = .serif
        case "monospaced":style = .monospaced
        default:return original
        }
        guard let descriptor=original.fontDescriptor.withDesign(style) else{return original}
        return UIFont(descriptor:descriptor,size:size)
    }
    static func hex(_ color: Color) -> Int {
        var red:CGFloat=0,green:CGFloat=0,blue:CGFloat=0,alpha:CGFloat=0
        guard UIColor(color).getRed(&red,green:&green,blue:&blue,alpha:&alpha) else {return 0}
        func channel(_ value:CGFloat)->Int{Int((max(0,min(1,value))*255).rounded())}
        return (channel(red)<<16)|(channel(green)<<8)|channel(blue)
    }
    var validImage: Bool { wallpaper != -1 || UIImage(data:photo) != nil }
}

private struct PixelThemeDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    let theme:PixelTheme
    init(theme:PixelTheme){self.theme=theme}
    init(configuration:ReadConfiguration)throws{
        guard let data=configuration.file.regularFileContents,data.count<=PixelTheme.maxFileBytes else{throw CocoaError(.fileReadCorruptFile)}
        theme=try JSONDecoder().decode(PixelTheme.self,from:data)
        guard theme.validated,theme.validImage else{throw CocoaError(.fileReadCorruptFile)}
    }
    func fileWrapper(configuration:WriteConfiguration)throws->FileWrapper{
        FileWrapper(regularFileWithContents:try JSONEncoder().encode(theme))
    }
}

struct PixelThemeCenter: View {
    @Environment(\.pixelAccent) private var accent
    @State private var collection=PixelThemeCollection()
    @State private var loaded=false
    @State private var loadFailed=false
    @State private var mine=false
    @State private var query=""
    @State private var editDraft:PixelTheme?
    @State private var selected:PixelTheme?
    @State private var importer=false
    @State private var issue:String?
    @State private var current=PixelTheme.current()
    @AppStorage("pixel.theme.activeID") private var activeID=""
    private var location:URL {
        FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0]
            .appendingPathComponent("ThriedThemes",isDirectory:true).appendingPathComponent("collection-v1.json")
    }
    private var filtered:[PixelTheme]{
        let needle=query.trimmingCharacters(in:.whitespacesAndNewlines)
        return PixelTheme.presets.filter{needle.isEmpty || $0.name.localizedCaseInsensitiveContains(needle)}
    }
    private var active:PixelTheme{
        (collection.created + PixelTheme.presets).first{$0.id.uuidString==activeID && $0.matches(current)}
        ?? current
    }
    var body:some View {
        AccountPage("Temas",right:{
            Button{create()}label:{Text("Criar").font(.subheadline.weight(.semibold))
                .foregroundStyle(ChatColors.foreground(for:PixelTheme.current().accent))
                .padding(.horizontal,17).frame(minHeight:44).background(accent,in:Capsule())}
            .buttonStyle(.plain)
        }){
            VStack(alignment:.leading,spacing:22){
                segment
                if mine { myThemes } else { explore }
            }.padding(.top,5)
        }
        .onAppear{refresh()}
        .sheet(item:$selected,onDismiss:{refresh()}){ theme in
            NavigationStack{
                PixelThemeDetails(theme:theme,isSaved:collection.saved.contains(theme.id),
                    editable:collection.created.contains(where:{$0.id==theme.id}),
                    onSave:{toggle($0)},onApply:{apply($0)},onEdit:{draft in save(draft)},
                    onDelete:{remove($0)})
            }.presentationCornerRadius(32)
        }
        .sheet(item:$editDraft,onDismiss:{refresh()}){theme in
            NavigationStack{PixelThemeEditor(draft:theme,onSave:{save($0)})}.presentationCornerRadius(32)
        }
        .fileImporter(isPresented:$importer,allowedContentTypes:[.json]){result in
            do{
                let url=try result.get()
                let scoped=url.startAccessingSecurityScopedResource()
                defer{if scoped{url.stopAccessingSecurityScopedResource()}}
                let size=try url.resourceValues(forKeys:[.fileSizeKey]).fileSize ?? Int.max
                guard size<=PixelTheme.maxFileBytes else{throw CocoaError(.fileReadTooLarge)}
                let data=try Data(contentsOf:url)
                guard data.count<=PixelTheme.maxFileBytes else{throw CocoaError(.fileReadTooLarge)}
                let theme=try JSONDecoder().decode(PixelTheme.self,from:data)
                guard theme.validated,theme.validImage else{throw CocoaError(.fileReadCorruptFile)}
                _=save(theme.copied())
            }catch{issue="O arquivo não é um tema válido do Thried (até 5 MB)."}
        }
        .alert("Temas",isPresented:Binding(get:{issue != nil},set:{if !$0{issue=nil}})){
            Button("OK",role:.cancel){}
        }message:{Text(issue ?? "")}
    }
    private var segment:some View{
        Picker("Temas",selection:$mine){Text("Explorar").tag(false);Text("Meus temas").tag(true)}
            .pickerStyle(.segmented).accessibilityLabel("Seção de temas")
    }
    private var explore:some View{
        VStack(alignment:.leading,spacing:20){
            HStack(spacing:10){
                Image(systemName:"magnifyingglass").foregroundStyle(pixelMuted)
                TextField("Buscar temas",text:$query).submitLabel(.search)
                if !query.isEmpty{Button{query=""}label:{Image(systemName:"xmark.circle.fill").foregroundStyle(pixelMuted)}.buttonStyle(.plain).accessibilityLabel("Limpar busca")}
            }.padding(.horizontal,16).frame(height:44).background(pixelCard,in:Capsule())
            if query.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty,let featured=PixelTheme.presets.first{
                Text("Em destaque").font(.title3.weight(.bold))
                featuredCard(featured,title:"Ver tema")
            }
            Text("Galeria").font(.title3.weight(.bold))
            let items=query.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty ? Array(filtered.dropFirst()):filtered
            if items.isEmpty{Text("Nenhum tema encontrado.").font(.subheadline).foregroundStyle(pixelMuted).padding(.vertical,24)}
            else{grid(items)}
        }
    }
    private var myThemes:some View{
        VStack(alignment:.leading,spacing:18){
            Text("Seu tema ativo").font(.title3.weight(.bold))
            featuredCard(active,title:"Ver tema",active:true)
            Text("Criados por você").font(.title3.weight(.bold))
            if collection.created.isEmpty{
                Text("Seus temas aparecerão aqui.").foregroundStyle(pixelMuted).font(.subheadline)
            }else{grid(collection.created)}
            Button{create()}label:{Label("Criar tema",systemImage:"plus").font(.subheadline.weight(.semibold)).frame(maxWidth:.infinity,minHeight:44).foregroundStyle(accent).background(pixelCard,in:Capsule())}.buttonStyle(.plain)
            Text("Salvos da galeria").font(.title3.weight(.bold))
            let saved=PixelTheme.presets.filter{collection.saved.contains($0.id)}
            if saved.isEmpty{Text("Salve os temas de que você gosta na galeria.").font(.subheadline).foregroundStyle(pixelMuted)}
            else{grid(saved)}
            Button{importer=true}label:{Label("Importar tema",systemImage:"square.and.arrow.down").font(.subheadline.weight(.semibold)).foregroundStyle(accent).frame(maxWidth:.infinity,minHeight:44).background(pixelCard,in:Capsule())}.buttonStyle(.plain)
        }
    }
    private func featuredCard(_ theme:PixelTheme,title:String,active:Bool=false)->some View{
        Button{selected=theme}label:{
            HStack(spacing:14){
                VStack(alignment:.leading,spacing:8){
                    Text(theme.name).font(.title3.weight(.bold)).lineLimit(2)
                    Text(active ? "Aplicado ao app":"Tema em destaque").font(.caption).foregroundStyle(pixelMuted)
                    Spacer(minLength:8)
                    Label(title,systemImage:active ? "checkmark.circle.fill":"chevron.right")
                        .font(.subheadline.weight(.semibold)).foregroundStyle(accent)
                }.padding(.vertical,12).frame(maxWidth:.infinity,alignment:.leading)
                PixelThemeMini(theme:theme).frame(width:130,height:210)
            }.padding(10).padding(.leading,5).frame(height:230).background(pixelCard,in:RoundedRectangle(cornerRadius:20))
        }.buttonStyle(.plain)
    }
    private func grid(_ themes:[PixelTheme])->some View{
        LazyVGrid(columns:[GridItem(.flexible(),spacing:10),GridItem(.flexible(),spacing:10)],alignment:.leading,spacing:20){
            ForEach(themes){theme in
                VStack(alignment:.leading,spacing:2){
                    Button{selected=theme}label:{PixelThemeMini(theme:theme).aspectRatio(0.60,contentMode:.fit)}.buttonStyle(.plain)
                    HStack(spacing:4){
                        Button{selected=theme}label:{Text(theme.name).font(.subheadline.weight(.semibold)).lineLimit(1).frame(maxWidth:.infinity,alignment:.leading)}.buttonStyle(.plain)
                        if PixelTheme.presets.contains(where:{$0.id==theme.id}){
                            Button{_ = toggle(theme)}label:{Image(systemName:collection.saved.contains(theme.id) ? "bookmark.fill":"bookmark").font(.system(size:18)).foregroundStyle(collection.saved.contains(theme.id) ? accent:pixelMuted).frame(width:44,height:44)}.buttonStyle(.plain)
                                .accessibilityLabel(collection.saved.contains(theme.id) ? "Remover dos salvos":"Salvar tema")
                        }else{Image(systemName:"chevron.right").font(.caption).foregroundStyle(pixelMuted).frame(height:44)}
                    }
                }
            }
        }
    }
    private func refresh(){
        current=PixelTheme.current()
        guard !loaded else{return}
        do{collection=try PixelThemeCollection.load(from:location);loaded=true}
        catch{loadFailed=true;issue="Não foi possível abrir sua coleção. Os temas existentes foram preservados."}
    }
    private func persist(_ next:PixelThemeCollection)->Bool{
        guard !loadFailed else{issue="Sua coleção não está disponível. Nenhum tema foi substituído.";return false}
        do{try next.write(to:location);collection=next;return true}
        catch{issue="Não foi possível salvar seus temas. Tente novamente.";return false}
    }
    private func create(){editDraft=PixelTheme.current().copied(name:"Meu tema")}
    private func save(_ theme:PixelTheme)->Bool{
        var next=collection
        guard theme.validImage,next.upsert(theme) else{issue="Tema inválido ou limite de 40 temas atingido.";return false}
        guard persist(next) else{return false}
        mine=true;return true
    }
    @discardableResult private func toggle(_ theme:PixelTheme)->Bool{var next=collection;next.toggleSaved(theme.id);return persist(next)}
    @discardableResult private func remove(_ theme:PixelTheme)->Bool{var next=collection;next.remove(theme.id);return persist(next)}
    @discardableResult private func apply(_ theme:PixelTheme)->Bool{if theme.validImage,theme.apply(){current=PixelTheme.current();mine=true;return true};issue="Não foi possível aplicar esse tema.";return false}
}

/// A passive, native conversation render. Scale the whole scene once rather
/// than shrinking each label independently. No snapshot jobs, timers or motion
/// sensors are needed for the gallery or the editor.
struct PixelThemeMini:View{
    var theme:PixelTheme
    var cornerRadius:CGFloat=16
    @Environment(\.colorScheme) private var scheme
    @State private var previewTime=Date()
    private var light:Bool{theme.mode == "light" || (theme.mode == "system" && scheme == .light)}
    private var ink:Color{light ? .black:.white}
    private var incoming:Int{theme.received == -1 ? (light ? 0xffffff:0x222625):theme.received}
    var body:some View{
        GeometryReader{g in
            let width=max(1,g.size.width)
            let height=max(1,g.size.height)
            // Keep phone-sized text/wallpaper geometry even in tiny tiles.
            let sourceWidth=max(360,width)
            let scale=width/sourceWidth
            let sourceHeight=height/scale
            let contentWidth=min(255,max(150,sourceWidth-62))
            ZStack(alignment:.top){
                PixelWallpaper(choice:theme.wallpaper,imageData:theme.photo,brightness:theme.brightness,pattern:theme.pattern)
                VStack(spacing:CGFloat(theme.spacing)+8){
                    Text("Hoje").font(.system(size:13,weight:.semibold)).foregroundStyle(ink)
                        .frame(minWidth:48).padding(.vertical,3)
                        .background(appearanceColor(light ? 0xF0F0F3:0x171717),in:Capsule())
                    sample("Confira como as mensagens ficam neste tema. 🎨✨",mine:false,maxContent:contentWidth)
                    sample("Somente você pode ver esse tema.",mine:true,maxContent:contentWidth)
                }.padding(.horizontal,16).padding(.top,36)
            }
            .frame(width:sourceWidth,height:sourceHeight,alignment:.top)
            .scaleEffect(scale,anchor:.topLeading)
            .frame(width:width,height:height,alignment:.topLeading)
            .clipped()
            .clipShape(RoundedRectangle(cornerRadius:cornerRadius))
        }.accessibilityElement(children:.ignore)
            .accessibilityLabel("Prévia do tema "+theme.name)
    }
    private func sample(_ text:String,mine:Bool,maxContent:CGFloat)->some View{
        let hex=mine ? theme.sent:incoming
        return PixelThemePreviewBubble(text:text,mine:mine,fill:appearanceColor(hex),
            ink:ChatColors.foreground(for:hex),
            metadata:!mine && theme.received == -1 ? appearanceColor(light ? 0x606060:0xA2A4A3):ChatColors.metadata(for:hex),
            fontSize:CGFloat(theme.fontSize),fontDesign:theme.fontDesign,radius:CGFloat(theme.radius),
            time:previewTime,maxContent:maxContent)
    }
}


private struct PixelThemeDetails:View{
    @State var theme:PixelTheme
    @State var isSaved:Bool
    @State var editable:Bool
    let onSave:(PixelTheme)->Bool
    let onApply:(PixelTheme)->Bool
    let onEdit:(PixelTheme)->Bool
    let onDelete:(PixelTheme)->Bool
    @Environment(\.dismiss) private var dismiss
    @Environment(\.pixelAccent) private var accent
    @State private var exporting=false
    @State private var deletion=false
    @State private var issue=false
    var body:some View{
        AccountPage(theme.name,right:{EmptyView()}){
            VStack(alignment:.leading,spacing:18){
                PixelThemeMini(theme:theme).aspectRatio(0.64,contentMode:.fit)
                Button{if onApply(theme){dismiss()}else{issue=true}}label:{Text("Aplicar tema").font(.headline).frame(maxWidth:.infinity,minHeight:48).foregroundStyle(ChatColors.foreground(for:PixelTheme.current().accent)).background(accent,in:Capsule())}.buttonStyle(.plain)
                if PixelTheme.presets.contains(where:{$0.id==theme.id}){
                    Button{if onSave(theme){isSaved.toggle()}else{issue=true}}label:{AccountRow(title:isSaved ? "Remover dos salvos":"Salvar na coleção",value:isSaved ? "Salvo":nil,arrow:false)}.buttonStyle(.plain)
                }
                AccountCard{
                    NavigationLink{PixelThemeEditor(draft:editable ? theme:theme.copied(name:String((theme.name+" · cópia").prefix(60))),onSave:{newTheme in
                        guard onEdit(newTheme) else{return false}
                        theme=newTheme;editable=true;isSaved=false;return true
                    })}label:{AccountRow(title:editable ? "Editar tema":"Editar cópia")}.buttonStyle(.plain)
                    AccountDivider()
                    Button{exporting=true}label:{AccountRow(title:"Exportar tema")}.buttonStyle(.plain)
                    if editable{AccountDivider();Button{deletion=true}label:{AccountRow(title:"Excluir tema",arrow:false,color:.red)}.buttonStyle(.plain)}
                }
                AccountNote(text:"O tema é aplicado ao app e às conversas que usam o tema padrão. Seus temas individuais são mantidos.")
            }.padding(.top,8)
        }
        .fileExporter(isPresented:$exporting,document:PixelThemeDocument(theme:theme),contentType:.json,defaultFilename:"Thried-"+theme.name){result in if case .failure=result{issue=true}}
        .confirmationDialog("Excluir este tema da coleção?",isPresented:$deletion,titleVisibility:.visible){Button("Excluir tema",role:.destructive){if onDelete(theme){dismiss()}else{issue=true}};Button("Cancelar",role:.cancel){}}
        .alert("Não foi possível concluir",isPresented:$issue){Button("OK",role:.cancel){}}
    }
}

private struct PixelThemeEditor:View{
    @State var draft:PixelTheme
    let onSave:(PixelTheme)->Bool
    @Environment(\.dismiss) private var dismiss
    @Environment(\.pixelAccent) private var accent
    @State private var photoItem:PhotosPickerItem?
    @State private var loadingPhoto=false
    @State private var fullPreview=false
    @State private var notice:String?
    private var canSave:Bool{draft.validated && !loadingPhoto}
    var body:some View{
        AccountPage("Criar tema",headerTopPadding:14,right:{
            Button("Salvar"){commit()}.font(.subheadline.weight(.semibold)).foregroundStyle(accent).disabled(!canSave)
        }){
            VStack(alignment:.leading,spacing:18){
                Text("Nome do tema").font(.subheadline).foregroundStyle(pixelMuted)
                TextField("Meu tema",text:$draft.name).padding(13).background(pixelCard,in:RoundedRectangle(cornerRadius:15))
                HStack{Text("Prévia ao vivo").font(.headline);Spacer();Button("Ver tela cheia"){fullPreview=true}.font(.caption.weight(.semibold)).foregroundStyle(accent)}
                PixelThemeMini(theme:draft).aspectRatio(0.78,contentMode:.fit)
                Text("Interface").font(.headline)
                AccountCard{
                    VStack(alignment:.leading,spacing:8){
                        Text("Modo de aparência").font(.subheadline)
                        Picker("Modo de aparência",selection:$draft.mode){Text("Escuro").tag("dark");Text("Claro").tag("light");Text("Sistema").tag("system")}.pickerStyle(.segmented)
                    }.padding(14)
                    AccountDivider()
                    colorRow("Cor de destaque",$draft.accent)
                    AccountDivider()
                    VStack(alignment:.leading,spacing:8){
                        Text("Fonte das mensagens").font(.subheadline)
                        Picker("Fonte das mensagens",selection:$draft.fontDesign){Text("Padrão").tag("standard");Text("Redonda").tag("rounded");Text("Serifada").tag("serif");Text("Mono").tag("monospaced")}.pickerStyle(.menu)
                        slider("Tamanho da fonte",value:$draft.fontSize,range:14...23)
                    }.padding(14)
                    AccountDivider()
                    HStack{Text("Ícones de navegação").font(.subheadline);Spacer();Picker("Ícones de navegação",selection:$draft.iconStyle){Text("Original").tag("original");Text("Sistema").tag("system")}.pickerStyle(.menu)}.padding(14)
                }
                Text("Conversas").font(.headline)
                AccountCard{
                    colorRow("Balões enviados",$draft.sent)
                    AccountDivider()
                    colorRow("Balões recebidos",Binding(get:{draft.received == -1 ? (draft.mode == "light" ? 0xffffff:0x222625):draft.received},set:{draft.received=$0}))
                    Button("Usar cor padrão de recebidos"){draft.received = -1}.font(.caption).foregroundStyle(accent).padding(.horizontal,14).padding(.bottom,10)
                    AccountDivider()
                    VStack(alignment:.leading,spacing:10){
                        Text("Papel de parede").font(.subheadline)
                        HStack{Button("Padrão"){draft.wallpaper=0;draft.photo=Data()};Spacer();PhotosPicker(selection:$photoItem,matching:.images){Label("Fotos",systemImage:"photo")}}.foregroundStyle(accent).font(.subheadline)
                        ColorPicker("Cor sólida",selection:Binding(get:{appearanceColor(draft.wallpaper >= PixelTheme.wallpaperColorBase ? draft.wallpaper-PixelTheme.wallpaperColorBase:0x252936)},set:{draft.wallpaper=PixelTheme.wallpaperColorBase+PixelTheme.hex($0);draft.photo=Data()}),supportsOpacity:false)
                        Toggle("Textura",isOn:$draft.pattern)
                        VStack(alignment:.leading){Text("Escurecimento").font(.subheadline);Slider(value:$draft.brightness,in:0...0.8,step:0.05)}
                        if loadingPhoto{ProgressView("Preparando foto…")}
                    }.padding(14)
                    AccountDivider()
                    VStack(alignment:.leading,spacing:8){
                        slider("Arredondamento dos balões",value:$draft.radius,range:8...30)
                        slider("Espaçamento",value:$draft.spacing,range:2...12)
                    }.padding(14)
                }
                Button{commit()}label:{Text("Salvar na minha coleção").font(.headline).foregroundStyle(ChatColors.foreground(for:PixelTheme.current().accent)).frame(maxWidth:.infinity,minHeight:48).background(accent,in:Capsule())}.buttonStyle(.plain).disabled(!canSave).opacity(canSave ? 1:0.45)
            }.padding(.top,8)
        }
        .onChange(of:photoItem){_,item in
            guard let item else{return}
            loadingPhoto=true
            Task{ @MainActor in
                defer{loadingPhoto=false}
                do{
                    guard let raw=try await item.loadTransferable(type:Data.self),
                          let source=CGImageSourceCreateWithData(raw as CFData,nil),
                          let image=CGImageSourceCreateThumbnailAtIndex(source,0,[kCGImageSourceCreateThumbnailFromImageAlways:true,kCGImageSourceThumbnailMaxPixelSize:1500,kCGImageSourceCreateThumbnailWithTransform:true] as CFDictionary),
                          let jpeg=UIImage(cgImage:image).jpegData(compressionQuality:0.75),
                          jpeg.count<=PixelTheme.maxPhotoBytes else{throw CocoaError(.fileReadCorruptFile)}
                    guard photoItem==item else{return}
                    draft.photo=jpeg;draft.wallpaper = -1
                }catch{notice="Não foi possível preparar esta foto."}
            }
        }
        .sheet(isPresented:$fullPreview){
            VStack(spacing:0){
                AccountHeader(title:"Prévia",left:.close,action:{fullPreview=false}){EmptyView()}
                    .padding(.top,15).padding(.bottom,10).background(accountSheetBackground)
                PixelThemeMini(theme:draft,cornerRadius:0)
                    .frame(maxWidth:.infinity,maxHeight:.infinity)
            }.background(accountSheetBackground).presentationCornerRadius(38)
        }
        .alert("Tema",isPresented:Binding(get:{notice != nil},set:{if !$0{notice=nil}})){Button("OK",role:.cancel){}}message:{Text(notice ?? "")}
    }
    private func colorRow(_ title:String,_ value:Binding<Int>)->some View{
        ColorPicker(title,selection:Binding(get:{appearanceColor(value.wrappedValue)},set:{value.wrappedValue=PixelTheme.hex($0)}),supportsOpacity:false).padding(14)
    }
    private func slider(_ title:String,value:Binding<Double>,range:ClosedRange<Double>)->some View{
        VStack(alignment:.leading,spacing:3){HStack{Text(title).font(.subheadline);Spacer();Text("\(Int(value.wrappedValue))").font(.caption).foregroundStyle(pixelMuted)};Slider(value:value,in:range,step:1)}
    }
    private func commit(){
        draft.name=String(draft.name.trimmingCharacters(in:.whitespacesAndNewlines).prefix(60))
        if canSave,onSave(draft){dismiss()}else{notice="Verifique o nome e os ajustes antes de salvar."}
    }
}
