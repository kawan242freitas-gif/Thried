import SwiftUI
import UIKit

struct PixelStickerCatalogPack:Identifiable {
    var id:String{title}
    let title:String
    let plus:Bool
    let glyphs:[String]
    static let catalog:[Self]=[
        .init(title:"Expressões",plus:false,glyphs:["😂","🥹","😍","😎","🙃","😭","😴"]),
        .init(title:"Festa Pixel",plus:true,glyphs:["🎉","🥳","✨","🎊","🎁","🎈"]),
        .init(title:"Amigos peludos",plus:false,glyphs:["🐱","🐶","🐹","🐰","🦊","🐻"]),
        .init(title:"Café & carinho",plus:true,glyphs:["☕️","🫶","🍵","💖","🍪","🧁"]),
        .init(title:"Reações cósmicas",plus:true,glyphs:["👽","🪐","🌙","⭐️","🚀","☄️"])
    ]
}

struct PixelStickerKeyboard:View {
    @ObservedObject var library:PixelStickerLibrary
    let contact:String
    @Binding var dismissalOffset:CGFloat
    let onDismiss:()->Void
    var accent:Color
    let gifs:[Message]
    let onGIF:(Message)->Void
    let onSend:(PixelStickerAsset)->Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var tab=2
    @State private var packKey="recent"
    @State private var query=""
    @State private var searching=false
    @State private var searchSheet=false
    @FocusState private var searchFocused:Bool
    @State private var selecting=false
    @State private var selected=Set<UUID>()
    @State private var editingAsset:PixelStickerAsset?
    @State private var detail:PixelStickerAsset?
    @State private var create=false
    @State private var catalog=false
    @State private var packChooser=false
    @State private var removeConfirm=false
    @State private var more=false
    @State private var gifCategory=2
    @AppStorage("pixel.gif.favorites") private var gifFavorites=""
    @AppStorage("pixel.gif.recents") private var gifRecents=""
    var draft:String=""
    var onDraft:(String)->Void={_ in}
    private let panel=pixelSurface(0.09)
    private var records:[PixelStickerAsset]{
        let group:[PixelStickerAsset]
        switch packKey{case "recent":group=library.assets;case "favorites":group=library.assets.filter(\.favorite);default:group=library.assets.filter{$0.pack==packKey}}
        return group.filter{query.isEmpty || ($0.pack+" "+($0.keywords ?? "")).localizedCaseInsensitiveContains(query)}
    }
    private var favGIF:Set<String>{Set(gifFavorites.split(separator:",").map(String.init))}
    private var recentGIF:Set<String>{Set(gifRecents.split(separator:",").map(String.init))}
    private func gifID(_ m:Message)->String{String(m.demoMediaIndex ?? -1)}
    private var shownGIF:[Message]{
        let base=gifs.filter{m in
            if gifCategory==0{return recentGIF.contains(gifID(m))}
            if gifCategory==1{return favGIF.contains(gifID(m))}
            if gifCategory==2{return true}
            return (m.demoMediaIndex ?? 0)%5==gifCategory-3
        }
        return base.filter{query.isEmpty || ("GIF de demonstração "+gifID($0)).localizedCaseInsensitiveContains(query)}
    }
    var body:some View {
        VStack(spacing:0){
            // Only the handle/header controls dismissal. The grid keeps
            // native vertical scrolling and upward drags cannot resize it.
            VStack(spacing:0){
                Capsule().fill(pixelInk.opacity(0.38)).frame(width:40,height:5).frame(maxWidth:.infinity).frame(height:15)
                    .contentShape(Rectangle())
                    .accessibilityLabel("Fechar painel de figurinhas")
                    .accessibilityAddTraits(.isButton)
                    .accessibilityAction{onDismiss()}
                if selecting{selectionHeader}else{toolbar}
            }.contentShape(Rectangle()).simultaneousGesture(dismissPanelGesture)
            if !selecting && tab != 1 && searching {searchLine}
            Group {
                if tab==2{stickerGrid}
                else if tab==0{gifGrid}
                else{writingHelp}
            }.frame(maxWidth:.infinity,maxHeight:.infinity)
            if selecting {selectionFooter}
            else if tab==2{packBar}
            else if tab==0{gifBar}
        }.foregroundStyle(pixelInk).background(panel,in:UnevenRoundedRectangle(topLeadingRadius:30,topTrailingRadius:30))
            .clipped()
            .sheet(isPresented:$searchSheet,onDismiss:{query="";searching=false}){fullSearch}
            .sheet(isPresented:$catalog){PixelStickerCatalogView(library:library,contact:contact,onSend:onSend)}
            .pixelBottomSheet(isPresented:$packChooser){PixelStickerPackChooser(library:library,ids:selected){selected.removeAll();selecting=false}}
            .pixelBottomSheet(item:$detail){asset in
                PixelStickerKeyboardDetail(library:library,asset:asset,contact:contact,onSend:onSend,onEdit:{detail=nil;DispatchQueue.main.asyncAfter(deadline:.now()+0.32){editingAsset=asset}})
            }
            .fullScreenCover(isPresented:$create){PixelStickerEditor(library:library,contact:contact,initial:nil,onSend:onSend)}
            .fullScreenCover(item:$editingAsset){asset in PixelStickerEditor(library:library,contact:contact,initial:library.image(asset),initialAudio:library.audio(asset),initialDuration:asset.audioDuration,onSend:onSend)}
            .confirmationDialog("Remover figurinhas selecionadas?",isPresented:$removeConfirm,titleVisibility:.visible){
                Button("Remover",role:.destructive){library.remove(selected);selected.removeAll();selecting=false}
                Button("Cancelar",role:.cancel){}
            }message:{Text("As mensagens existentes não serão apagadas.")}
    }
    private var dismissPanelGesture:some Gesture{
        DragGesture(minimumDistance:10,coordinateSpace:.global)
            .onChanged{value in
                guard value.translation.height>abs(value.translation.width) else{dismissalOffset=0;return}
                dismissalOffset=max(0,value.translation.height)
            }
            .onEnded{value in
                let vertical=value.translation.height>abs(value.translation.width)
                if vertical && (value.translation.height>=60 || value.predictedEndTranslation.height>=100){
                    onDismiss()
                }else{
                    withAnimation(reduceMotion ? nil:.spring(response:0.28,dampingFraction:0.88)){dismissalOffset=0}
                }
            }
    }
    private var toolbar:some View{
        ZStack {
            HStack(spacing:0){
                tabButton(0,"GIF",nil)
                tabButton(1,"", "wand.and.stars")
                tabButton(2,"", "sticker")
            }.padding(3).frame(width:184).background(pixelInk.opacity(0.18),in:Capsule()).overlay{Capsule().strokeBorder(pixelInk.opacity(0.10))}
            HStack{
                if tab != 1{Button{query="";searchSheet=true}label:{Image(systemName:"magnifyingglass").font(.system(size:22)).foregroundStyle(pixelMuted).frame(width:44,height:44)}.buttonStyle(.plain)}
                Spacer()
                if tab==2{Button{selecting=true;selected.removeAll()}label:{Text("Gerenciar").font(.system(size:15,weight:.medium)).foregroundStyle(pixelMuted).frame(minHeight:44)}.buttonStyle(.plain)}
            }.padding(.horizontal,16)
        }.frame(height:43).padding(.bottom,5)
    }
    private func tabButton(_ value:Int,_ text:String,_ icon:String?)->some View{
        Button{tab=value;query="";if !searchSheet{searching=false}}label:{
            Group{
                if icon=="sticker"{ChatStickerGlyph().stroke(lineWidth:1.5).frame(width:19,height:19)}
                else if let icon{Image(systemName:icon).font(.system(size:19,weight:.medium))}
                else{Text(text).font(.system(size:11,weight:.bold)).padding(2).overlay{RoundedRectangle(cornerRadius:4).strokeBorder(lineWidth:1.2)}}
            }.foregroundStyle(tab==value ? pixelInk:pixelMuted).frame(maxWidth:.infinity).frame(height:27)
                .background(tab==value ? Color.black.opacity(0.45):Color.clear,in:Capsule())
        }.buttonStyle(.plain).accessibilityLabel(["GIFs","Ajuda para escrever","Figurinhas"][value]).accessibilityAddTraits(tab==value ? .isSelected:[])
    }
    private var searchLine:some View {
        ScrollView(.horizontal){HStack(spacing:5){
            Button{if searchSheet{searchFocused=true}else{searchSheet=true}}label:{Label(query.isEmpty ? "Pesquisar":query,systemImage:"magnifyingglass").font(.system(size:14)).foregroundStyle(pixelMuted).frame(width:124,height:38).background(pixelInk.opacity(0.08),in:Capsule())}.buttonStyle(.plain)
            ForEach(["Oi","Haha","Amei","Triste"],id:\.self){word in
                Button{query=word}label:{Text(word).font(.system(size:15)).padding(.horizontal,15).frame(height:38).background(pixelInk.opacity(0.08),in:Capsule())}.buttonStyle(.plain)
            }
        }.padding(.horizontal,8)}.scrollIndicators(.hidden).padding(.bottom,7)
    }
    private var fullSearch:some View{
        VStack(spacing:7){
            HStack(spacing:10){
                HStack(spacing:8){
                    Image(systemName:"magnifyingglass").foregroundStyle(pixelMuted)
                    TextField("Insira texto ou emojis",text:$query).focused($searchFocused).foregroundStyle(pixelInk).autocorrectionDisabled()
                    if !query.isEmpty{Button{query=""}label:{Image(systemName:"xmark.circle.fill").foregroundStyle(pixelMuted)}}
                }.padding(.horizontal,12).frame(height:42).background(pixelInk.opacity(0.14),in:Capsule())
                Button("Cancelar"){searchSheet=false}.font(.subheadline)
            }.padding(.horizontal,12)
            HStack(spacing:0){tabButton(0,"GIF",nil);tabButton(2,"","sticker")}.padding(3).frame(width:168).background(pixelInk.opacity(0.16),in:Capsule())
            if tab==2 {searchLine;stickerGrid}
            else {gifGrid}
        }.padding(.top,16).foregroundStyle(pixelInk).background(accountSheetBackground)
            .presentationDetents([.large]).presentationCornerRadius(32)
            .onAppear{searching=true;packKey="recent";DispatchQueue.main.asyncAfter(deadline:.now()+0.25){searchFocused=true}}
    }
    private var stickerGrid:some View{
        GeometryReader{geo in
            let margin:CGFloat=8
            let spacing:CGFloat=14
            let count=max(5,Int((geo.size.width-2*margin+spacing)/78))
            let side=max(1,(geo.size.width-2*margin-CGFloat(count-1)*spacing)/CGFloat(count))
            ScrollView{
                LazyVGrid(columns:Array(repeating:GridItem(.fixed(side),spacing:spacing),count:count),spacing:10){
                    if packKey=="recent" && query.isEmpty{
                        Button{create=true}label:{
                            PixelCreateStickerCard(side:side,accent:accent)
                        }.buttonStyle(.plain).disabled(selecting).opacity(selecting ? 0.35:1)
                            .accessibilityLabel("Criar figurinha")
                    }
                    ForEach(records){asset in stickerCell(asset).frame(width:side,height:side)}
                }.padding(.horizontal,margin).padding(.top,6)
                if records.isEmpty && packKey != "recent"{Text("Nenhuma figurinha encontrada").font(.footnote).foregroundStyle(pixelMuted).padding(22)}
            }.scrollIndicators(.hidden)
        }
    }
    private func stickerCell(_ asset:PixelStickerAsset)->some View{
        let checked=selected.contains(asset.id)
        return PixelStickerTile(library:library,asset:asset)
            .overlay(alignment:.topTrailing){if selecting{Image(systemName:checked ? "checkmark.circle.fill":"circle").font(.system(size:22)).foregroundStyle(checked ? accent:Color.gray).background(.black,in:Circle())}}
            .contentShape(Rectangle())
            .onTapGesture{if selecting{if checked{selected.remove(asset.id)}else{selected.insert(asset.id)}}else{searchSheet=false;onSend(asset);library.moveToTop([asset.id])}}
            .onLongPressGesture(minimumDuration:0.38){if !selecting{detail=asset}}
            .accessibilityLabel("Figurinha de "+asset.pack)
            .accessibilityAddTraits(selecting && checked ? [.isSelected,.isButton]:.isButton)
            .accessibilityAction{if selecting{if checked{selected.remove(asset.id)}else{selected.insert(asset.id)}}else{onSend(asset)}}
            .accessibilityAction(named:Text("Ver opções")){detail=asset}
    }
    private var gifGrid:some View{
        Group{
            if shownGIF.isEmpty{
                VStack(spacing:9){Image(systemName:"rectangle.stack").font(.system(size:53)).foregroundStyle(pixelMuted)
                    Text("Nenhum GIF encontrado").font(.system(size:16,weight:.semibold))
                    Text(gifCategory==1 ? "Você ainda não adicionou GIFs favoritos.":"Nenhum GIF local neste filtro.").font(.system(size:14)).multilineTextAlignment(.center)
                }.foregroundStyle(pixelMuted).frame(maxWidth:.infinity,maxHeight:.infinity).padding(16)
            } else {
                GeometryReader{geo in
                    let margin:CGFloat=8,gap:CGFloat=4
                    let side=max(1,(geo.size.width-margin*2-gap*2)/3)
                    // Each column scrolls in one shared viewport; independent
                    // cell heights preserve the source GIF proportions.
                    let columns=(0..<3).map{column in
                        shownGIF.enumerated().compactMap{index,message in index%3==column ? message:nil}
                    }
                    ScrollView{
                        HStack(alignment:.top,spacing:gap){
                            ForEach(0..<3,id:\.self){column in
                                LazyVStack(spacing:gap){
                                    ForEach(columns[column]){message in gifTile(message,width:side)}
                                }.frame(width:side)
                            }
                        }.padding(.horizontal,margin).padding(.top,8)
                    }.scrollIndicators(.hidden)
                }
            }
        }
    }
    private func gifTile(_ message:Message,width:CGFloat)->some View{
        let height=width/PixelGIFGeometry.aspect(message)
        return Button{
            var recent=recentGIF;recent.insert(gifID(message))
            gifRecents=recent.sorted().joined(separator:",")
            searchSheet=false;onGIF(message)
        }label:{
            DemoMediaThumbnail(message:message)
                .frame(width:width,height:height)
                .clipShape(RoundedRectangle(cornerRadius:4))
        }.buttonStyle(.plain)
        .accessibilityLabel("GIF de demonstração "+gifID(message))
        .contextMenu{
            Button(favGIF.contains(gifID(message)) ? "Remover dos favoritos":"Adicionar aos favoritos",systemImage:"star"){
                var fav=favGIF
                if fav.contains(gifID(message)){fav.remove(gifID(message))}else{fav.insert(gifID(message))}
                gifFavorites=fav.sorted().joined(separator:",")
            }
        }
    }
    private var writingHelp:some View{
        VStack(spacing:16){
            Image(systemName:"pencil.and.outline").font(.system(size:58,weight:.light)).foregroundStyle(accent)
            Text("Ajuda para escrever com o Pixel").font(.headline).multilineTextAlignment(.center)
            if draft.split(whereSeparator:{$0.isWhitespace}).count<4{
                Text("Escreva pelo menos 4 palavras para receber sugestões locais de texto e estilo.").font(.body).foregroundStyle(pixelMuted).multilineTextAlignment(.center)
            }else{
                let cleaned=draft.split(whereSeparator:{$0.isWhitespace}).joined(separator:" ")
                Button("Ajustar espaços e pontuação"){onDraft(cleaned.hasSuffix(".") ? cleaned:cleaned+".")}.padding(12).background(pixelInk.opacity(0.10),in:Capsule())
                Text("Sugestão de formatação local. IA não conectada.").font(.caption).foregroundStyle(pixelMuted)
            }
        }.padding(22).frame(maxWidth:.infinity,maxHeight:.infinity)
    }
    private var packBar:some View{
        ScrollView(.horizontal){HStack(spacing:10){
            iconButton("clock.fill",chosen:packKey=="recent",label:"Recentes"){packKey="recent"}
            iconButton("star",chosen:packKey=="favorites",label:"Favoritas"){packKey="favorites"}
            ForEach(library.packs,id:\.self){name in
                Button{packKey=name;query=""}label:{
                    PixelStickerImage(data:library.assets.first{$0.pack==name}.flatMap{library.image($0)}).frame(width:30,height:30)
                        .padding(4).background(packKey==name ? .white.opacity(0.14):.clear,in:RoundedRectangle(cornerRadius:7))
                }.buttonStyle(.plain).accessibilityLabel(name)
            }
            ForEach(PixelStickerCatalogPack.catalog.filter{!library.packs.contains($0.title)}){pack in
                Button{catalog=true}label:{Text(pack.glyphs[0]).font(.system(size:26)).overlay(alignment:.bottomTrailing){Image(systemName:"plus.circle.fill").font(.system(size:11)).foregroundStyle(accent)}}.buttonStyle(.plain).accessibilityLabel("Adicionar "+pack.title)
            }
            iconButton("square.stack.badge.plus",chosen:false,label:"Pacotes de figurinhas"){catalog=true}
        }.padding(.horizontal,9)}.scrollIndicators(.hidden).frame(height:49)
    }
    private var gifBar:some View{
        HStack(spacing:0){
            ForEach(Array(["clock","star","chart.line.uptrend.xyaxis.circle","face.smiling","heart","face.dashed","hand.thumbsup","party.popper"].enumerated()),id:\.offset){i,icon in
                Button{gifCategory=i}label:{
                    Image(systemName:icon).font(.system(size:21))
                        .foregroundStyle(gifCategory==i ? pixelInk:pixelMuted)
                        .frame(width:33,height:33)
                        .background(gifCategory==i ? pixelInk.opacity(0.14):.clear,in:Circle())
                        .frame(maxWidth:.infinity,minHeight:44)
                        .contentShape(Rectangle())
                }.buttonStyle(.plain)
                    .accessibilityLabel(["Recentes","Favoritos","Em alta","Sorrisos","Amor","Triste","Curtir","Festa"][i])
                    .accessibilityAddTraits(gifCategory==i ? .isSelected:[])
            }
        }.padding(.horizontal,8).frame(height:49)
    }
    private func iconButton(_ icon:String,chosen:Bool,label:String,action:@escaping()->Void)->some View{
        Button(action:action){Image(systemName:icon).font(.system(size:21)).foregroundStyle(chosen ? pixelInk:pixelMuted)
            .frame(width:40,height:40).background(chosen ? .white.opacity(0.14):.clear,in:RoundedRectangle(cornerRadius:10))}
            .buttonStyle(.plain).accessibilityLabel(label).accessibilityAddTraits(chosen ? .isSelected:[])
    }
    private var selectionHeader:some View{
        ZStack{Text("Editar").font(.headline);HStack{Spacer();Button("Cancelar"){selected.removeAll();selecting=false}.padding(.trailing,18)}}.frame(height:45)
    }
    private var selectionFooter:some View{
        HStack{
            Menu{
                Button("Mover para cima",systemImage:"arrow.up.circle"){library.moveToTop(selected);selected.removeAll();selecting=false}
                Button("Adicionar a pacote de figurinhas",systemImage:"square.stack.badge.plus"){packChooser=true}
            }label:{Image(systemName:"ellipsis.circle").font(.system(size:24)).frame(width:44,height:44)}.disabled(selected.isEmpty)
            Spacer(minLength:2);Text("Figurinha selecionada: \(selected.count)").font(.system(size:16,weight:.semibold)).minimumScaleFactor(0.7);Spacer(minLength:2)
            Button{removeConfirm=true}label:{Image(systemName:"trash").font(.system(size:24)).foregroundStyle(selected.isEmpty ? .gray:.red).frame(width:44,height:44)}.disabled(selected.isEmpty)
        }.padding(.horizontal,14)
    }
}

// Identical square footprint to a sticker thumbnail, with a folded-corner
// creation glyph and internal insets measured against the reference.
private struct PixelCreateStickerCard:View{
    let side:CGFloat
    let accent:Color
    private var iconSize:CGFloat{min(20,side*0.30)}
    var body:some View{
        VStack(spacing:side*0.10){
            Canvas{context,size in
                var g=context;g.scaleBy(x:size.width/20,y:size.height/20)
                var shape=Path()
                shape.move(to:CGPoint(x:8,y:0));shape.addQuadCurve(to:CGPoint(x:0,y:8),control:CGPoint(x:0,y:0))
                shape.addLine(to:CGPoint(x:0,y:12));shape.addQuadCurve(to:CGPoint(x:8,y:20),control:CGPoint(x:0,y:20))
                shape.addLine(to:CGPoint(x:13,y:20));shape.addQuadCurve(to:CGPoint(x:20,y:13),control:CGPoint(x:13,y:13))
                shape.addLine(to:CGPoint(x:20,y:8));shape.addQuadCurve(to:CGPoint(x:12,y:0),control:CGPoint(x:20,y:0));shape.closeSubpath()
                g.fill(shape,with:.color(accent))
                var fold=Path();fold.move(to:CGPoint(x:14.5,y:20));fold.addQuadCurve(to:CGPoint(x:20,y:14.5),control:CGPoint(x:14.5,y:14.5));fold.closeSubpath();g.fill(fold,with:.color(accent))
                var plus=Path();plus.move(to:CGPoint(x:10,y:6));plus.addLine(to:CGPoint(x:10,y:14));plus.move(to:CGPoint(x:6,y:10));plus.addLine(to:CGPoint(x:14,y:10))
                g.stroke(plus,with:.color(.black.opacity(0.88)),style:StrokeStyle(lineWidth:1.8,lineCap:.round))
            }.frame(width:iconSize,height:iconSize)
            Text("Criar\nfigurinha")
                .font(.system(size:min(12.5,side*0.195),weight:.semibold))
                .foregroundStyle(pixelInk).multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.8)
                .padding(.horizontal,3)
        }
        .frame(width:side,height:side)
        .background(pixelAdaptiveColor(dark:0x222625,light:0xE8EAE9),in:RoundedRectangle(cornerRadius:side*0.14,style:.continuous))
        .contentShape(RoundedRectangle(cornerRadius:side*0.14,style:.continuous))
    }
}

struct PixelStickerTile:View{
    @ObservedObject var library:PixelStickerLibrary
    let asset:PixelStickerAsset
    var body:some View{
        PixelStickerImage(data:library.image(asset)).frame(maxWidth:.infinity).aspectRatio(1,contentMode:.fit)
            .overlay(alignment:.topLeading){
                if asset.audioDuration != nil{Image(systemName:"waveform").font(.system(size:16)).foregroundStyle(.white).frame(width:25,height:25).background(.black.opacity(0.65),in:Circle()).padding(2)}
            }
    }
}

struct PixelStickerPackChooser:View{
    @Environment(\.pixelAccent) private var pixelGreen
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var library:PixelStickerLibrary
    let ids:Set<UUID>
    let finished:()->Void
    @State private var target:String?
    @State private var newName=""
    @State private var naming=false
    @State private var checked=Set<UUID>()
    var body:some View{
        VStack(spacing:22){
            AccountHeader(title:target ?? "Adicionar a pacote de figurinhas",left:.close,action:{if target != nil{target=nil}else{dismiss()}}){
                if let target {AccountCircleButton(icon:.check,label:"Concluir",tint:pixelGreen,foreground:pixelAccentActionIconInk){library.add(checked,to:target);finished();dismiss()}}
            }
            if let target {
                let choices=library.assets.filter{$0.pack==target || ids.contains($0.id)}
                ScrollView{LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:12),count:5),spacing:10){
                    ForEach(choices){asset in
                        Button{if checked.contains(asset.id){checked.remove(asset.id)}else{checked.insert(asset.id)}}label:{
                            PixelStickerTile(library:library,asset:asset).overlay(alignment:.topTrailing){
                                Image(systemName:checked.contains(asset.id) ? "checkmark.circle.fill":"circle").font(.title3).foregroundStyle(checked.contains(asset.id) ? pixelGreen:pixelMuted).background(.black,in:Circle())
                            }
                        }.buttonStyle(.plain).disabled(asset.pack==target)
                    }
                }.padding(8)}
            }else{
                AccountCard(sheet:true){
                    Button{newName="";naming=true}label:{AccountRow(title:"Novo",icon:.plus,arrow:false)}.buttonStyle(.plain)
                    ForEach(library.packs,id:\.self){name in
                        AccountDivider()
                        Button{target=name;checked=ids}label:{AccountRow(title:name,icon:.folder,value:String(library.assets.filter{$0.pack==name}.count),arrow:false)}.buttonStyle(.plain)
                    }
                }.padding(.horizontal,16)
                Spacer()
            }
        }.padding(.top,14).background(accountSheetBackground)
            .presentationDetents([.medium,.large]).pixelBottomSheetLayout([.medium,.large], radius: 34).presentationCornerRadius(34)
            .alert("Novo pacote",isPresented:$naming){
                TextField("Nome",text:$newName)
                Button("Criar"){let name=newName.trimmingCharacters(in:.whitespacesAndNewlines);if !name.isEmpty{target=String(name.prefix(50));checked=ids}}
                Button("Cancelar",role:.cancel){}
            }
    }
}

struct PixelStickerKeyboardDetail:View{
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var library:PixelStickerLibrary
    let asset:PixelStickerAsset
    let contact:String
    let onSend:(PixelStickerAsset)->Void
    let onEdit:()->Void
    @State private var remove=false
    var body:some View{
        VStack(spacing:12){
            ZStack(alignment:.topTrailing){
                PixelStickerTile(library:library,asset:asset).frame(width:196,height:196).frame(maxWidth:.infinity)
                AccountCircleButton(icon:.close,label:"Fechar"){dismiss()}
            }
            Text(asset.pack+" • Pixel").font(.subheadline).foregroundStyle(pixelMuted)
            AccountCard(sheet:true){
                row("Enviar","paperplane"){onSend(asset);dismiss()}
                AccountDivider();row("Editar figurinha","pencil",action:onEdit)
                AccountDivider();row("Mover para cima","arrow.up.circle"){library.moveToTop([asset.id]);dismiss()}
                AccountDivider();row(asset.favorite ? "Remover das favoritas":"Adicionar às favoritas","star"){library.toggleFavorite(asset);dismiss()}
                AccountDivider();row("Remover","trash",destructive:true){remove=true}
            }
            Spacer(minLength:0)
        }.padding(16).padding(.top,5).background(accountSheetBackground)
            .presentationDetents([.height(420),.large]).pixelBottomSheetLayout([.height(420),.large], radius: 36).presentationCornerRadius(36)
            .confirmationDialog("Remover figurinha?",isPresented:$remove,titleVisibility:.visible){
                Button("Remover",role:.destructive){library.remove([asset.id]);dismiss()};Button("Cancelar",role:.cancel){}
            }
    }
    private func row(_ title:String,_ icon:String,destructive:Bool=false,action:@escaping()->Void)->some View{
        Button(action:action){Label(title,systemImage:icon).foregroundStyle(destructive ? Color.red:.white).frame(maxWidth:.infinity,alignment:.leading).padding(.horizontal,18).frame(minHeight:49)}.buttonStyle(.plain)
    }
}

struct PixelStickerCatalogView:View{
    @ObservedObject var library:PixelStickerLibrary
    let contact:String
    let onSend:(PixelStickerAsset)->Void
    @State private var tab=0
    @State private var editing=false
    @State private var detail:String?
    @State private var removeName:String?
    @State private var forwarding=false
    @State private var toShare:[Message]=[]
    @Environment(\.dismiss) private var dismiss
    private var options:[PixelStickerCatalogPack]{PixelStickerCatalogPack.catalog.filter{tab != 1 || $0.plus}}
    var body:some View{
        VStack(spacing:18){
            HStack{
                Text("Figurinhas").font(.system(size:34,weight:.bold))
                Spacer()
                if tab==2{Button(editing ? "OK":"Editar"){editing.toggle()}.font(.body)}
                else{Button{dismiss()}label:{Image(systemName:"xmark").foregroundStyle(pixelMuted).frame(width:40,height:40)}.accessibilityLabel("Fechar")}
            }
            HStack(spacing:0){
                ForEach(Array(["Todos","◆ Plus","Minhas"].enumerated()),id:\.offset){i,title in
                    Button{tab=i;editing=false}label:{Text(title).font(.system(size:14,weight:tab==i ? .semibold:.regular)).frame(maxWidth:.infinity).frame(height:29).background(tab==i ? pixelSurface(0.13):.clear,in:Capsule())}.buttonStyle(.plain)
                }
            }.padding(3).background(pixelSurface(0.24),in:Capsule())
            if tab==2 && editing{
                List{
                    ForEach(library.packs,id:\.self){name in mineRow(name).listRowBackground(pixelSurface(0.09)).listRowInsets(EdgeInsets(top:5,leading:0,bottom:5,trailing:0))}
                        .onMove{library.movePacks(from:$0,to:$1)}
                        .onDelete{indices in let names=library.packs;for index in indices where names.indices.contains(index){library.removePack(names[index])}}
                    Text("Arraste para reorganizar os pacotes de figurinhas").font(.footnote).foregroundStyle(pixelMuted).listRowBackground(pixelSurface(0.09))
                }.listStyle(.plain).scrollContentBackground(.hidden).environment(\.editMode,.constant(.active))
            }else{
                ScrollView{
                    VStack(alignment:.leading,spacing:12){
                        if tab==2{
                            ForEach(library.packs,id:\.self){name in Button{detail=name}label:{mineRow(name)}.buttonStyle(.plain);Divider()}
                            if library.packs.isEmpty{Text("Nenhum pacote salvo").foregroundStyle(pixelMuted).padding(24)}
                        }else{
                            ForEach(options){pack in
                                HStack(spacing:6){
                                    VStack(alignment:.leading,spacing:7){
                                        HStack(spacing:5){Text(pack.title).font(.headline);Text(pack.plus ? "Extras":"Pixel").font(.subheadline).foregroundStyle(pixelMuted)}
                                        HStack(spacing:7){ForEach(Array(pack.glyphs.prefix(5)),id:\.self){glyph in Text(glyph).font(.system(size:37)).frame(maxWidth:.infinity)}}
                                    }
                                    Button{library.install(pack)}label:{Image(systemName:library.packs.contains(pack.title) ? "checkmark.circle":"plus.circle").font(.system(size:24)).frame(width:44,height:44)}.buttonStyle(.plain)
                                        .disabled(library.packs.contains(pack.title)).accessibilityLabel("Adicionar "+pack.title)
                                }.padding(.vertical,6);Divider()
                            }
                            AccountNote(text:"Pacotes de demonstração locais.",centered:true)
                        }
                    }
                }.scrollIndicators(.hidden)
            }
        }.foregroundStyle(pixelInk).padding(16).padding(.top,18).background(accountSheetBackground)
            .presentationDetents([.large]).presentationCornerRadius(36)
            .pixelBottomSheet(isPresented:Binding(get:{detail != nil},set:{if !$0{detail=nil}})){
                if let detail{detailSheet(detail)}
            }
            .sheet(isPresented:$forwarding){GroupMediaForwardSheet(groupID:UUID(),messages:toShare){if $0{forwarding=false}}}
            .confirmationDialog("Remover pacote?",isPresented:Binding(get:{removeName != nil},set:{if !$0{removeName=nil}}),titleVisibility:.visible){
                Button("Remover",role:.destructive){if let name=removeName{library.removePack(name)};removeName=nil;detail=nil}
                Button("Cancelar",role:.cancel){removeName=nil}
            }message:{Text("As figurinhas enviadas anteriormente permanecem nas conversas.")}
    }
    private func mineRow(_ name:String)->some View{
        VStack(alignment:.leading,spacing:10){
            Text(name).font(.headline).lineLimit(1)
            HStack(spacing:12){
                ForEach(Array(library.assets.filter{$0.pack==name}.prefix(5))){asset in PixelStickerTile(library:library,asset:asset).frame(width:48,height:48)}
                Spacer(minLength:0)
            }
        }.frame(maxWidth:.infinity,alignment:.leading).padding(.vertical,6)
    }
    private func detailSheet(_ name:String)->some View{
        VStack(spacing:16){
            AccountHeader(title:name,left:.close,action:{detail=nil}){
                AccountCircleButton(icon:.send,label:"Enviar pacote"){
                    toShare=library.assets.filter{$0.pack==name}.compactMap{asset in
                        guard let data=library.image(asset) else{return nil}
                        return Message(text:"",mine:true,kind:"sticker",duration:asset.audioDuration,photoJPEG:data,recordedAudio:library.audio(asset),stickerID:asset.id)
                    }
                    detail=nil
                    DispatchQueue.main.asyncAfter(deadline:.now()+0.32){if !toShare.isEmpty{forwarding=true}}
                }
            }
            ScrollView(.horizontal){HStack(spacing:20){ForEach(library.assets.filter{$0.pack==name}){asset in PixelStickerTile(library:library,asset:asset).frame(width:72,height:72)}}}.scrollIndicators(.hidden)
            Button{detail=nil;DispatchQueue.main.asyncAfter(deadline:.now()+0.32){removeName=name}}label:{Text("Remover").font(.headline).foregroundStyle(.red).frame(maxWidth:.infinity).frame(height:48).pixelGlass(Capsule())}.buttonStyle(.plain)
        }.padding(16).background(accountSheetBackground).presentationDetents([.height(272),.medium]).pixelBottomSheetLayout([.height(272),.medium], radius: 34).presentationCornerRadius(34)
    }
}
