import SwiftUI
import UIKit
import AVKit

/// A captured media draft belongs to this flow until the user explicitly
/// saves it in selected local conversations or their own local status.
struct PixelCameraShareFlow:View{
    let media:PixelCapturedMedia
    @EnvironmentObject private var model:PixelStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.pixelAccent) private var accent
    @AppStorage("pixel.theme.appColor") private var accentHex=pixelDefaultAccent
    @State private var caption=""
    @State private var showDestinations=false
    @State private var finished=false
    @State private var discard=false
    @FocusState private var captionFocused:Bool

    var body:some View{
        VStack(spacing:0){
            HStack{
                PixelRoundButton(icon:"xmark",size:44,glyph:22,color:.white,label:"Descartar captura"){
                    captionFocused=false;discard=true
                }
                Spacer()
                Text(media.title).font(.headline).foregroundStyle(.white)
                Spacer()
                Color.clear.frame(width:44,height:44).accessibilityHidden(true)
            }.padding(.horizontal,16).padding(.vertical,7)
            mediaPreview.frame(maxWidth:.infinity,maxHeight:.infinity)
            HStack(spacing:12){
                HStack(spacing:8){
                    Image(systemName:"camera").font(.system(size:17)).foregroundStyle(.white)
                        .accessibilityHidden(true)
                    TextField("Adicionar legenda",text:$caption,axis:.vertical)
                        .focused($captionFocused).lineLimit(1...3)
                        .foregroundStyle(.white)
                        .environment(\.colorScheme,.dark)
                        .accessibilityLabel("Legenda")
                        .onChange(of:caption){_,text in if text.count>4000{caption=String(text.prefix(4000))}}
                }.padding(.horizontal,12).frame(minHeight:44)
                    .background(Color.white.opacity(0.10),in:Capsule())
                Button{
                    captionFocused=false
                    showDestinations=true
                }label:{
                    Image(systemName:"checkmark").font(.system(size:22,weight:.semibold))
                        .foregroundStyle(pixelAccentActionIconInk)
                        .frame(width:44,height:44).background(accent,in:Circle())
                        .contentShape(Circle())
                }.buttonStyle(.plain).accessibilityLabel("Escolher destinatários")
            }.padding(.horizontal,16).padding(.vertical,10)
        }
        .background(Color.black.ignoresSafeArea())
        .sheet(isPresented:$showDestinations,onDismiss:{if finished{dismiss()}}){
            PixelMediaDestinationSheet(onConfirm:save)
                .presentationDetents([.large])
                .presentationCornerRadius(34)
                .presentationDragIndicator(.hidden)
        }
        .alert("Descartar captura?",isPresented:$discard){
            Button("Descartar",role:.destructive){cleanup();dismiss()}
            Button("Continuar editando",role:.cancel){}
        }message:{Text("A foto ou o vídeo ainda não foi salvo em nenhuma conversa.")}
        .onDisappear{if !showDestinations && !finished{cleanup()}}
    }

    @ViewBuilder private var mediaPreview:some View{
        switch media{
        case .photo(let data):
            if let photo=UIImage(data:data){Image(uiImage:photo).resizable().scaledToFit()}
            else{ContentUnavailableView("Foto indisponível",systemImage:"photo")}
        case .video(let movie):
            if !showDestinations{PixelMoviePlayer(media:movie,autoplay:false)}
            else if let data=movie.thumbnail,let photo=UIImage(data:data){Image(uiImage:photo).resizable().scaledToFit()}
            else{Color.black}
        }
    }


    private func cleanup(){if let movie=media.movie{PixelVideoFiles.removeDraft(movie)}}

    private func save(ids:Set<UUID>,status:Bool)->Bool{
        guard !finished,(!ids.isEmpty || status),ids.count+(status ? 1:0)<=8 else{return false}
        let prepared:PixelCapturedMedia
        switch media{
        case .photo(let data):
            guard let bounded=PixelPhotoJPEG.fitAttachment(data),!bounded.isEmpty else{return false}
            prepared = .photo(bounded)
        case .video(let movie):
            guard movie.url != nil else{return false}
            prepared = .video(movie)
        }
        var statusMovie:PixelVideoMedia?
        var newStatusStory:UpdateStory?
        if status{
            // Own status uses a separate owned movie; deleting it cannot
            // invalidate a message saved in any selected conversation.
            if case .video(let movie)=prepared{
                guard let duplicate=try? PixelVideoFiles.duplicateLocal(movie) else{return false}
                statusMovie=duplicate
            }
            let photo:Data?
            if case .photo(let data)=prepared{photo=data}else{photo=statusMovie?.thumbnail}
            let story=UpdateStory(id:0,name:"Meu status",time:"Agora",symbol:"camera.fill",color:2,
                caption:String(caption.prefix(4000)),photoJPEG:photo,createdAt:Date(),videoMedia:statusMovie)
            guard (try? JSONEncoder().encode(story)) != nil else{
                if let statusMovie{PixelVideoFiles.removeDraft(statusMovie)}
                return false
            }
            newStatusStory=story
        }
        if !ids.isEmpty,!model.saveCapturedMedia(prepared,caption:caption,to:ids){
            if let statusMovie{PixelVideoFiles.removeDraft(statusMovie)}
            return false
        }
        if let newStatusStory{model.publishOwnStatus(newStatusStory)}
        // With status only, the original camera movie is no longer needed.
        // With any conversations, their shared local refcount owns the movie.
        if ids.isEmpty{cleanup()}
        finished=true
        return true
    }
}

/// The reference's full-height recipient card: no duplicate photo preview,
/// persistent search, frequent and recent contacts, mirrored check circles,
/// and an explicit confirmation only after a destination is selected.
struct PixelMediaDestinationSheet:View{
    let onConfirm:(Set<UUID>,Bool)->Bool
    @EnvironmentObject private var model:PixelStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.pixelAccent) private var accent
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("pixel.demo.avatar") private var avatarIndex=0
    @State private var search=""
    @State private var selection=Set<UUID>()
    @State private var statusSelected=false
    @State private var failed=false
    @State private var scrollOffset:CGFloat=0
    private let limit=8

    private var permitted:[Conversation]{
        model.conversations.filter{model.canShareCameraMedia(to:$0)}
    }
    private var sorted:[Conversation]{
        permitted.sorted{lastActivity($0)>lastActivity($1)}
    }
    private var notes:[Conversation]{sorted.filter{$0.title.hasPrefix("Minhas notas")}}
    private var recent:[Conversation]{sorted.filter{!$0.title.hasPrefix("Minhas notas")}}
    private var frequent:[Conversation]{
        Array(recent.filter{!$0.messages.isEmpty && !$0.isBroadcast}.sorted{a,b in
            let ac=a.messages.filter(\.mine).count,bc=b.messages.filter(\.mine).count
            if ac != bc{return ac>bc}
            return lastActivity(a)>lastActivity(b)
        }.prefix(5))
    }
    private var query:String{search.trimmingCharacters(in:.whitespacesAndNewlines)}
    private var filtered:[Conversation]{
        sorted.filter{c in
            c.title.localizedCaseInsensitiveContains(query) ||
            (c.username ?? "").localizedCaseInsensitiveContains(query) ||
            (c.phone ?? "").localizedCaseInsensitiveContains(query)
        }
    }
    private var count:Int{selection.count+(statusSelected ? 1:0)}
    private var canConfirm:Bool{count>0 && count<=limit}
    private func lastActivity(_ c:Conversation)->Date{c.lastActivityAt ?? c.messages.last?.date ?? .distantPast}

    var body:some View{
        ZStack(alignment:.top){
            accountSheetBackground.ignoresSafeArea()
            ScrollView{
                VStack(alignment:.leading,spacing:15){
                    Color.clear.frame(height:58)
                        .background{GeometryReader{g in Color.clear.preference(key:PixelOffsetKey.self,value:-g.frame(in:.named("camera-destinations")).minY)}}
                    if query.isEmpty{
                        AccountCard(sheet:true){
                            statusRow
                            ForEach(notes){c in
                                AccountDivider(leading:58)
                                destinationRow(c)
                            }
                        }
                        if !frequent.isEmpty{
                            section("Contatos frequentes",people:frequent)
                        }
                        section("Conversas recentes",people:recent)
                    }else{
                        if "Meu status".localizedCaseInsensitiveContains(query){
                            AccountCard(sheet:true){statusRow}
                        }
                        if filtered.isEmpty && !"Meu status".localizedCaseInsensitiveContains(query){
                            ContentUnavailableView.search(text:query).padding(.top,35)
                        }else if !filtered.isEmpty{section("Resultados",people:filtered)}
                    }
                    Text("A mídia será registrada apenas nos destinos locais selecionados. Nenhuma mensagem será enviada para outro aparelho.")
                        .font(.footnote).foregroundStyle(pixelMuted)
                        .multilineTextAlignment(.center).frame(maxWidth:.infinity)
                        .padding(.horizontal,16).padding(.bottom,14)
                }.padding(.horizontal,16)
            }.coordinateSpace(name:"camera-destinations")
                .modifier(PixelAccountScrollTracking(offset:$scrollOffset))
                .scrollIndicators(.hidden)
                .scrollDismissesKeyboard(.interactively)
            HStack(spacing:8){
                PixelRoundButton(icon:"xmark",glyph:23,label:"Voltar à prévia"){dismiss()}
                PixelSearchField(text:$search,placeholder:"Pesquisar",glass:true)
            }.padding(.horizontal,16).padding(.vertical,8)
                .background{PixelHeaderBackdropSurface(progress:Double(min(1,max(0,scrollOffset/24))),base:accountSheetBackground)}
        }
        .safeAreaInset(edge:.bottom,spacing:0){
            if canConfirm{
                HStack(spacing:12){
                    VStack(alignment:.leading,spacing:3){
                        Text("\(count) \(count==1 ? "destino":"destinos")").font(.headline).foregroundStyle(pixelInk)
                        Text("Salvar localmente").font(.caption).foregroundStyle(pixelMuted)
                    }
                    Spacer()
                    PixelRoundButton(icon:"paperplane.fill",size:44,glyph:21,color:pixelAccentActionIconInk,tint:accent,label:"Salvar nos destinos selecionados"){
                        confirm()
                    }
                }.padding(.horizontal,20).padding(.vertical,10)
                    .background(accountSheetBackground)
                    .transition(.move(edge:.bottom).combined(with:.opacity))
            }
        }
        .alert("Não foi possível salvar a mídia",isPresented:$failed){Button("OK",role:.cancel){}}
        .onChange(of:permitted.map(\.id)){_,ids in selection.formIntersection(Set(ids))}
    }

    private func confirm(){guard canConfirm else{return};if onConfirm(selection,statusSelected){dismiss()}else{failed=true}}
    private func toggle(_ id:UUID){
        if selection.contains(id){selection.remove(id)}
        else if count<limit{selection.insert(id)}
    }
    private var statusRow:some View{
        Button{
            if statusSelected || count<limit{statusSelected.toggle()}
        }label:{
            HStack(spacing:12){
                Image("NavUpdatesOutline").renderingMode(.template).resizable().scaledToFit()
                    .foregroundStyle(pixelInk).frame(width:24,height:24)
                    .frame(width:40,height:40).background(pixelSurface(0.24),in:Circle())
                VStack(alignment:.leading,spacing:3){
                    Text("Meu status").font(.body).foregroundStyle(pixelInk)
                    Text("Somente neste dispositivo").font(.caption).foregroundStyle(pixelMuted)
                }
                Spacer(minLength:6)
                check(statusSelected)
            }.padding(.horizontal,15).frame(minHeight:54).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel("Meu status, local")
            .accessibilityAddTraits(statusSelected ? .isSelected:[])
            .disabled(!statusSelected && count>=limit)
    }

    @ViewBuilder private func section(_ title:String,people:[Conversation])->some View{
        if !people.isEmpty{
            VStack(alignment:.leading,spacing:7){
                Text(title).font(.subheadline.weight(.medium)).foregroundStyle(pixelMuted)
                    .padding(.horizontal,8).accessibilityAddTraits(.isHeader)
                AccountCard(sheet:true){
                    ForEach(people){c in
                        destinationRow(c)
                        if c.id != people.last?.id{AccountDivider(leading:60)}
                    }
                }
            }
        }
    }

    private func destinationRow(_ c:Conversation)->some View{
        let selected=selection.contains(c.id)
        let own=c.title.hasPrefix("Minhas notas")
        let subtitle=c.group ? "Grupo":c.isBroadcast ? "Lista de transmissão":own ? "@"+model.profile.handle:
            (c.username.map{ $0.hasPrefix("@") ? $0:"@"+$0 } ?? c.phone ?? "")
        return Button{withAnimation(reduceMotion ? nil:.easeInOut(duration:0.18)){toggle(c.id)}}label:{
            HStack(spacing:12){
                if c.isBroadcast{BroadcastAvatar(size:40)}
                else{Avatar(initials:own ? pixelProfileInitials(model.profile.name):c.initials,
                            color:own ? max(0,avatarIndex)%5:c.color,size:40,
                            photoJPEG:own ? model.profile.photoJPEG:c.groupPreferences?.photoJPEG)}
                VStack(alignment:.leading,spacing:3){
                    Text(c.title).font(.body).foregroundStyle(pixelInk).lineLimit(1)
                    if !subtitle.isEmpty{Text(subtitle).font(.caption).foregroundStyle(pixelMuted).lineLimit(1)}
                }
                Spacer(minLength:6)
                check(selected)
            }.padding(.horizontal,15).frame(minHeight:54).contentShape(Rectangle())
        }.buttonStyle(.plain)
            .accessibilityLabel(c.title)
            .accessibilityAddTraits(selected ? .isSelected:[])
            .disabled(!selected && count>=limit)
    }

    private func check(_ selected:Bool)->some View{
        ZStack{
            Circle().strokeBorder(pixelMuted.opacity(0.72),lineWidth:1.25).frame(width:22,height:22)
            if selected{
                Circle().fill(accent).frame(width:22,height:22)
                Image(systemName:"checkmark").font(.system(size:12,weight:.semibold)).foregroundStyle(.black)
            }
        }.frame(width:30,height:30).accessibilityHidden(true)
    }
}
