import SwiftUI
import Foundation

// Media browser for exactly the current group's saved local messages. No
// library access or export of files is implied by the illustrative assets.
struct GroupMediaView:View{
    @EnvironmentObject private var model:PixelStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.pixelAccent) private var accent
    @State private var mediaTabBarToken=UUID()
    @State private var category:Category = .media
    @State private var selecting=false
    @State private var selected:Set<UUID>=[]
    @State private var preview:Message?
    @State private var showMessage:UUID?
    @State private var deleteConfirmation=false
    @State private var forward=false
    @State private var notice:String?
    @State private var mediaHeaderHeight:CGFloat=62
    @State private var mediaScrollOffset:CGFloat=0

    let id:UUID

    private enum Category:String,CaseIterable,Identifiable{
        case media="Mídia",links="Links",docs="Docs"
        var id:String{rawValue}
    }
    private var group:Conversation?{model.chat(id)}
    private var messages:[Message]{(group?.messages ?? []).sorted{$0.date>$1.date}}
    private var media:[Message]{messages.filter{["photo","image","video","gif","album"].contains($0.kind ?? "")}}
    private var links:[Message]{messages.filter{!pixelMessageLinks($0).isEmpty}}
    private var documents:[Message]{messages.filter{["document","file"].contains($0.kind ?? "") || $0.documentMetadata != nil}}
    private var items:[Message]{
        switch category{
        case .media:return media
        case .links:return links
        case .docs:return documents
        }
    }
    private var active:[Message]{items.filter{selected.contains($0.id)}}
    private var allStarred:Bool{!active.isEmpty && active.allSatisfy{$0.starred==true}}
    private var chosenCountText:String{
        let count=active.count
        return "\(count) "+(count==1 ? "selecionado":"selecionados")
    }

    var body:some View{
        mediaLayout
        .onChange(of:category){_,_ in mediaScrollOffset=0}
        .onChange(of:items.isEmpty){_,empty in if empty{mediaScrollOffset=0}}
        .background(pixelBackground.ignoresSafeArea())
        .toolbar(.hidden,for:.navigationBar).toolbar(.hidden,for:.tabBar)
        .onAppear{model.setMediaScreenVisible(mediaTabBarToken,true)}
        .onDisappear{model.setMediaScreenVisible(mediaTabBarToken,false)}
        .sheet(item:$preview){message in
            previewSheet(message)
        }
        .navigationDestination(item:$showMessage){messageID in
            ChatView(id:id,initialMessageID:messageID)
        }
        .sheet(isPresented:$forward){
            GroupMediaForwardSheet(groupID:id,messages:active){result in
                forward=false
                if result{finishSelection()}
            }
        }
        .confirmationDialog("Apagar itens selecionados?",isPresented:$deleteConfirmation,titleVisibility:.visible){
            Button("Apagar para mim",role:.destructive){
                let ids=active.map(\.id)
                for messageID in ids {model.removeMessage(messageID,from:id)}
                finishSelection()
            }
            Button("Cancelar",role:.cancel){}
        }message:{Text("Os itens serão removidos somente da conversa local.")}
        .alert("Pixel",isPresented:Binding(get:{notice != nil},set:{if !$0{notice=nil}})){
            Button("OK",role:.cancel){notice=nil}
        }message:{Text(notice ?? "")}
        .onChange(of:items.map(\.id)){_,new in
            selected=selected.intersection(Set(new))
            if new.isEmpty{finishSelection()}
        }
    }

    private var mediaLayout:some View{
        GeometryReader{geo in
            let top=geo.safeAreaInsets.top
            let bottom=geo.safeAreaInsets.bottom
            let headerInset=top+mediaHeaderHeight
            ZStack(alignment:.top){
                pixelBackground.ignoresSafeArea()
                if items.isEmpty{
                    emptyState.padding(.top,headerInset).padding(.bottom,bottom)
                }else{
                    ScrollView{
                        VStack(spacing:0){
                            Color.clear.frame(height:0)
                                .background{GeometryReader{g in
                                    Color.clear.preference(key:PixelOffsetKey.self,value:headerInset-g.frame(in:.named("group-media-scroll")).minY)
                                }}
                            switch category{
                            case .media:mediaGrid
                            case .links:linksList
                            case .docs:documentsList
                            }
                        }
                    }
                    .coordinateSpace(name:"group-media-scroll")
                    .contentMargins(.top,headerInset,for:.scrollContent)
                    .modifier(PixelAccountScrollTracking(offset:$mediaScrollOffset))
                    .scrollIndicators(.hidden)
                    .scrollBounceBehavior(.always,axes:.vertical)
                    // Reserve room for the last item and action controls in
                    // the content, not by shortening the visible scroll view.
                    .contentMargins(.bottom,bottom+(selecting ? 72:0),for:.scrollContent)
                    .id(category)
                }
                if selecting && !items.isEmpty{
                    VStack{Spacer(minLength:0);selectionFooter.padding(.bottom,bottom)}
                }
                VStack(spacing:0){
                    Color.clear.frame(height:top)
                    header.background{GeometryReader{g in
                        Color.clear.preference(key:AccountHeaderHeightKey.self,value:g.size.height)
                    }}
                }
                .background{PixelScrollHeaderBackdrop(offset:mediaScrollOffset,base:pixelBackground)}
                .zIndex(1)
            }
            .onPreferenceChange(AccountHeaderHeightKey.self){mediaHeaderHeight=$0}
            .ignoresSafeArea(.container,edges:[.top,.bottom])
        }
    }

    private var header:some View{
        ZStack{
            if selecting && category == .media{
                Text(chosenCountText).font(.system(size:17,weight:.semibold)).lineLimit(1)
                    .padding(.horizontal,56)
            }else if selecting || items.isEmpty{
                segment
            }else{
                HStack(spacing:10){
                    Color.clear.frame(width:44,height:44).accessibilityHidden(true)
                    Spacer(minLength:0)
                    segment
                    Spacer(minLength:0)
                    Button{
                        selecting=true;selected.removeAll()
                    }label:{
                        Text("Selecionar")
                            .font(.system(size:17,weight:.medium))
                            .lineLimit(1).minimumScaleFactor(0.70)
                            .padding(.horizontal,13).frame(height:44)
                            .pixelGlass(Capsule(),interactive:true)
                    }.buttonStyle(.plain)
                }
            }
            HStack{
                if !selecting{
                    PixelRoundButton(icon:"chevron.left",glyph:23,label:"Voltar"){dismiss()}
                }
                Spacer(minLength:0)
                if selecting{
                    PixelRoundButton(icon:"xmark",glyph:23,label:"Concluir seleção"){finishSelection()}
                }
            }
        }
        .padding(.horizontal,16).padding(.vertical,8)
    }
    private var segment:some View{
        HStack(spacing:0){
            ForEach(Category.allCases){item in
                Button{
                    if category != item{
                        category=item
                        selected.removeAll()
                    }
                }label:{
                    Text(item.rawValue)
                        .font(.system(size:15,weight:.medium))
                        .foregroundStyle(pixelInk)
                        .lineLimit(1).minimumScaleFactor(0.77)
                        .padding(.horizontal,10).frame(minHeight:40)
                        .background(category==item ? pixelAdaptiveColor(dark:0x0E0E0E,light:0xDFDFDF):Color.clear,in:Capsule())
                }.buttonStyle(.plain)
                    .accessibilityAddTraits(category==item ? .isSelected:[])
            }
        }.padding(3).pixelGlass(Capsule())
    }

    private var emptyState:some View{
        let title:String
        let description:String
        let symbol:String
        switch category{
        case .media:
            title="Nenhuma mídia";description="Fotos e vídeos enviados e recebidos no grupo";symbol="photo.on.rectangle.angled"
        case .links:
            title="Nenhum link";description="Links enviados e recebidos no grupo";symbol="link"
        case .docs:
            title="Nenhum documento";description="Documentos enviados e recebidos no grupo";symbol="doc"
        }
        return VStack(spacing:0){
            PixelControlGlyph(name:symbol,size:68,color:accent)
                .padding(.bottom,27)
            Text(title).font(.system(size:23,weight:.semibold))
                .padding(.bottom,10)
            Text(description+" “"+(group?.title ?? "Grupo")+"” aparecerão nesta tela.")
                .font(.system(size:17))
                .multilineTextAlignment(.center).fixedSize(horizontal:false,vertical:true)
        }.padding(.horizontal,28).frame(maxWidth:.infinity,maxHeight:.infinity)
    }

    private var mediaGrid:some View{
        VStack(spacing:16){
            LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:2),count:4),spacing:2){
                ForEach(media){message in
                    Button{choose(message)}label:{
                        Color.clear.aspectRatio(1,contentMode:.fit)
                            .overlay{
                                GroupMediaTile(message:message)
                            }.overlay{
                                if selecting && selected.contains(message.id){
                                    Color.white.opacity(0.55)
                                }
                            }
                            .overlay(alignment:.bottomTrailing){
                                if selecting && selected.contains(message.id){selectionIndicator(true).padding(6)}
                            }
                            .clipped()
                    }.buttonStyle(.plain)
                        .accessibilityLabel(mediaTypeTitle(message))
                        .accessibilityAddTraits(selected.contains(message.id) ? .isSelected:[])
                }
            }
            Text(mediaCount).font(.subheadline).foregroundStyle(pixelMuted)
        }.padding(.bottom,12)
    }
    private var mediaCount:String{
        let photos=media.filter{$0.kind=="photo" || $0.kind=="image"}.count+media.flatMap{$0.albumMedia ?? []}.filter{!$0.isVideo}.count
        let videos=media.filter{$0.kind=="video"}.count+media.flatMap{$0.albumMedia ?? []}.filter(\.isVideo).count
        let gifs=media.filter{$0.kind=="gif"}.count
        var counts:[String]=[]
        if photos>0{counts.append("\(photos) "+(photos==1 ? "foto":"fotos"))}
        if videos>0{counts.append("\(videos) "+(videos==1 ? "vídeo":"vídeos"))}
        if gifs>0{counts.append("\(gifs) "+(gifs==1 ? "GIF":"GIFs"))}
        return counts.joined(separator:", ")
    }
    private func mediaTypeTitle(_ m:Message)->String{
        if m.isMediaAlbum{return "\(m.albumMedia?.count ?? 0) mídias"}
        if m.kind=="video"{return "Vídeo · "+chatDuration(m.duration)}
        if m.kind=="gif"{return "GIF"}
        return m.isLivePhoto ? "Foto animada":"Foto"
    }

    private var linksList:some View{
        LazyVStack(alignment:.leading,spacing:0,pinnedViews:.sectionHeaders){
            ForEach(months(links)){section in
                Section{
                    ForEach(section.items){message in
                        Button{choose(message)}label:{
                            HStack(alignment:.center,spacing:12){
                                if selecting{selectionIndicator(selected.contains(message.id))}
                                VStack(spacing:5){
                                    ForEach(pixelMessageLinks(message),id:\.self){url in
                                        SearchLinkCard(message:message,url:url)
                                    }
                                }
                            }.padding(.horizontal,16).padding(.vertical,10)
                        }.buttonStyle(.plain)
                        .accessibilityAddTraits(selected.contains(message.id) ? .isSelected:[])
                        Divider().overlay(pixelDivider).padding(.leading,16)
                    }
                }header:{monthHeader(section.label)}
            }
        }
    }
    private var documentsList:some View{
        LazyVStack(alignment:.leading,spacing:0,pinnedViews:.sectionHeaders){
            ForEach(months(documents)){section in
                Section{
                    ForEach(section.items){message in
                        Button{choose(message)}label:{documentRow(message)}
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(selected.contains(message.id) ? .isSelected:[])
                        Divider().overlay(pixelDivider).padding(.leading,selecting ? 56:16)
                    }
                }header:{monthHeader(section.label)}
            }
        }
    }
    private func documentRow(_ message:Message)->some View{
        HStack(spacing:9){
            if selecting{
                selectionIndicator(selected.contains(message.id)).frame(width:31)
                    .padding(.trailing,2)
            }
            GroupFileGlyph(extensionLabel:groupDocumentExtension(message))
                .frame(width:51,height:66)
            VStack(alignment:.leading,spacing:4){
                Text(groupDocumentName(message))
                    .font(.system(size:17))
                    .foregroundStyle(Color.white)
                    .lineLimit(2)
                Text(groupDocumentSubtitle(message))
                    .font(.system(size:15))
                    .foregroundStyle(pixelMuted)
                    .lineLimit(2)
            }.frame(maxWidth:.infinity,alignment:.leading)
        }.padding(.horizontal,16).padding(.vertical,15)
            .frame(minHeight:96).contentShape(Rectangle())
    }

    private func monthHeader(_ label:String)->some View{
        Text(label).font(.system(size:15))
            .padding(.horizontal,8).frame(maxWidth:.infinity,minHeight:44,alignment:.leading)
            .background(Color(white:0.125))
            .accessibilityAddTraits(.isHeader)
    }
    private struct MonthSection:Identifiable{
        let id:Date
        let label:String
        let items:[Message]
    }
    private func months(_ source:[Message])->[MonthSection]{
        var cal=Calendar.current
        cal.locale=Locale(identifier:"pt_BR")
        let now=Date()
        let grouped=Dictionary(grouping:source){m in
            cal.dateInterval(of:.month,for:m.date)?.start ?? m.date
        }
        let formatter=DateFormatter()
        formatter.locale=Locale(identifier:"pt_BR")
        formatter.dateFormat="MMMM 'de' yyyy"
        return grouped.keys.sorted(by:>).map{month in
            let label=cal.isDate(month,equalTo:now,toGranularity:.month) ? "Neste mês":formatter.string(from:month).capitalized
            return MonthSection(id:month,label:label,items:grouped[month] ?? [])
        }
    }

    private func selectionIndicator(_ isSelected:Bool)->some View{
        ZStack{
            Circle().strokeBorder(isSelected ? Color.white:Color(white:0.36),lineWidth:1.5)
            if isSelected{
                Circle().fill(accent).padding(1)
                Image(systemName:"checkmark").font(.system(size:13,weight:.bold)).foregroundStyle(.white)
            }
        }.frame(width:21,height:21).accessibilityHidden(true)
    }
    private var selectionFooter:some View{
        HStack{
            if category == .media{
                shareSelectionButton;Spacer()
                starSelectionButton;Spacer()
            }else{
                footerButton(icon:"arrowshape.turn.up.right",label:"Encaminhar"){forward=true};Spacer()
                starSelectionButton;Spacer()
                shareSelectionButton;Spacer()
            }
            footerButton(icon:"trash",label:"Apagar"){deleteConfirmation=true}
        }
        .padding(.horizontal,28).padding(.bottom,18)
    }
    private var starSelectionButton:some View{
        footerButton(icon:allStarred ? "star.slash":"star",label:allStarred ? "Remover favoritos":"Favoritar"){
            let ids=active.filter{($0.starred==true)==allStarred}.map(\.id)
            for messageID in ids{model.toggleStar(messageID,in:id)}
        }
    }
    private var shareSelectionButton:some View{
        footerButton(icon:"square.and.arrow.up",label:"Compartilhar"){
            guard group?.groupPreferences?.restricted != true else{notice="Compartilhamento desativado na conversa restrita.";return}
            if category == .links{
                notice="Os links podem ser compartilhados na prévia de cada mensagem. Não há envio externo automático."
            }else{
                notice="Os arquivos desta demonstração local ainda não estão disponíveis para compartilhamento."
            }
        }
    }
    private func footerButton(icon:String,label:String,action:@escaping()->Void)->some View{
        PixelRoundButton(icon:icon,size:48,glyph:23,color:active.isEmpty ? Color(white:0.45):.white,label:label,action:action)
            .disabled(active.isEmpty)
    }
    private func choose(_ message:Message){
        if selecting{
            if selected.contains(message.id){selected.remove(message.id)}
            else{selected.insert(message.id)}
        }else{preview=message}
    }
    private func finishSelection(){selected.removeAll();selecting=false}
    @ViewBuilder private func previewSheet(_ message:Message)->some View{
        if message.isMediaAlbum{PixelAlbumViewer(message:message)}else{
        VStack(spacing:16){
            AccountHeader(title:group?.title ?? "Grupo",left:.close,leftLabel:"Fechar",action:{preview=nil}){EmptyView()}.padding(.top,14)
            Text(message.date.formatted(date:.numeric,time:.shortened)).font(.footnote).foregroundStyle(pixelMuted)
            Spacer(minLength:0)
            if let movie=message.videoMedia{
                PixelMoviePlayer(media:movie,autoplay:true)
                if group?.groupPreferences?.restricted != true,let url=movie.url{
                    ShareLink(item:url){Label("Compartilhar vídeo",systemImage:"square.and.arrow.up")}
                }
                Text("Vídeo armazenado localmente.").font(.caption).foregroundStyle(pixelMuted)
            }else if media.contains(where:{$0.id==message.id}){
                Color.clear.aspectRatio(message.kind=="gif" ? 1.5:1,contentMode:.fit)
                    .overlay{GroupMediaTile(message:message)}.clipped()
                Text(message.photoJPEG != nil ? "Foto armazenada localmente.":"Mídia ilustrativa da demonstração local.").font(.caption).foregroundStyle(pixelMuted)
            }else if documents.contains(where:{$0.id==message.id}){
                GroupFileGlyph(extensionLabel:groupDocumentExtension(message)).frame(width:78,height:100)
                Text(groupDocumentName(message)).font(.title3.weight(.semibold))
                    .multilineTextAlignment(.center)
                Text(groupDocumentSubtitle(message)).foregroundStyle(pixelMuted)
                Text("Somente metadados locais. O arquivo não foi carregado.").font(.caption).foregroundStyle(pixelMuted)
            }else{
                ForEach(pixelMessageLinks(message),id:\.self){url in
                    SearchLinkCard(message:message,url:url)
                    if group?.groupPreferences?.restricted != true{ShareLink(item:url){Label("Compartilhar link",systemImage:"square.and.arrow.up")}
                        .font(.subheadline).foregroundStyle(accent)}
                }
            }
            Spacer(minLength:0)
            if media.contains(where:{$0.id==message.id}) && !message.text.isEmpty{
                Text(message.text).multilineTextAlignment(.center).padding(.horizontal,16)
            }
            Button{
                let target=message.id
                preview=nil
                DispatchQueue.main.asyncAfter(deadline:.now()+0.3){showMessage=target}
            }label:{
                Text("Mostrar na conversa").foregroundStyle(accent)
                    .font(.body.weight(.semibold))
                    .frame(maxWidth:.infinity,minHeight:44)
                    .pixelGlass(Capsule(),interactive:true)
            }.buttonStyle(.plain).padding(.bottom,20)
        }.padding(.horizontal,16)
            .background(pixelBackground.ignoresSafeArea())
            .presentationDetents([.large]).presentationCornerRadius(34)
            .presentationDragIndicator(.hidden)
        }
    }
}

private struct GroupMediaTile:View{
    let message:Message
    var body:some View{
        ZStack(alignment:.topLeading){
            if message.isMediaAlbum || message.demoMediaIndex != nil || message.photoJPEG != nil{DemoMediaThumbnail(message:message)}
            else{
                ZStack{
                    Color(white:0.15)
                    Image(systemName:message.kind=="video" ? "video.fill":"photo.fill").font(.title2).foregroundStyle(pixelMuted)
                }
            }
            if message.isLivePhoto{DemoLivePhotoBadge().padding(4)}
            if message.isMediaAlbum{Text("\(message.albumMedia?.count ?? 0)").font(.caption.bold()).foregroundStyle(.white).padding(5).background(.black.opacity(0.55),in:Capsule()).padding(4)}
            if message.kind=="gif" || message.kind=="video"{
                VStack(spacing:0){
                    Spacer()
                    HStack{
                        if message.kind=="video"{
                            Image(systemName:"video.fill").font(.system(size:12,weight:.semibold))
                            Spacer(minLength:1)
                            Text(chatDuration(message.duration)).font(.system(size:12,weight:.medium)).monospacedDigit()
                        }else{PixelGIFBadge();Spacer(minLength:0)}
                    }.foregroundStyle(.white).padding(4)
                        .background(LinearGradient(colors:[.clear,.black.opacity(0.60)],startPoint:.top,endPoint:.bottom))
                }
            }
        }.clipped().accessibilityHidden(true)
    }
}
private func groupDocumentName(_ message:Message)->String{
    let metadata=message.documentMetadata?.fileName.trimmingCharacters(in:.whitespacesAndNewlines) ?? ""
    if !metadata.isEmpty{return metadata}
    let text=message.text.trimmingCharacters(in:.whitespacesAndNewlines)
    return text.isEmpty ? "Documento":text
}
private func groupDocumentExtension(_ message:Message)->String{
    (groupDocumentName(message) as NSString).pathExtension.lowercased()
}
private func groupDocumentSubtitle(_ message:Message)->String{
    var pieces:[String]=[]
    if let bytes=message.documentMetadata?.bytes,bytes>=0{
        let formatter=ByteCountFormatter();formatter.countStyle = .file
        formatter.allowedUnits=[.useBytes,.useKB,.useMB,.useGB]
        pieces.append(formatter.string(fromByteCount:Int64(bytes)))
    }
    let ext=groupDocumentExtension(message)
    pieces.append(ext.isEmpty ? (message.documentMetadata?.typeLabel ?? "Documento"):ext)
    return pieces.joined(separator:" · ")
}

// Bespoke folded file glyph with extension badge, rather than a generic icon.
private struct GroupFileGlyph:View{
    let extensionLabel:String
    var body:some View{
        GeometryReader{geo in
            let w=geo.size.width,h=geo.size.height
            let fold=min(w*0.28,h*0.3),r:CGFloat=5
            ZStack(alignment:.center){
                Path{p in
                    p.move(to:CGPoint(x:r,y:0));p.addLine(to:CGPoint(x:w-fold,y:0))
                    p.addLine(to:CGPoint(x:w,y:fold));p.addLine(to:CGPoint(x:w,y:h-r))
                    p.addQuadCurve(to:CGPoint(x:w-r,y:h),control:CGPoint(x:w,y:h))
                    p.addLine(to:CGPoint(x:r,y:h))
                    p.addQuadCurve(to:CGPoint(x:0,y:h-r),control:CGPoint(x:0,y:h))
                    p.addLine(to:CGPoint(x:0,y:r))
                    p.addQuadCurve(to:CGPoint(x:r,y:0),control:CGPoint.zero);p.closeSubpath()
                }.fill(Color(white:0.255))
                Path{p in
                    p.move(to:CGPoint(x:r,y:0));p.addLine(to:CGPoint(x:w-fold,y:0))
                    p.addLine(to:CGPoint(x:w,y:fold));p.addLine(to:CGPoint(x:w,y:h-r))
                    p.addQuadCurve(to:CGPoint(x:w-r,y:h),control:CGPoint(x:w,y:h))
                    p.addLine(to:CGPoint(x:r,y:h))
                    p.addQuadCurve(to:CGPoint(x:0,y:h-r),control:CGPoint(x:0,y:h))
                    p.addLine(to:CGPoint(x:0,y:r));p.addQuadCurve(to:CGPoint(x:r,y:0),control:CGPoint.zero);p.closeSubpath()
                }.stroke(Color(white:0.46),lineWidth:1)
                Path{p in
                    p.move(to:CGPoint(x:w-fold,y:0));p.addLine(to:CGPoint(x:w-fold,y:fold-r))
                    p.addQuadCurve(to:CGPoint(x:w-fold+r,y:fold),control:CGPoint(x:w-fold,y:fold))
                    p.addLine(to:CGPoint(x:w,y:fold))
                }.stroke(Color(white:0.46),lineWidth:1)
                Text(extensionLabel.isEmpty ? "DOC":String(extensionLabel.uppercased().prefix(4)))
                    .font(.system(size:min(11,w*0.22),weight:.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal,4).padding(.vertical,3)
                    .background(Color(white:0.43),in:RoundedRectangle(cornerRadius:2))
                    .offset(y:h*0.10)
            }
        }.accessibilityHidden(true)
    }
}

struct GroupMediaForwardSheet:View{
    @EnvironmentObject private var model:PixelStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.pixelAccent) private var accent
    let groupID:UUID
    let messages:[Message]
    var completion:(Bool)->Void
    @State private var search=""
    @State private var recipients=Set<UUID>()
    @State private var error=false
    private var chats:[Conversation]{
        model.conversations.filter{$0.id != groupID && $0.locked != true && $0.blocked != true && $0.groupPreferences?.leftGroup != true && (search.isEmpty || $0.title.localizedCaseInsensitiveContains(search))}
    }
    var body:some View{
        VStack(spacing:12){
            AccountHeader(title:"Encaminhar",left:.close,leftLabel:"Cancelar",action:{dismiss()}){
                AccountPill(text:"Enviar",color:recipients.isEmpty ? pixelMuted:accent){
                    guard !recipients.isEmpty,model.chat(groupID)?.groupPreferences?.restricted != true else{return}
                    var success=true
                    for recipient in recipients{
                        for m in messages{
                            let ok:Bool
                            if let album=m.albumMedia,m.isMediaAlbum{ok=model.sendMediaAlbum(album,text:m.text,to:recipient)}
                            else if m.kind=="sticker"{ok=model.sendSticker(m.photoJPEG,assetID:m.stickerID,audio:m.recordedAudio,duration:m.duration,to:recipient)}
                            else if let video=m.videoMedia{ok=model.sendVideo(video,text:m.text,to:recipient)}
                            else if let photo=m.photoJPEG{ok=model.sendPhoto(photo,text:m.text,to:recipient,liveMotion:m.livePhotoMotion)}
                            else if let audio=m.recordedAudio,let duration=m.duration{ok=model.sendRecording(audio,duration:duration,to:recipient)}
                            else if (m.kind==nil || m.kind=="text" || m.kind=="link") && !m.text.isEmpty {ok=model.send(m.text,to:recipient)}
                            else{ok=model.send("Referência local: "+chatMessageSnippet(m),to:recipient)}
                            success=success && ok
                        }
                    }
                    if success{completion(true)}else{error=true}
                }.disabled(recipients.isEmpty)
            }.padding(.top,14)
            PixelSearchField(text:$search,placeholder:"Pesquisar",glass:true).padding(.horizontal,16)
            AccountNote(text:"Fotos, vídeos e áudios salvos serão encaminhados localmente; outros itens mantêm suas referências de texto.",centered:true)
            ScrollView{
                AccountCard(sheet:true){
                    ForEach(chats){chat in
                        Button{
                            if recipients.contains(chat.id){recipients.remove(chat.id)}else{recipients.insert(chat.id)}
                        }label:{
                            HStack(spacing:12){
                                Avatar(initials:chat.initials,color:chat.color,size:40,photoJPEG:chat.groupPreferences?.photoJPEG)
                                Text(chat.title).foregroundStyle(pixelInk).lineLimit(1)
                                Spacer(minLength:0)
                                Image(systemName:recipients.contains(chat.id) ? "checkmark.circle.fill":"circle")
                                    .foregroundStyle(recipients.contains(chat.id) ? accent:pixelMuted)
                                    .font(.system(size:23))
                            }.padding(.horizontal,16).frame(minHeight:51)
                        }.buttonStyle(.plain)
                        if chat.id != chats.last?.id{AccountDivider(leading:68)}
                    }
                }.padding(.horizontal,16)
            }.scrollIndicators(.hidden)
        }.background(accountSheetBackground).presentationDetents([.large])
            .presentationCornerRadius(38)
            .alert("Não foi possível encaminhar todas as referências",isPresented:$error){Button("OK",role:.cancel){}}
    }
}

