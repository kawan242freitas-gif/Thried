import SwiftUI
import UIKit
import AVFoundation
import Combine

/// Source styling participates in UIKit/SwiftUI's fluid native zoom.
struct PixelPhotoZoomSource:ViewModifier{
    let id:UUID
    let namespace:Namespace.ID?
    var cornerRadius:CGFloat
    @ViewBuilder func body(content:Content)->some View{
        if #available(iOS 18.0,*),let namespace{
            content.matchedTransitionSource(id:id,in:namespace){ configuration in
                configuration.clipShape(RoundedRectangle(cornerRadius:cornerRadius))
            }
        }else{content}
    }
}

private struct PixelViewerMedia:Identifiable{
    let parent:Message
    let display:Message
    var id:UUID{display.id}
    var isLive:Bool{display.isLivePhoto}
    var hasActualPhoto:Bool{display.photoJPEG != nil && display.videoMedia == nil}
    var hasActualMedia:Bool{hasActualPhoto || display.videoMedia?.url != nil}
    var dateLabel:String{
        let formatter=DateFormatter()
        formatter.locale=Locale(identifier:"pt_BR")
        formatter.dateFormat="dd/MM/yyyy, HH:mm"
        return formatter.string(from:parent.date)
    }
}

struct PixelChatPhotoViewer:View{
    @EnvironmentObject private var model:PixelStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.pixelAccent) private var accent
    @AppStorage("pixel.reaction.defaults.v1") private var globalReactions=""
    @AppStorage("pixel.demo.avatar") private var avatarIndex=0
    let chatID:UUID
    @State private var selected:UUID
    @State private var menuOpen=false
    @State private var allMedia=false
    @State private var forward=false
    @State private var showReply=false
    @State private var showQuickReactions=false
    @State private var reactionDetailsTarget:Message?
    @State private var voiceReplyTarget:Message?
    @State private var replyKeyboardOverlap:CGFloat=0
    @FocusState private var replyFocused:Bool
    @State private var showEmoji=false
    @State private var showEdit=false
    @State private var confirmDelete=false
    @State private var confirmStatus=false
    @State private var replyText=""
    @State private var notice:String?
    @State private var share:PixelChatMessageShare?
    @State private var livePlayer:AVPlayer?
    var onJump:(UUID)->Void

    init(chatID:UUID,initialID:UUID,onJump:@escaping(UUID)->Void){
        self.chatID=chatID;_selected=State(initialValue:initialID);self.onJump=onJump
    }
    private var chat:Conversation?{model.chat(chatID)}
    private var restricted:Bool{chat?.groupPreferences?.restricted==true}
    private var canReply:Bool{chat?.blocked != true && chat?.groupPreferences?.leftGroup != true}
    private var entries:[PixelViewerMedia]{
        (chat?.messages ?? []).flatMap{m -> [PixelViewerMedia] in
            if let album=m.albumMedia,m.isMediaAlbum{return album.map{.init(parent:m,display:$0.message(parent:m))}}
            guard ["photo","image","video","gif"].contains(m.kind ?? ""),m.photoJPEG != nil || m.videoMedia != nil || m.demoMediaIndex != nil else{return []}
            return [.init(parent:m,display:m)]
        }
    }
    private var current:PixelViewerMedia?{entries.first{$0.id==selected} ?? entries.first}
    private var quickReactions:[String]{
        let defaults=GroupReactionDefaults.normalized(chat?.groupPreferences?.defaultReactions ?? GroupReactionDefaults.fromGlobalStorage(globalReactions))
        return Array((defaults+["🎉","✨"]).reduce(into:[String]()){result,value in if !result.contains(value){result.append(value)}}.prefix(7))
    }
    private var viewerMotion:Animation?{reduceMotion ? nil:.easeInOut(duration:0.22)}
    var body:some View{
        GeometryReader{geo in
            let top=geo.safeAreaInsets.top
            let bottom=geo.safeAreaInsets.bottom
            let fullHeight=geo.size.height+top+bottom
            ZStack(alignment:.top){
                Color.black.ignoresSafeArea()
                if let current{
                    mediaSurface(current,width:geo.size.width,height:max(120,fullHeight-bottom-78-(current.isLive ? top+54:top+12)))
                        .padding(.top,current.isLive ? top+54:top+12)
                        .allowsHitTesting(!showReply && reactionDetailsTarget==nil)
                    LinearGradient(colors:[.black,.black.opacity(0.70),.clear],startPoint:.top,endPoint:.bottom)
                        .frame(height:top+88).allowsHitTesting(false)
                    if showReply{
                        Color.black.opacity(0.49).ignoresSafeArea().contentShape(Rectangle())
                            .onTapGesture{closeReply()}.accessibilityHidden(true)
                    }
                    if showQuickReactions && !showReply{
                        Color.black.opacity(0.001).contentShape(Rectangle())
                            .onTapGesture{withAnimation(viewerMotion){showQuickReactions=false}}
                            .accessibilityHidden(true)
                    }
                    if !showReply {
                        viewerFooter(current, width:geo.size.width, bottom:bottom)
                    }
                    header(current,top:top)
                    if current.isLive {
                        viewerLiveControl(current, top:top)
                    }
                    if menuOpen{
                        Color.black.opacity(0.001).ignoresSafeArea().contentShape(Rectangle()).onTapGesture{menuOpen=false}.accessibilityHidden(true)
                    }
                    viewerMenu(current,width:geo.size.width,top:top)
                    // The viewer stays full-height. Only the reply panel
                    // moves with the measured native keyboard frame.
                    if showReply{
                        inlineReplyPanel(current)
                            .frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.bottom)
                            .padding(.bottom,max(bottom,replyKeyboardOverlap))
                            .transition(.opacity)
                    }
                    if let target=reactionDetailsTarget{
                        Color.black.opacity(0.5).ignoresSafeArea().contentShape(Rectangle())
                            .onTapGesture{withAnimation(viewerMotion){reactionDetailsTarget=nil}}
                            .accessibilityHidden(true)
                        reactionDetails(target).transition(.move(edge:.bottom))
                    }
                }else{
                    ContentUnavailableView("Mídia indisponível",systemImage:"photo")
                    PixelRoundButton(icon:"chevron.left",color:.white,label:"Voltar"){dismiss()}
                        .frame(maxWidth:.infinity,alignment:.leading).padding(.leading,16).padding(.top,top+1)
                }
            }.ignoresSafeArea(.container)
        }
        .ignoresSafeArea(.keyboard,edges:.bottom)
        .overlay {
            if showEmoji, let current {
                PixelEmojiInlineOverlay(current: current.parent.reaction ?? "", onClose: closeEmojiPicker) { emoji in
                    model.toggleReaction(emoji, message: current.parent.id, in: chatID)
                }
                .transition(.move(edge: .bottom))
                .zIndex(20)
            }
        }
        .preferredColorScheme(.dark)
        .onChange(of:selected){_,_ in stopLive();menuOpen=false;showQuickReactions=false;showEmoji=false;reactionDetailsTarget=nil;closeReply()}
        .onReceive(NotificationCenter.default.publisher(for:UIResponder.keyboardWillChangeFrameNotification)){updateReplyKeyboard($0)}
        .onReceive(NotificationCenter.default.publisher(for:UIResponder.keyboardWillHideNotification)){notification in
            withAnimation(reduceMotion ? nil:.easeInOut(duration:keyboardDuration(notification))){replyKeyboardOverlap=0}
            if showReply{closeReply()}
        }
        .onChange(of:scenePhase){_,phase in if phase != .active{stopLive()}}
        .onDisappear{stopLive()}
        .onReceive(NotificationCenter.default.publisher(for:.AVPlayerItemDidPlayToEndTime)){note in
            if let item=note.object as? AVPlayerItem,let active=livePlayer?.currentItem,item===active{stopLive()}
        }
        .sheet(isPresented:$allMedia){allMediaSheet}
        .sheet(isPresented:$forward){
            if let current{GroupMediaForwardSheet(groupID:chatID,messages:[current.display]){success in if success{forward=false}}}
        }
        .sheet(item:$share){payload in PixelChatActivitySheet(payload:payload)}
        .sheet(isPresented:$showEdit){
            if let current,let data=current.display.photoJPEG{
                PixelViewerPhotoEditor(data:data){edited in
                    if model.sendPhoto(edited,to:chatID){showEdit=false}else{notice="Não foi possível salvar a cópia."}
                }
            }
        }
        .pixelBottomSheet(item:$voiceReplyTarget){target in
            PixelVoiceRecorderSheet{data,duration in
                if !model.sendRecording(data,duration:duration,to:chatID,replyingTo:target){notice="Não foi possível salvar a resposta de voz."}
            }
        }
        .confirmationDialog("Apagar mídia?",isPresented:$confirmDelete,titleVisibility:.visible){
            Button("Apagar para mim",role:.destructive){deleteCurrent(everyone:false)}
            if current?.parent.mine==true{Button("Apagar para todos (prévia local)",role:.destructive){deleteCurrent(everyone:true)}}
            Button("Cancelar",role:.cancel){}
        }message:{Text(current?.parent.isMediaAlbum==true ? "Esta ação remove o álbum inteiro.":"Esta ação afeta somente esta conversa local.")}
        .confirmationDialog("Adicionar ao Meu status?",isPresented:$confirmStatus,titleVisibility:.visible){
            Button("Adicionar ao status local"){saveStatus()}
            Button("Cancelar",role:.cancel){}
        }message:{Text("A nova mídia terá sua própria duração de 24 horas. Nada será publicado fora deste dispositivo.")}
        .alert(notice ?? "Aviso",isPresented:Binding(get:{notice != nil},set:{if !$0{notice=nil}})){
            Button("OK",role:.cancel){notice=nil}
        }
    }

    private func viewerFooter(_ entry:PixelViewerMedia,width:CGFloat,bottom:CGFloat)->some View {
                    VStack(spacing:0){
                        Spacer(minLength:0)
                        if !entry.parent.text.isEmpty && !entry.parent.isMediaAlbum{
                            Text(entry.parent.text).font(.subheadline).foregroundStyle(.white)
                                .lineLimit(2).padding(8).background(.black.opacity(0.55),in:RoundedRectangle(cornerRadius:10)).padding(.horizontal,16)
                        }
                        if canReply{
                            if showQuickReactions{quickReactionBar(entry,width:width).padding(.horizontal,12).padding(.bottom,7)
                                .frame(maxWidth:.infinity,alignment:.trailing)
                                .transition(.scale(scale:0.82,anchor:.bottomTrailing).combined(with:.opacity))}
                            else if let reaction=entry.parent.reaction{
                                viewerReactionBadge(entry, reaction:reaction)
                            }
                            replyBar(entry).padding(.horizontal,12).padding(.bottom,9)
                        }
                        filmstrip
                        actionDock(entry,width:width).padding(.top,10).padding(.bottom,bottom+1)
                    }
    }
    private func viewerReactionBadge(_ entry:PixelViewerMedia,reaction:String)->some View {
                                Button{openReactionDetails(entry.parent)}label:{
                                    PixelMessageReactionBadge(emoji:reaction).frame(width:44,height:36).contentShape(Rectangle())
                                }.buttonStyle(.plain).accessibilityLabel("Reação "+reaction).accessibilityHint("Mostrar detalhes da reação")
                                    .frame(maxWidth:.infinity,alignment:.trailing).padding(.trailing,12).padding(.bottom,2)
                                    .transition(.scale(scale:0.82,anchor:.bottomTrailing).combined(with:.opacity))
    }
    private func viewerLiveControl(_ entry:PixelViewerMedia,top:CGFloat)->some View {
                        HStack{
                            Button{toggleLive(entry)}label:{
                                HStack(spacing:7){
                                    ZStack{
                                        Circle().strokeBorder(.white.opacity(0.9),style:StrokeStyle(lineWidth:0.8,dash:[1,1])).frame(width:20,height:20)
                                        Circle().strokeBorder(.white,lineWidth:0.9).frame(width:15,height:15)
                                        Image(systemName:livePlayer==nil ? "play.fill":"pause.fill").font(.system(size:8)).foregroundStyle(.white)
                                    }
                                    Text("Live").font(.system(size:16))
                                }.foregroundStyle(.white).padding(.horizontal,11).frame(height:30).pixelGlass(Capsule(),interactive:true)
                            }.buttonStyle(.plain).accessibilityLabel(livePlayer==nil ? "Reproduzir Live Photo":"Parar Live Photo")
                            Spacer()
                        }.padding(.horizontal,16).padding(.top,top+65)
    }
    private func viewerMenu(_ entry:PixelViewerMedia,width:CGFloat,top:CGFloat)->some View {
                    PixelGlassMorphMenu(expanded:$menuOpen,menuWidth:min(250,width-32),menuHeight:110,anchor:.topTrailing,glyph:23,
                        accessory:PixelMorphAccessory(icon:.pencil,label:"Editar foto",action:{openEdit(entry)}),triggerColor:.white){
                        VStack(spacing:0){
                            PixelMorphMenuRow(title:"Todas as mídias",icon:"photo.on.rectangle"){menuOpen=false;allMedia=true}
                            PixelMorphMenuRow(title:"Ir para mensagem",icon:"bubble.left"){menuOpen=false;onJump(entry.parent.id);dismiss()}
                        }.padding(.vertical,4)
                    }.padding(.trailing,16).padding(.top,top+1)
                        .frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.topTrailing)
                        .allowsHitTesting(!showReply && reactionDetailsTarget==nil)
    }

    private func header(_ entry:PixelViewerMedia,top:CGFloat)->some View{
        HStack{
            PixelRoundButton(icon:"chevron.left",glyph:23,color:.white,label:"Voltar"){dismiss()}
            Spacer(minLength:0)
            Color.clear.frame(width:100,height:44).accessibilityHidden(true)
        }.overlay{
            VStack(spacing:2){
                Text(entry.parent.mine ? "Você":chat?.title ?? "Contato").font(.system(size:15,weight:.medium)).lineLimit(1)
                Text(entry.dateLabel).font(.system(size:12)).lineLimit(1)
            }.foregroundStyle(.white).padding(.horizontal,105)
        }.padding(.horizontal,16).padding(.top,top+1)
    }
    @ViewBuilder private func mediaSurface(_ entry:PixelViewerMedia,width:CGFloat,height:CGFloat)->some View{
        ZStack{
            if let livePlayer,entry.isLive{PixelLiveMotionLayer(player:livePlayer)}
            else if let movie=entry.display.videoMedia{PixelMoviePlayer(media:movie,autoplay:false).id(entry.id)}
            else if entry.display.kind=="gif"{
                let fit=PixelGIFGeometry.fit(aspect:PixelGIFGeometry.aspect(entry.display),maximum:CGSize(width:width,height:height))
                DemoMediaThumbnail(message:entry.display).frame(width:fit.width,height:fit.height)
                    .accessibilityLabel("GIF de demonstração")
            }
            else if let data=entry.display.photoJPEG,let ui=UIImage(data:data){
                Image(uiImage:ui).resizable().scaledToFit().frame(width:width,height:height)
            }else{
                DemoMediaThumbnail(message:entry.display).frame(width:width,height:min(height,width*1.34))
                VStack{Spacer();Text("Prévia ilustrativa").font(.caption2).padding(5).background(.black.opacity(0.55),in:Capsule())}.padding(12)
            }
        }.frame(width:width,height:height).clipped().contentShape(Rectangle())
            .onLongPressGesture(minimumDuration:0.32){if entry.isLive{startLive(entry)}}
    }
    private var filmstrip:some View{
        ScrollViewReader{reader in
            ScrollView(.horizontal){
                LazyHStack(spacing:2){
                    ForEach(entries){entry in
                        Button{
                            if selected != entry.id{stopLive();selected=entry.id}
                        }label:{
                            DemoMediaThumbnail(message:entry.display)
                                .frame(width:entry.id==current?.id ? 39:23,height:39)
                                .clipped()
                                .overlay{if entry.id==current?.id{Rectangle().strokeBorder(.white.opacity(0.8),lineWidth:1.2)}}
                        }.buttonStyle(.plain).id(entry.id).accessibilityLabel(entry.parent.mine ? "Mídia enviada por você":"Mídia recebida")
                            .accessibilityAddTraits(entry.id==current?.id ? .isSelected:[])
                    }
                }.padding(.horizontal,2)
            }.frame(height:40).scrollIndicators(.hidden)
                .onAppear{reader.scrollTo(current?.id ?? selected,anchor:.center)}
                .onChange(of:selected){_,id in withAnimation(.easeInOut(duration:0.22)){reader.scrollTo(id,anchor:.center)}}
        }
    }
    private func replyBar(_ entry:PixelViewerMedia)->some View{
        HStack(spacing:10){
            Button{openReply()}label:{
                Text("Responder...").font(.system(size:15)).foregroundStyle(.white)
                    .frame(maxWidth:.infinity,minHeight:44,alignment:.leading).padding(.leading,12)
            }.buttonStyle(.plain)
            if entry.parent.reaction==nil{
                ForEach(["❤️","🙏"],id:\.self){emoji in
                    Button{applyReaction(emoji,entry:entry)}label:{
                        Text(emoji).font(.system(size:25)).frame(width:34,height:44)
                    }.buttonStyle(.plain).accessibilityLabel("Reagir "+emoji)
                }
                Button{withAnimation(viewerMotion){showQuickReactions.toggle()}}label:{
                    ZStack(alignment:.topTrailing){
                        Image(systemName:"face.smiling").font(.system(size:24))
                        Image(systemName:"plus").font(.system(size:9,weight:.semibold)).offset(x:2,y:-1)
                    }.foregroundStyle(.white).frame(width:39,height:44)
                }.buttonStyle(.plain).accessibilityLabel("Mais reações")
            }
        }.padding(.horizontal,8).frame(height:44).pixelGlass(Capsule(),interactive:true)
    }
    private func actionDock(_ entry:PixelViewerMedia,width:CGFloat)->some View{
        HStack{
            PixelRoundButton(icon:"square.and.arrow.up",size:48,color:.white,label:"Compartilhar"){
                guard !restricted,entry.hasActualMedia else{notice="A mídia original não está disponível para compartilhar.";return}
                var messages=[entry.display]
                if let movie=entry.display.livePhotoMotion{messages.append(Message(text:"",mine:true,kind:"video",duration:movie.duration,photoJPEG:movie.thumbnail,videoMedia:movie))}
                share=PixelChatMessageShare.prepare(messages)
            }.disabled(restricted)
            Spacer(minLength:8)
            HStack(spacing:0){
                dockButton("arrowshape.turn.up.right",label:"Encaminhar"){stopLive();forward=true}.disabled(restricted)
                Button{stopLive();confirmStatus=true}label:{
                    PixelViewerStatusGlyph().frame(width:27,height:27).frame(width:52,height:48).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityLabel("Adicionar ao status").disabled(restricted)
                dockButton(entry.parent.starred==true ? "star.fill":"star",label:"Favoritar"){model.toggleStar(entry.parent.id,in:chatID)}
            }.padding(.horizontal,2).pixelGlass(Capsule(),interactive:true)
            Spacer(minLength:8)
            PixelRoundButton(icon:"trash",size:48,color:.white,label:"Apagar"){confirmDelete=true}
        }.padding(.horizontal,max(12,min(36,(width-272)/2))).foregroundStyle(.white)
    }
    private func dockButton(_ icon:String,label:String,action:@escaping()->Void)->some View{
        Button(action:action){Image(systemName:icon).font(.system(size:24)).foregroundStyle(.white).frame(width:52,height:48).contentShape(Rectangle())}
            .buttonStyle(.plain).accessibilityLabel(label)
    }
    private var allMediaSheet:some View{
        VStack(spacing:10){
            AccountHeader(title:"Todas as mídias",left:.close,action:{allMedia=false}){EmptyView()}.padding(.top,12)
            GeometryReader{geo in
                let side=max(1,(geo.size.width-6)/4)
                ScrollView{
                    LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:2),count:4),spacing:2){
                        ForEach(entries){entry in
                            Button{selected=entry.id;allMedia=false}label:{
                                DemoMediaThumbnail(message:entry.display,showPlayButton:entry.display.kind=="video")
                                    .frame(width:side,height:side).clipped()
                                    .overlay(alignment:.topLeading){if entry.isLive{DemoLivePhotoBadge().padding(4)}}
                            }.buttonStyle(.plain).accessibilityLabel(chatMessageSnippet(entry.display))
                        }
                    }
                }.scrollIndicators(.hidden)
            }
        }.background(pixelBackground).presentationDetents([.large]).presentationDragIndicator(.hidden)
    }
    private func openReply(){
        guard canReply else{return}
        showQuickReactions=false;menuOpen=false;reactionDetailsTarget=nil
        replyText=""
        withAnimation(viewerMotion){showReply=true}
        DispatchQueue.main.async{if showReply{replyFocused=true}}
    }
    private func closeReply(){
        replyFocused=false
        withAnimation(viewerMotion){showReply=false;replyKeyboardOverlap=0}
    }
    private func keyboardDuration(_ note:Notification)->Double{
        min(0.4,max(0.1,(note.userInfo?[UIResponder.keyboardAnimationDurationUserInfoKey] as? NSNumber)?.doubleValue ?? 0.25))
    }
    private func updateReplyKeyboard(_ note:Notification){
        guard showReply,let frame=(note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? NSValue)?.cgRectValue,
              let window=UIApplication.shared.connectedScenes.compactMap({$0 as? UIWindowScene})
                .filter({$0.activationState == .foregroundActive}).flatMap(\.windows).first(where:{$0.isKeyWindow}) else{return}
        let local=window.convert(frame,from:window.screen.coordinateSpace)
        let overlap=window.bounds.intersection(local)
        let docked = !overlap.isNull && overlap.height>=100 && overlap.width>=window.bounds.width*0.8 && local.maxY>=window.bounds.maxY-3
        withAnimation(reduceMotion ? nil:.easeInOut(duration:keyboardDuration(note))){replyKeyboardOverlap=docked ? overlap.height:0}
    }
    private func inlineReplyPanel(_ entry:PixelViewerMedia)->some View{
        let senderColor=entry.parent.mine ? Color(red:0.98,green:0.35,blue:0.58):accent
        let label=entry.display.kind=="video" ? "Vídeo":entry.display.kind=="gif" ? "GIF":"Foto"
        let symbol=entry.display.kind=="video" ? "video.fill":"camera.fill"
        let hasText = !replyText.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty
        return VStack(spacing:8){
            HStack(spacing:9){
                VStack(alignment:.leading,spacing:5){
                    Text(entry.parent.mine ? "Você":chat?.title ?? "Contato").font(.system(size:16,weight:.semibold)).foregroundStyle(senderColor)
                    Label(label,systemImage:symbol).font(.system(size:13)).foregroundStyle(.white.opacity(0.72))
                }.padding(.leading,13)
                Spacer(minLength:8)
                DemoMediaThumbnail(message:entry.display)
                    .frame(width:52,height:65).clipped()
            }.frame(height:65)
                .background(Color(white:0.11),in:RoundedRectangle(cornerRadius:12))
                .overlay(alignment:.leading){Rectangle().fill(senderColor).frame(width:4)}
                .clipShape(RoundedRectangle(cornerRadius:12))
                .padding(.horizontal,7)
            HStack(alignment:.bottom,spacing:8){
                TextField("",text:$replyText,axis:.vertical)
                    .font(.system(size:17)).foregroundStyle(.white)
                    .lineLimit(1...4).focused($replyFocused).tint(accent)
                    .padding(.horizontal,14).padding(.vertical,8)
                    .frame(minHeight:40)
                    .background(Color(white:0.22),in:Capsule())
                    .overlay{Capsule().strokeBorder(.white.opacity(0.12),lineWidth:0.6)}
                    .accessibilityLabel("Resposta à mídia")
                Button{
                    if hasText{
                        if model.send(replyText,to:chatID,replyingTo:entry.parent){closeReply()}
                        else{notice="Não foi possível salvar a resposta."}
                    }else{
                        let target=entry.parent
                        closeReply();stopLive()
                        DispatchQueue.main.asyncAfter(deadline:.now()+0.28){voiceReplyTarget=target}
                    }
                }label:{
                    Image(systemName:hasText ? "arrow.up":"mic.fill")
                        .font(.system(size:20,weight:.medium)).foregroundStyle(pixelAccentActionIconInk)
                        .frame(width:40,height:40).background(accent,in:Circle())
                        .frame(minWidth:44,minHeight:44)
                }.buttonStyle(.plain).accessibilityLabel(hasText ? "Enviar resposta":"Gravar resposta de voz")
            }.padding(.horizontal,10)
        }.padding(.vertical,8)
            .background(Color(white:0.14))
            .accessibilityElement(children:.contain)
            .accessibilityAction(.escape){closeReply()}
    }
    private func quickReactionBar(_ entry:PixelViewerMedia,width:CGFloat)->some View{
        let cell=max(27,min(42,(width-80)/8))
        return HStack(spacing:1){
            ForEach(quickReactions,id:\.self){emoji in
                Button{applyReaction(emoji,entry:entry)}label:{
                    Text(emoji).font(.system(size:min(29,cell*0.72)))
                        .frame(width:cell,height:49)
                }.buttonStyle(.plain).accessibilityLabel("Reagir "+emoji)
            }
            Button{
                withAnimation(viewerMotion){showQuickReactions=false;showEmoji=true}
            }label:{
                Image(systemName:"plus").font(.system(size:22,weight:.medium)).foregroundStyle(.white.opacity(0.72))
                    .frame(width:35,height:35).background(.white.opacity(0.15),in:Circle())
                    .frame(width:cell,height:49)
            }.buttonStyle(.plain).accessibilityLabel("Todos os emojis")
        }.padding(.horizontal,7).frame(height:55)
            .pixelGlass(Capsule(),interactive:true)
            .accessibilityElement(children:.contain)
    }
    private func closeEmojiPicker(){withAnimation(viewerMotion){showEmoji=false}}
    private func applyReaction(_ emoji:String,entry:PixelViewerMedia){
        withAnimation(viewerMotion){
            model.toggleReaction(emoji,message:entry.parent.id,in:chatID)
            showQuickReactions=false
        }
    }
    private func openReactionDetails(_ message:Message){
        withAnimation(viewerMotion){showQuickReactions=false;reactionDetailsTarget=message}
    }
    private func reactionDetails(_ target:Message)->some View{
        let live=chat?.messages.first(where:{$0.id==target.id})
        return PixelMessageReactionDetails(reaction:live?.reaction,previous:target.reaction ?? "",
            initials:pixelProfileInitials(model.profile.name),profilePhoto:model.profile.photoJPEG,avatarIndex:avatarIndex,
            onOpenPicker:{
                withAnimation(viewerMotion){reactionDetailsTarget=nil;showEmoji=true}
            },
            onRemove:{if let reaction=live?.reaction{withAnimation(viewerMotion){model.toggleReaction(reaction,message:target.id,in:chatID)}}},
            onRestore:{if live?.reaction==nil,let previous=target.reaction{withAnimation(viewerMotion){model.toggleReaction(previous,message:target.id,in:chatID)}}},
            onClose:{withAnimation(viewerMotion){reactionDetailsTarget=nil}})
    }
    private func startLive(_ entry:PixelViewerMedia){
        guard livePlayer==nil else{return}
        guard let url=entry.display.livePhotoMotion?.url else{notice="O movimento original desta Live Photo não está disponível; apenas a imagem de prévia foi salva.";return}
        let player=AVPlayer(url:url);livePlayer=player;player.play()
    }
    private func toggleLive(_ entry:PixelViewerMedia){if livePlayer != nil{stopLive()}else{startLive(entry)}}
    private func stopLive(){livePlayer?.pause();livePlayer=nil}
    private func openEdit(_ entry:PixelViewerMedia){
        guard entry.hasActualPhoto,canReply else{notice="A foto original não está disponível para edição.";return}
        stopLive();showEdit=true
    }
    private func deleteCurrent(everyone:Bool){
        guard let entry=current else{return}
        let next=entries.first{$0.parent.id != entry.parent.id}?.id
        stopLive()
        if everyone{model.deleteForEveryoneDemo([entry.parent.id],from:chatID)}
        else{model.removeMessage(entry.parent.id,from:chatID)}
        if let next{selected=next}else{dismiss()}
    }
    private func saveStatus(){
        guard let entry=current,!restricted,entry.hasActualMedia else{notice="A mídia original não está disponível para o status.";return}
        var movie:PixelVideoMedia?
        if let video=entry.display.videoMedia{
            guard let copy=try? PixelVideoFiles.duplicateLocal(video) else{notice="Não foi possível copiar o vídeo.";return}
            movie=copy
        }
        let story=UpdateStory(id:0,name:"Meu status",time:"Agora",symbol:"camera.fill",color:2,photoJPEG:entry.display.photoJPEG ?? movie?.thumbnail,createdAt:Date(),videoMedia:movie)
        guard (try? JSONEncoder().encode(story)) != nil else{if let movie{PixelVideoFiles.removeDraft(movie)};return}
        model.publishOwnStatus(story)
        notice="Mídia salva no Meu status local."
    }
}

private struct PixelViewerPhotoEditor:View{
    @Environment(\.dismiss) private var dismiss
    let data:Data
    let onSave:(Data)->Void
    @State private var turns=0
    var body:some View{
        VStack(spacing:16){
            AccountHeader(title:"Editar foto",left:.close,action:{dismiss()}){
                AccountPill(text:"Salvar cópia"){save()}
            }.padding(.top,12)
            if let image=UIImage(data:data){
                Image(uiImage:image).resizable().scaledToFit().rotationEffect(.degrees(Double(turns)*90)).frame(maxWidth:.infinity,maxHeight:.infinity)
            }
            Button{turns=(turns+1)%4}label:{Label("Girar",systemImage:"rotate.right").padding(12).pixelGlass(Capsule(),interactive:true)}.buttonStyle(.plain)
            AccountNote(text:"A edição será salva como uma nova foto local, sem alterar a original.",centered:true)
        }.background(pixelBackground).presentationDetents([.large])
    }
    private func save(){
        guard let image=UIImage(data:data) else{return}
        let size=turns.isMultiple(of:2) ? image.size:CGSize(width:image.size.height,height:image.size.width)
        let format=UIGraphicsImageRendererFormat();format.scale=1
        let output=UIGraphicsImageRenderer(size:size,format:format).image{context in
            let c=context.cgContext;c.translateBy(x:size.width/2,y:size.height/2);c.rotate(by:CGFloat(turns)*CGFloat.pi/2)
            image.draw(in:CGRect(x:-image.size.width/2,y:-image.size.height/2,width:image.size.width,height:image.size.height))
        }
        if let jpeg=PixelPhotoJPEG.normalize(output,maxDimension:1600),let bounded=PixelPhotoJPEG.fitAttachment(jpeg){onSave(bounded)}
    }
}

private struct PixelViewerStatusGlyph:View{
    var body:some View{
        Canvas{g,b in
            let scale=b.width/28
            var ctx=g;ctx.scaleBy(x:scale,y:scale)
            let style=StrokeStyle(lineWidth:1.8,lineCap:.round,lineJoin:.round)
            let center=CGPoint(x:12,y:15)
            let inner=Path(ellipseIn:CGRect(x:6,y:9,width:12,height:12))
            ctx.stroke(inner,with:.color(.white),style:style)
            for (a,b) in [(8.0,85.0),(101.0,178.0),(194.0,268.0)]{
                var path=Path()
                path.addArc(center:center,radius:10,startAngle:.degrees(a),endAngle:.degrees(b),clockwise:false)
                ctx.stroke(path,with:.color(.white),style:style)
            }
            var plus=Path();plus.move(to:CGPoint(x:19,y:5));plus.addLine(to:CGPoint(x:27,y:5));plus.move(to:CGPoint(x:23,y:1));plus.addLine(to:CGPoint(x:23,y:9))
            ctx.stroke(plus,with:.color(.white),style:style)
        }
    }
}
