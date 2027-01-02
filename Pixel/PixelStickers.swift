import SwiftUI
import UIKit
import PhotosUI
import AVFoundation
import Combine

struct PixelStickerAsset:Identifiable,Codable,Equatable {
    let id:UUID
    var pack:String
    var favorite=false
    var audioDuration:Int?=nil
    var keywords:String?=nil
}
@MainActor final class PixelStickerLibrary:ObservableObject {
    @Published private(set) var assets:[PixelStickerAsset]=[]
    private let directory=FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0]
        .appendingPathComponent("PixelStickers",isDirectory:true)
    private var index:URL {directory.appendingPathComponent("index.json")}
    init(loadIndex:Bool=true){if loadIndex,let data=try? Data(contentsOf:index),let saved=try? JSONDecoder().decode([PixelStickerAsset].self,from:data){assets=saved}}
    var packs:[String]{
        let names=Set(assets.map(\.pack))
        let saved=UserDefaults.standard.stringArray(forKey:"pixel.sticker.packOrder") ?? []
        return saved.filter{names.contains($0)} + names.subtracting(saved).sorted()
    }
    func movePacks(from:IndexSet,to:Int){var order=packs;order.move(fromOffsets:from,toOffset:to);UserDefaults.standard.set(order,forKey:"pixel.sticker.packOrder");objectWillChange.send()}
    func moveToTop(_ ids:Set<UUID>){assets=assets.filter{ids.contains($0.id)}+assets.filter{!ids.contains($0.id)};persist()}
    // Keep files for historical message references; deleting from the picker
    // removes only the library entry, not a message or its embedded media.
    func remove(_ ids:Set<UUID>){assets.removeAll{ids.contains($0.id)};persist()}
    func removePack(_ name:String){remove(Set(assets.filter{$0.pack==name}.map(\.id)))}
    func add(_ ids:Set<UUID>,to name:String){
        let clean=name.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !clean.isEmpty else{return}
        let sources=assets.filter{ids.contains($0.id) && $0.pack != clean}
        for asset in sources{if let data=image(asset){_=save(data:data,audio:audio(asset),duration:asset.audioDuration,pack:clean,keywords:asset.keywords)}}
    }
    func install(_ pack:PixelStickerCatalogPack){
        guard !packs.contains(pack.title) else{return}
        for glyph in pack.glyphs.reversed(){
            let renderer=ImageRenderer(content:Text(glyph).font(.system(size:340)).frame(width:512,height:512))
            if let data=renderer.uiImage?.pngData(){
                let matches=PixelEmojiCatalog.entries.first{$0.e==glyph}
                _=save(data:data,pack:pack.title,keywords:glyph+" "+(matches?.n ?? "")+" "+(matches?.k ?? ""))
            }
        }
    }
    private func imageURL(_ id:UUID)->URL{directory.appendingPathComponent(id.uuidString+".png")}
    private func audioURL(_ id:UUID)->URL{directory.appendingPathComponent(id.uuidString+".m4a")}
    func image(_ asset:PixelStickerAsset)->Data?{try? Data(contentsOf:imageURL(asset.id))}
    func audio(_ asset:PixelStickerAsset)->Data?{asset.audioDuration == nil ? nil:try? Data(contentsOf:audioURL(asset.id))}
    private func persist(){if let data=try? JSONEncoder().encode(assets){try? data.write(to:index,options:[.atomic,.completeFileProtection])}}
    func favorite(_ message:Message)->Bool {assets.first{$0.id==(message.stickerID ?? message.id)}?.favorite==true}
    @discardableResult func save(data:Data,audio:Data?=nil,duration:Int?=nil,pack:String="Meu pacote",favorite:Bool=false,id:UUID=UUID(),keywords:String?=nil)->PixelStickerAsset? {
        guard !data.isEmpty,data.count<=1_500_000,UIImage(data:data) != nil else{return nil}
        do{
            try FileManager.default.createDirectory(at:directory,withIntermediateDirectories:true)
            try data.write(to:imageURL(id),options:[.atomic,.completeFileProtection])
            if let audio,!audio.isEmpty,audio.count<=2_500_000 {try audio.write(to:audioURL(id),options:[.atomic,.completeFileProtection])}
            let value=PixelStickerAsset(id:id,pack:pack.isEmpty ? "Meu pacote":String(pack.prefix(50)),favorite:favorite,audioDuration:audio == nil ? nil:duration,keywords:keywords)
            if let old=assets.firstIndex(where:{$0.id==id}){assets[old]=value}else{assets.insert(value,at:0)}
            persist();return value
        }catch{return nil}
    }
    func toggleFavorite(_ message:Message) {
        let id=message.stickerID ?? message.id
        if let i=assets.firstIndex(where:{$0.id==id}){assets[i].favorite.toggle();persist()}
        else if let data=message.photoJPEG ?? PixelStickerArtwork.demoData(){
            _=save(data:data,audio:message.recordedAudio,duration:message.duration,favorite:true,id:id)
        }
    }
    func toggleFavorite(_ asset:PixelStickerAsset){
        if let i=assets.firstIndex(where:{$0.id==asset.id}){assets[i].favorite.toggle();persist()}
    }
}
enum PixelStickerArtwork {
    @MainActor static func demoData()->Data? {
        // Original demonstration asset: the device renders a standard emoji.
        let renderer=ImageRenderer(content:Text("🥺").font(.system(size:360)).frame(width:512,height:512))
        return renderer.uiImage?.pngData()
    }
}
struct PixelStickerImage:View {
    let data:Data?
    var body:some View{
        if let data,let image=UIImage(data:data){Image(uiImage:image).resizable().scaledToFit()}
        else{Text("🥺").font(.system(size:90)).frame(maxWidth:.infinity,maxHeight:.infinity)}
    }
}
private enum PixelStickerEditorRoute:String,Identifiable {
    case edit,create
    var id:String{rawValue}
}
struct PixelStickerDetail:View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var library:PixelStickerLibrary
    let message:Message
    let contact:String
    let onSend:(PixelStickerAsset)->Void
    @State private var editor:PixelStickerEditorRoute?
    @State private var pack=false
    @State private var player:AVAudioPlayer?
    var body:some View {
        VStack(spacing:10) {
            ZStack(alignment:.topTrailing){
                PixelStickerImage(data:message.photoJPEG).frame(width:196,height:196)
                    .frame(maxWidth:.infinity).padding(.top,9)
                AccountCircleButton(icon:.close,label:"Fechar"){dismiss()}.padding(.trailing,16)
            }
            Text("Figurinha • pacote local do Pixel").font(.system(size:15)).foregroundStyle(pixelMuted).multilineTextAlignment(.center)
            if let sound=message.recordedAudio {
                Button{if player?.isPlaying==true{player?.stop()}else{player=try? AVAudioPlayer(data:sound);player?.play()}}label:{Label("Reproduzir áudio",systemImage:"waveform").font(.subheadline)}.buttonStyle(.plain)
            }
            AccountCard(sheet:true) {
                stickerRow(library.favorite(message) ? "Remover das favoritas":"Adicionar às favoritas",icon:library.favorite(message) ? "star.slash":"star"){library.toggleFavorite(message)}
                AccountDivider(leading:16)
                stickerRow("Editar figurinha",icon:"pencil"){editor = .edit}
                AccountDivider(leading:16)
                stickerRow("Criar figurinha",icon:"sticker"){editor = .create}
                AccountDivider(leading:16)
                stickerRow("Ver pacote de figurinhas",icon:"square.grid.2x2"){pack=true}
            }.padding(.horizontal,16).padding(.top,4)
            Spacer(minLength:0)
        }.padding(.top,16).background(accountSheetBackground)
            .presentationDetents([.height(495),.large]).pixelBottomSheetLayout([.height(495),.large], radius: 36, grabber: false).presentationCornerRadius(36).presentationDragIndicator(.hidden)
            .onDisappear{player?.stop()}
            .fullScreenCover(item:$editor){route in
                PixelStickerEditor(library:library,contact:contact,initial:route == .edit ? (message.photoJPEG ?? PixelStickerArtwork.demoData()):nil,initialAudio:route == .edit ? message.recordedAudio:nil,initialDuration:route == .edit ? message.duration:nil,onSend:onSend)
            }
            .pixelBottomSheet(isPresented:$pack){PixelStickerPackView(library:library,contact:contact,onSend:onSend)}
    }
    private func stickerRow(_ title:String,icon:String,action:@escaping()->Void)->some View{
        Button(action:action){
            HStack(spacing:18){
                if icon=="sticker"{ChatStickerGlyph().stroke(.white,lineWidth:1.6).frame(width:21,height:21)}
                else{Image(systemName:icon).font(.system(size:23)).frame(width:23)}
                Text(title).font(.system(size:17));Spacer()
            }.foregroundStyle(.white).padding(.horizontal,20).frame(minHeight:51).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
}
struct PixelStickerPackView:View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var library:PixelStickerLibrary
    let contact:String
    let onSend:(PixelStickerAsset)->Void
    @State private var query=""
    @State private var create=false
    private var shown:[PixelStickerAsset] {library.assets.filter{query.isEmpty || $0.pack.localizedCaseInsensitiveContains(query)}}
    var body:some View{
        VStack(spacing:12){
            AccountHeader(title:"Figurinhas",left:.close,action:{dismiss()}){AccountCircleButton(icon:.plus,label:"Criar figurinha"){create=true}}
            PixelSearchField(text:$query,placeholder:"Pesquisar",glass:true).padding(.horizontal,16)
            ScrollView{
                VStack(alignment:.leading,spacing:18){
                    AccountSectionLabel(title:"Recentes")
                    grid(Array(shown.prefix(10)))
                    AccountSectionLabel(title:"Favoritas")
                    grid(shown.filter(\.favorite))
                    ForEach(library.packs,id:\.self){name in
                        AccountSectionLabel(title:name)
                        grid(shown.filter{$0.pack==name})
                    }
                    if shown.isEmpty{AccountNote(text:"Crie uma figurinha ou adicione uma das conversas às favoritas.",centered:true)}
                }.padding(.horizontal,16).padding(.bottom,20)
            }.scrollIndicators(.hidden)
        }.padding(.top,15).background(accountSheetBackground)
            .presentationDetents([.medium,.large]).pixelBottomSheetLayout([.medium,.large], radius: 34).presentationCornerRadius(34)
            .fullScreenCover(isPresented:$create){PixelStickerEditor(library:library,contact:contact,initial:nil,onSend:onSend)}
    }
    private func grid(_ assets:[PixelStickerAsset])->some View{
        LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:8),count:5),spacing:10){
            ForEach(assets){asset in
                Button{onSend(asset);dismiss()}label:{
                    PixelStickerImage(data:library.image(asset)).frame(maxWidth:.infinity).aspectRatio(1,contentMode:.fit)
                }.buttonStyle(.plain).accessibilityLabel("Enviar figurinha")
                    .contextMenu{Button(asset.favorite ? "Remover das favoritas":"Adicionar às favoritas"){library.toggleFavorite(asset)}}
            }
        }
    }
}
private struct StickerStroke {
    var points:[CGPoint]
    var color:Color
    var width:CGFloat
}
private struct StickerComposition:View {
    let image:Data?
    let emoji:String
    let caption:String
    let secondary:Data?
    let strokes:[StickerStroke]
    let rotation:Double
    let cover:Bool
    var body:some View{
        GeometryReader{geo in
            let side=min(geo.size.width,geo.size.height)
            ZStack{
                if let image,let ui=UIImage(data:image){
                    Image(uiImage:ui).resizable().aspectRatio(contentMode:cover ? .fill:.fit)
                        .frame(width:side,height:side).clipped().rotationEffect(.degrees(rotation))
                }
                if let secondary{PixelStickerImage(data:secondary).frame(width:side*0.30,height:side*0.30).position(x:side*0.75,y:side*0.25)}
                Text(emoji).font(.system(size:side*0.22)).position(x:side*0.75,y:side*0.24)
                if !caption.isEmpty{
                    Text(caption).font(.system(size:side*0.075,weight:.bold)).multilineTextAlignment(.center)
                        .foregroundStyle(.white).shadow(color:.black,radius:2).padding(5)
                        .frame(maxWidth:side*0.90).position(x:side/2,y:side*0.78)
                }
                Canvas{context,size in
                    for stroke in strokes {
                        var path=Path()
                        guard let first=stroke.points.first else{continue}
                        path.move(to:CGPoint(x:first.x*size.width,y:first.y*size.height))
                        for point in stroke.points.dropFirst(){path.addLine(to:CGPoint(x:point.x*size.width,y:point.y*size.height))}
                        context.stroke(path,with:.color(stroke.color),style:StrokeStyle(lineWidth:stroke.width*size.width,lineCap:.round,lineJoin:.round))
                    }
                }
            }.frame(width:side,height:side).clipped()
        }
    }
}
struct PixelStickerEditor:View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var library:PixelStickerLibrary
    let contact:String
    let initial:Data?
    var initialAudio:Data?=nil
    var initialDuration:Int?=nil
    let onSend:(PixelStickerAsset)->Void
    @State private var image:Data?
    @State private var initialized=false
    @State private var audio:Data?
    @State private var duration:Int?
    @State private var photo:PhotosPickerItem?
    @State private var photoPicker=false
    @State private var stickerGallery=false
    @State private var enterStickerText=false
    @State private var camera=false
    @State private var overlayPicker=false
    @State private var emoji=""
    @State private var caption=""
    @State private var secondary:Data?
    @State private var textEditor=false
    @State private var drawing=false
    @State private var strokes:[StickerStroke]=[]
    @State private var strokeActive=false
    @State private var ink=Color.white
    @State private var pen:CGFloat=0.013
    @State private var rotation:Double=0
    @State private var cover=false
    @State private var audioEditor=false
    @State private var packPicker=false
    @State private var namePack=false
    @State private var packName=""
    @State private var error=false
    @State private var saved=false
    @State private var overlayTab=0
    @State private var overlayCategory=0
    @State private var overlaySearch=""
    private var art:StickerComposition {StickerComposition(image:image,emoji:emoji,caption:caption,secondary:secondary,strokes:strokes,rotation:rotation,cover:cover)}
    var body:some View {
        GeometryReader{geo in
            ZStack {
                Canvas{ctx,size in
                    for y in stride(from:0.0,to:size.height,by:7){for x in stride(from:0.0,to:size.width,by:7){
                        if (Int(x/7)+Int(y/7)).isMultiple(of:2){ctx.fill(Path(CGRect(x:x,y:y,width:7,height:7)),with:.color(Color(white:0.075)))}
                    }}
                }.background(Color(white:0.045)).ignoresSafeArea()
                VStack{
                    HStack(spacing:8){
                        round(drawing ? "checkmark":"xmark",drawing ? "Concluir desenho":"Fechar",active:drawing){if drawing{drawing=false}else{dismiss()}}
                        Spacer()
                        if drawing{
                            round("arrow.uturn.backward","Desfazer traço"){if !strokes.isEmpty{strokes.removeLast()}}
                            round("pencil","Desenhar",active:true){drawing=false}
                        }
                        else{
                            round("face.smiling","Adicionar figurinha ou emoji"){overlayPicker=true}
                            round("textformat","Adicionar texto"){textEditor=true}
                            round("pencil","Desenhar"){drawing=true}
                            round("waveform","Adicionar áudio",active:audio != nil){audioEditor=true}
                        }
                    }.padding(.horizontal,12).padding(.top,16)
                    Spacer()
                    let side=max(120,min(geo.size.width-56,geo.size.height*0.64))
                    ZStack{
                        art.frame(width:side,height:side)
                        if drawing{
                            Color.clear.contentShape(Rectangle()).frame(width:side,height:side)
                                .gesture(DragGesture(minimumDistance:0,coordinateSpace:.local).onChanged{value in
                                    let pt=CGPoint(x:max(0,min(1,value.location.x/side)),y:max(0,min(1,value.location.y/side)))
                                    if !strokeActive || strokes.isEmpty{
                                        strokeActive=true
                                        strokes.append(StickerStroke(points:[pt],color:ink,width:pen))
                                    }else{strokes[strokes.count-1].points.append(pt)}
                                }.onEnded{_ in strokeActive=false})
                        }
                        if image==nil{Button{stickerGallery=true}label:{Label("Escolher foto",systemImage:"photo").padding(12).pixelGlass(Capsule())}.buttonStyle(.plain)}
                    }.frame(width:side,height:side)
                    Spacer()
                    if drawing{
                        HStack(spacing:24){
                            ColorPicker("",selection:$ink,supportsOpacity:false).labelsHidden()
                            ForEach([CGFloat(0.007),0.013,0.026],id:\.self){width in
                                Button{pen=width}label:{Image(systemName:"scribble").font(.system(size:22,weight:width>0.015 ? .bold:.regular)).frame(width:42,height:42).background(pen==width ? .white.opacity(0.22):.clear,in:Circle())}.buttonStyle(.plain)
                            }
                        }.padding(.bottom,20)
                    }else{
                        HStack(spacing:10){
                            Menu {
                                Button("Escolher foto"){stickerGallery=true}
                                Button("Tirar foto"){camera=true}
                                Button("Girar imagem"){rotation+=90}
                                Button(cover ? "Ajustar imagem":"Preencher quadrado"){cover.toggle()}
                            }label:{Image(systemName:"photo.on.rectangle").font(.system(size:22)).frame(width:44,height:44)}
                            Text(contact).font(.system(size:15)).lineLimit(1).padding(10).background(Color(white:0.17),in:Capsule())
                            Spacer(minLength:0)
                            round("square.on.square","Adicionar a pacote"){packPicker=true}.disabled(image==nil)
                            round("paperplane.fill","Enviar",active:true){
                                if let asset=commit(pack:"Meu pacote",favorite:false){onSend(asset);dismiss()}else{error=true}
                            }.disabled(image==nil)
                        }.padding(.horizontal,16).padding(.vertical,10).background(.black.opacity(0.50))
                    }
                }
                if drawing {
                    colorRail.frame(width:15,height:186).frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.topTrailing)
                        .padding(.top,76).padding(.trailing,22)
                }
            }
        }.preferredColorScheme(.dark)
            .onAppear{guard !initialized else{return};initialized=true;image=initial;audio=initialAudio;duration=initialDuration;if initial==nil{stickerGallery=true}}
            .sheet(isPresented:$stickerGallery,onDismiss:{
                if enterStickerText{enterStickerText=false;textEditor=true}
            }){
                GroupPhotoLibrary(title:"Fotos",stickerMode:true,onText:{
                    let blank=UIGraphicsImageRenderer(size:CGSize(width:512,height:512)).image{_ in}
                    image=blank.pngData();enterStickerText=true
                }){data in image=data;stickerGallery=false}
            }
            .photosPicker(isPresented:$photoPicker,selection:$photo,matching:.images)
            .onChange(of:photo){_,value in
                guard let value else{return}
                Task{if let data=try? await value.loadTransferable(type:Data.self),let ui=UIImage(data:data){image=ui.pngData()}else{error=true};photo=nil}
            }
            .fullScreenCover(isPresented:$camera){PixelCameraCapture(onPhoto:{image=$0})}
            .sheet(isPresented:$overlayPicker){overlaySheet}
            .pixelBottomSheet(isPresented:$audioEditor){PixelVoiceRecorderSheet{data,seconds in audio=data;duration=seconds}}
            .pixelBottomSheet(isPresented:$packPicker){packSheet}
            .alert("Texto da figurinha",isPresented:$textEditor){TextField("Texto",text:$caption);Button("Concluir"){};Button("Cancelar",role:.cancel){}}
            .alert("Novo pacote",isPresented:$namePack){TextField("Nome",text:$packName);Button("Criar"){if commit(pack:packName,favorite:false) != nil{saved=true}else{error=true}};Button("Cancelar",role:.cancel){}}
            .alert("Não foi possível salvar a figurinha",isPresented:$error){Button("OK",role:.cancel){}}
            .alert("Figurinha adicionada",isPresented:$saved){Button("OK",role:.cancel){}}
    }
    private var colorRail:some View {
        Capsule().fill(LinearGradient(colors:[.white,.black,.red,.orange,.yellow,.green,.cyan,.blue,.purple,.pink,.red],startPoint:.top,endPoint:.bottom))
            .overlay{Capsule().strokeBorder(.white,lineWidth:1.2)}
            .gesture(DragGesture(minimumDistance:0).onChanged{value in
                let t=min(1,max(0,value.location.y/186))
                if t<0.09{ink = .white}
                else if t<0.18{ink = .black}
                else{ink=Color(hue:(t-0.18)/0.82,saturation:1,brightness:1)}
            }).accessibilityLabel("Selecionar cor do desenho")
    }
    private func round(_ icon:String,_ label:String,active:Bool=false,action:@escaping()->Void)->some View {
        Button(action:action){Image(systemName:icon).font(.system(size:21,weight:.medium))
            .foregroundStyle(active ? .black:.white).frame(width:42,height:42)
            .background(active ? pixelGreen:Color(white:0.15),in:Circle())}
            .buttonStyle(.plain).accessibilityLabel(label)
    }
    private var overlaySheet:some View {
        VStack(spacing:12) {
            HStack {
                PixelSearchField(text:$overlaySearch,placeholder:"Pesquisar",glass:true)
                Picker("Tipo",selection:$overlayTab){Image(systemName:"face.smiling").tag(0);Image(systemName:"square.grid.2x2").tag(1)}
                    .pickerStyle(.segmented).frame(width:128)
            }.padding(.horizontal,16)
            ScrollView {
                if overlayTab==0 {
                    AccountSectionLabel(title:PixelEmojiCatalog.categories[overlayCategory].title)
                    let entries=PixelEmojiCatalog.entries.filter{entry in
                        overlaySearch.isEmpty ? entry.g==overlayCategory : (entry.n+" "+entry.k).localizedCaseInsensitiveContains(overlaySearch)
                    }
                    LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:4),count:8),spacing:12){
                        ForEach(entries){entry in Button{emoji=entry.e;overlayPicker=false}label:{Text(entry.e).font(.system(size:28)).frame(minHeight:42)}.buttonStyle(.plain)}
                    }.padding(12)
                }else{
                    let records=library.assets.filter{overlaySearch.isEmpty || $0.pack.localizedCaseInsensitiveContains(overlaySearch)}
                    AccountSectionLabel(title:"Recentes")
                    overlayStickerGrid(Array(records.prefix(10)))
                    AccountSectionLabel(title:"Figurinhas de conteúdo")
                    HStack(spacing:15){
                        Button{caption=Date().formatted(date:.omitted,time:.shortened);overlayPicker=false}label:{Text(Date().formatted(date:.omitted,time:.shortened)).padding(12).background(.black,in:Capsule()).overlay{Capsule().strokeBorder(.white,lineWidth:1)}}.buttonStyle(.plain)
                        Button{emoji="🕒";overlayPicker=false}label:{Text("🕒").font(.system(size:45))}.buttonStyle(.plain)
                        Button{emoji="📍";overlayPicker=false}label:{Text("📍").font(.system(size:38))}.buttonStyle(.plain)
                    }.frame(maxWidth:.infinity,alignment:.leading).padding(.horizontal,16)
                    AccountSectionLabel(title:"Favoritas").padding(.top,14)
                    overlayStickerGrid(records.filter(\.favorite))
                    ForEach(library.packs,id:\.self){name in
                        AccountSectionLabel(title:name)
                        overlayStickerGrid(records.filter{$0.pack==name})
                    }
                }
            }.scrollIndicators(.hidden)
            if overlayTab==0 {
                HStack(spacing:0){
                    ForEach(PixelEmojiCatalog.categories.indices,id:\.self){index in
                        Button{overlayCategory=index;overlaySearch=""}label:{
                            Image(systemName:PixelEmojiCatalog.categories[index].icon)
                                .font(.system(size:19)).foregroundStyle(index==overlayCategory ? .white:pixelMuted)
                                .frame(maxWidth:.infinity).frame(height:40)
                                .background(index==overlayCategory ? .white.opacity(0.13):.clear,in:Circle())
                        }.buttonStyle(.plain).accessibilityLabel(PixelEmojiCatalog.categories[index].title)
                    }
                }.padding(.horizontal,14).padding(.bottom,8)
            }
        }.padding(.top,16).background(accountSheetBackground)
            .presentationDetents([.large]).presentationCornerRadius(34)
    }
    private func overlayStickerGrid(_ assets:[PixelStickerAsset])->some View{
        LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:8),count:5),spacing:10){
            ForEach(assets){asset in
                Button{secondary=library.image(asset);overlayPicker=false}label:{PixelStickerImage(data:library.image(asset)).aspectRatio(1,contentMode:.fit)}.buttonStyle(.plain)
            }
        }.padding(12)
    }
    private var packSheet:some View{
        VStack(spacing:28){
            AccountHeader(title:"Adicionar a pacote de figurinhas",left:.close,action:{packPicker=false}){EmptyView()}
            Button{saveToPack("Meu pacote",favorite:true)}label:{AccountCard(sheet:true){AccountRow(title:"Favoritas",icon:.star,value:String(library.assets.filter(\.favorite).count),arrow:false)}}.buttonStyle(.plain)
            AccountCard(sheet:true){
                Button{packPicker=false;packName="";DispatchQueue.main.asyncAfter(deadline:.now()+0.3){namePack=true}}label:{AccountRow(title:"Novo",icon:.plus,arrow:false)}.buttonStyle(.plain)
                ForEach(library.packs,id:\.self){name in
                    AccountDivider();Button{saveToPack(name,favorite:false)}label:{AccountRow(title:name,icon:.folder,value:String(library.assets.filter{$0.pack==name}.count),arrow:false)}.buttonStyle(.plain)
                }
            }
            Spacer()
        }.padding(16).padding(.top,5).background(accountSheetBackground).presentationDetents([.medium,.large]).pixelBottomSheetLayout([.medium,.large], radius: 34).presentationCornerRadius(34)
    }
    private func saveToPack(_ name:String,favorite:Bool){packPicker=false;if commit(pack:name,favorite:favorite) != nil{saved=true}else{error=true}}
    @MainActor private func commit(pack:String,favorite:Bool)->PixelStickerAsset?{
        guard image != nil else{return nil}
        let renderer=ImageRenderer(content:art.frame(width:512,height:512))
        renderer.scale=1
        guard let result=renderer.uiImage?.pngData() else{return nil}
        return library.save(data:result,audio:audio,duration:duration,pack:pack,favorite:favorite,keywords:caption+" "+emoji)
    }
}
