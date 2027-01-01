import SwiftUI
import UIKit

struct AccountConversationSettings:View{
    @Environment(\.pixelAccent) private var pixelGreen
    
    @EnvironmentObject private var model:PixelStore
    @AppStorage("pixel.keepArchived") private var keepArchived=true
    @AppStorage("pixel.chats.savePhotos") private var photos=false
    @AppStorage("pixel.chats.stickers") private var stickers=true
    @AppStorage(PixelConversationSettingsNotices.storageKey) private var seenNotices=Data()
    @State private var archive=false
    @State private var destructive:String?
    var body:some View{AccountPage("Conversas",keepTab:true,right:{EmptyView()}){
        ForEach(PixelConversationSettingsNotices.pending(in:seenNotices)){notice in
            AccountCard{
                VStack(alignment:.leading,spacing:9){
                    Label("Novidade em Conversas",systemImage:"sparkles").font(.subheadline.weight(.semibold))
                        .foregroundStyle(pixelGreen)
                    Text(notice.title).font(.headline).foregroundStyle(pixelInk)
                    Text(notice.detail).font(.subheadline).foregroundStyle(pixelMuted)
                        .fixedSize(horizontal:false,vertical:true)
                    Button("Entendi"){
                        seenNotices=PixelConversationSettingsNotices.acknowledge(notice.id,in:seenNotices)
                    }.foregroundStyle(pixelGreen).font(.body.weight(.semibold))
                        .frame(minHeight:44)
                }.frame(maxWidth:.infinity,alignment:.leading).padding(16)
            }.padding(.top,24)
        }
        NavigationLink{AccountReactionsView()}label:{AccountCard{AccountRow(title:"Reações padrão",value:"◆")}}.buttonStyle(.plain).padding(.top,35)
        AccountCard{AccountToggle(title:"Salvar no Fotos",value:$photos)}.padding(.top,35);AccountNote(text:"Preferência para salvar fotos e vídeos recebidos.")
        AccountCard{AccountToggle(title:"Sugestões de figurinhas",value:$stickers)}.padding(.top,24);AccountNote(text:"Veja sugestões de figurinhas conforme você digita uma mensagem.")
        AccountCard{NavigationLink{AccountBackupView()}label:{AccountRow(title:"Backup de conversas")}.buttonStyle(.plain);AccountDivider();NavigationLink{ChatExportView()}label:{AccountRow(title:"Exportar conversa")}.buttonStyle(.plain)}.padding(.top,24)
        NavigationLink{ChatTranscriptionView()}label:{AccountCard{AccountRow(title:"Transcrição de mensagens de voz")}}.buttonStyle(.plain).padding(.top,35)
        NavigationLink{ChatPrivateProcessing()}label:{AccountCard{AccountRow(title:"Processamento Privado")}}.buttonStyle(.plain).padding(.top,35)
        AccountCard{AccountToggle(title:"Manter conversas arquivadas",value:$keepArchived)}.padding(.top,35);AccountNote(text:"As conversas permanecerão arquivadas quando você receber novas mensagens.")
        NavigationLink{ChatTransferView()}label:{AccountCard{AccountRow(title:"Transferir histórico de conversas",arrow:false,color:pixelGreen)}}.buttonStyle(.plain).padding(.top,24);AccountNote(text:"Transferir suas conversas para outro celular.")
        AccountCard{Button{archive=true}label:{AccountRow(title:"Arquivar todas as conversas",arrow:false,color:pixelGreen)}.buttonStyle(.plain);AccountDivider();Button{destructive="Limpar"}label:{AccountRow(title:"Limpar todas as conversas",arrow:false,color:.red)}.buttonStyle(.plain);AccountDivider();Button{destructive="Apagar"}label:{AccountRow(title:"Apagar todas as conversas",arrow:false,color:.red)}.buttonStyle(.plain)}.padding(.top,24)
        AccountNote(text:"As opções de rede e mídia são locais; não há sincronização de contas.")
    }.confirmationDialog("Deseja arquivar todas as conversas?",isPresented:$archive,titleVisibility:.visible){Button("Arquivar todas",role:.destructive){for chat in model.conversations where !chat.archived && chat.locked != true{model.toggleArchive(chat.id)}};Button("Cancelar",role:.cancel){}}.sheet(isPresented:Binding(get:{destructive != nil},set:{if !$0{destructive=nil}})){if let action=destructive{ChatDestructiveSheet(action:action)}}}
}
struct ChatDestructiveSheet:View{
    @Environment(\.dismiss) private var dismiss
    @FocusState private var confirmationFocused:Bool
    let action:String
    @State private var confirm=""
    @State private var notice=false

    var body:some View{
        VStack(spacing:0){
            // The header is outside the scrollable region and keeps its
            // original height when iOS reduces the viewport for the keyboard.
            AccountHeader(title:action+" conversas",left:.close,leftLabel:"Fechar",action:{
                confirmationFocused=false
                dismiss()
            }){EmptyView()}
            .fixedSize(horizontal:false,vertical:true)
            .padding(.top,15)
            .padding(.bottom,12)
            .background(accountSheetBackground)
            .zIndex(1)

            ScrollView{
                VStack(alignment:.leading,spacing:24){
                    warning
                    AccountSectionLabel(title:"Confirmação da ação")
                        .fixedSize(horizontal:false,vertical:true)
                    AccountCard(sheet:true){
                        AccountRow(title:"País",value:"Brasil",arrow:false)
                        AccountDivider()
                        TextField("Digite CONFIRMAR para testar",text:$confirm)
                            .textInputAutocapitalization(.characters)
                            .autocorrectionDisabled()
                            .submitLabel(.done)
                            .focused($confirmationFocused)
                            .onSubmit{confirmationFocused=false}
                            .padding(20)
                            .frame(minHeight:56)
                    }.padding(.horizontal,16)
                    Button{
                        confirmationFocused=false
                        notice=true
                    }label:{
                        AccountCard(sheet:true){
                            Text(action+" todas as conversas")
                                .foregroundStyle(.red)
                                .multilineTextAlignment(.center)
                                .fixedSize(horizontal:false,vertical:true)
                                .padding(.vertical,12)
                                .frame(maxWidth:.infinity,minHeight:51)
                        }
                    }.buttonStyle(.plain).padding(.horizontal,16)
                        .disabled(confirm != "CONFIRMAR")
                    AccountNote(text:"Prévia visual. Nenhuma conversa será apagada nesta tela.")
                        .fixedSize(horizontal:false,vertical:true)
                }.padding(.top,12).padding(.bottom,24)
                    .frame(maxWidth:.infinity,alignment:.leading)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            // Respect the system keyboard safe area: only this viewport
            // becomes shorter; text and controls retain their intrinsic size.
            .frame(maxWidth:.infinity,maxHeight:.infinity)
        }
        .background(accountSheetBackground.ignoresSafeArea(.container,edges:.bottom))
        .presentationDetents([.large])
        .presentationCornerRadius(38)
        .alert("Demonstração",isPresented:$notice){Button("OK",role:.cancel){dismiss()}}
    }
    private var warning:some View{
        HStack(alignment:.top,spacing:18){
            Image(systemName:"exclamationmark.triangle")
                .font(.system(size:25)).foregroundStyle(.red)
                .accessibilityHidden(true)
            VStack(alignment:.leading,spacing:10){
                Text(action+" suas conversas vai:").font(.system(size:17,weight:.semibold))
                    .fixedSize(horizontal:false,vertical:true)
                Text("• Apagar o histórico de mensagens deste dispositivo\n• Remover as mídias enviadas e recebidas")
                    .font(.system(size:15))
                    .fixedSize(horizontal:false,vertical:true)
            }
            .frame(maxWidth:.infinity,alignment:.leading)
        }.padding(.horizontal,30)
    }
}
struct ChatTranscriptionView:View{
    @Environment(\.pixelAccent) private var pixelGreen
    
    @AppStorage("pixel.chats.transcription") private var mode="Manualmente"
    @AppStorage("pixel.chats.transcriptionLanguage") private var language="português (Brasil)"
    @State private var choose=false
    var body:some View{AccountPage("Transcrição de mensagens de voz",keepTab:true,right:{EmptyView()}){PrivacyArtwork(icon:.document,large:true).padding(.top,18);Text("Leia suas mensagens\nde voz").font(.system(size:28,weight:.bold)).multilineTextAlignment(.center).frame(maxWidth:.infinity).padding(.vertical,20);Text("Escolha como gostaria de receber as transcrições. Você pode mudar essa configuração a qualquer momento.").font(.system(size:17)).multilineTextAlignment(.center).padding(.horizontal,12).padding(.bottom,45);AccountSectionLabel(title:"Receber transcrições");AccountCard{ForEach([("Automaticamente","Gere transcrições de todas as mensagens de voz."),("Manualmente","Toque em Transcrever quando quiser uma transcrição."),("Nunca","Não mostrar as transcrições.")],id:\.0){title,sub in Button{mode=title}label:{HStack{VStack(alignment:.leading,spacing:4){Text(title).font(.system(size:17));Text(sub).font(.system(size:13)).foregroundStyle(pixelMuted)};Spacer();if mode==title{AccountGlyph(icon:.check,color:pixelGreen,size:21)}}.padding(20).contentShape(Rectangle())}.buttonStyle(.plain);if title != "Nunca"{AccountDivider()}}};if mode != "Nunca"{AccountSectionLabel(title:"Configurações da transcrição").padding(.top,26);Button{choose=true}label:{AccountCard{AccountRow(title:"Idioma de transcrição",value:language)}}.buttonStyle(.plain)};AccountNote(text:"Transcrições de gravações selecionadas usam o reconhecimento de fala local, quando disponível no iPhone.")}.sheet(isPresented:$choose){ChatLanguageSheet(selection:$language)}}
}
struct ChatLanguageSheet:View{
    @Environment(\.pixelAccent) private var pixelGreen
    
    @Environment(\.dismiss) private var dismiss
    @Binding var selection:String
    var onSave:()->Void={}
    @State private var draft=""
    @State private var search=""
    let langs=PixelVoiceLanguages.pairs.map{$0.0}
    var body:some View{VStack(spacing:12){AccountHeader(title:"Idioma de transcrição",left:.close,action:{dismiss()}){AccountCircleButton(icon:.check,label:"Salvar",tint:pixelGreen){selection=draft;onSave();dismiss()}};PixelSearchField(text:$search,placeholder:"Buscar",glass:true).padding(.horizontal,16);ScrollView{VStack(spacing:0){AccountCard(sheet:true){AccountNote(text:"Qual é o idioma da maioria das mensagens de voz que você recebe? Você pode mudar o idioma selecionado quando quiser em Configurações.")}.padding(.bottom,26);AccountSectionLabel(title:"No dispositivo");AccountCard(sheet:true){ForEach(langs.filter{search.isEmpty || $0.range(of:search,options:[.caseInsensitive,.diacriticInsensitive]) != nil},id:\.self){x in Button{draft=x}label:{AccountChoiceRow(title:x,selected:draft==x)}.buttonStyle(.plain);AccountDivider()}}}.padding(16)}.scrollIndicators(.hidden)}.padding(.top,15).background(accountSheetBackground).presentationDetents([.large]).presentationCornerRadius(38).onAppear{draft=selection}}
}
struct ChatPrivateProcessing:View{
    @AppStorage("pixel.chats.privateProcessing") private var enabled=false
    @AppStorage("pixel.chats.internetSearch") private var internet=false
    var body:some View{AccountPage("Processamento Privado",keepTab:true,right:{EmptyView()}){PrivacyArtwork(icon:.lock,large:true).padding(.vertical,22);Text("Recursos de processamento privado para aproveitar melhor o Pixel.").font(.system(size:17,weight:.semibold)).padding(20);Text("O processamento privado é uma proposta de recurso. Nesta versão, nenhuma mensagem é enviada a serviços de inteligência artificial.").font(.system(size:15)).padding(.horizontal,20).padding(.bottom,24);AccountCard{AccountToggle(title:"Recursos de Processamento Privado",value:$enabled);AccountRow(title:"Resumo de mensagens",icon:.document,arrow:false);AccountRow(title:"Ajuda para escrever",icon:.pencil,arrow:false)};AccountSectionLabel(title:"Avançado").padding(.top,26);AccountCard{AccountToggle(title:"Pesquisa na internet",value:$internet)};AccountNote(text:"Preferência local, sem processamento ou busca real.")}}
}
struct ChatTransferView:View{
    @Environment(\.dismiss) private var dismiss
    @State private var device=""
    var body:some View{VStack(spacing:20){AccountHeader(title:"",action:{dismiss()}){EmptyView()};PrivacyArtwork(icon:.document,large:true,badgeInk:pixelAdaptiveColor(dark:0x141414,light:0xFFFFFF));Text("Transferir histórico\nde conversas").font(.system(size:28,weight:.bold)).multilineTextAlignment(.center);AccountNote(text:device.isEmpty ? "Transfira seu histórico de conversas para outro celular.": "Prévia da preparação para \(device). A transferência e a leitura de QR ainda não estão conectadas.",centered:true);if !device.isEmpty{ForEach(["Preparando conversas","Escaneie o QR code para conectar os celulares","Transferindo conversas"],id:\.self){x in HStack{AccountGlyph(icon:.qr,color:pixelMuted);Text(x).foregroundStyle(pixelMuted);Spacer()}.padding(.horizontal,35)}};Spacer();if device.isEmpty{AccountPrimaryButton(title:"Transferir para iPhone"){device="iPhone"};AccountPrimaryButton(title:"Transferir para Android"){device="Android"}}else{AccountPrimaryButton(title:"Cancelar"){device=""}}}.padding(16).background(pixelBackground.ignoresSafeArea()).toolbar(.hidden,for:.navigationBar).toolbar(.hidden,for:.tabBar)}
}
struct ChatExportView:View{
    @EnvironmentObject private var model:PixelStore
    @State private var choice:Conversation?
    var body:some View{AccountPage("Escolher conversa",right:{EmptyView()}){AccountSectionLabel(title:"Contatos frequentes");rows(Array(model.conversations.filter{$0.locked != true}.prefix(5)));AccountSectionLabel(title:"Conversas recentes").padding(.top,26);rows(Array(model.conversations.filter{$0.locked != true}.dropFirst(5)))}.modifier(PixelAccountTabHidden()).pixelBottomSheet(item:$choice){chat in ChatExportOptions(chat:chat){_ in }.presentationDetents([.height(335),.large]).pixelBottomSheetLayout([.height(335),.large])}}
    private func rows(_ data:[Conversation])->some View{AccountCard{ForEach(data){chat in Button{choice=chat}label:{HStack(spacing:13){Avatar(initials:chat.initials,color:chat.color,size:56);VStack(alignment:.leading,spacing:4){Text(chat.title).font(.system(size:17,weight:.semibold));Text(chat.messages.last?.text ?? "Sem mensagens").lineLimit(2).font(.system(size:15)).foregroundStyle(pixelMuted)};Spacer();if let date=chat.messages.last?.date{Text(date.formatted(date:.omitted,time:.shortened)).font(.system(size:13)).foregroundStyle(pixelMuted)}}.padding(20).frame(minHeight:80)}.buttonStyle(.plain);if chat.id != data.last?.id{AccountDivider(leading:88)}}}}

}
struct ChatExportOptions:View{
    @Environment(\.pixelAccent) private var pixelGreen
    @Environment(\.dismiss) private var dismiss
    let chat:Conversation;let onExport:(String)->Void
    @State private var selecting=false
    @State private var includePhotos=true
    @State private var includeAudio=true
    var body:some View{
        VStack(spacing:12){
            AccountHeader(title:selecting ? "Escolher tipos de mídia":"Exportar conversa",left:.close,action:{dismiss()}){
                if selecting{
                    PixelFileShareButton(files:PixelSharedFile.conversation(chat,photos:includePhotos,audio:includeAudio)){
                        Text("Exportar").font(.headline).foregroundStyle(pixelGreen).padding(.horizontal,12).frame(minHeight:44)
                    }
                }
            }
            if chat.groupPreferences?.restricted == true{
                AccountNote(text:"Exportação desativada para conversas restritas.",centered:true)
            }else if selecting{
                AccountCard(sheet:true){
                    AccountToggle(title:"Fotos",value:$includePhotos);AccountDivider()
                    AccountToggle(title:"Áudio",value:$includeAudio)
                }
                AccountNote(text:"Somente fotos e gravações realmente armazenadas neste dispositivo são incluídas.")
            }else{
                AccountCard(sheet:true){AccountNote(text:"Anexar mídia criará arquivos adicionais. Somente fotos e gravações locais estão disponíveis nesta versão.",centered:true)}
                AccountCard(sheet:true){
                    PixelFileShareButton(files:PixelSharedFile.conversation(chat,photos:true,audio:true)){
                        AccountRow(title:"Com todas as mídias disponíveis",icon:.document,arrow:false)
                    }
                    AccountDivider(leading:65)
                    Button{selecting=true}label:{AccountRow(title:"Com mídia selecionada…",icon:.document,arrow:false)}.buttonStyle(.plain)
                    AccountDivider(leading:65)
                    PixelFileShareButton(files:PixelSharedFile.conversation(chat,photos:false,audio:false)){
                        AccountRow(title:"Sem mídia",icon:.document,arrow:false)
                    }
                }
            }
            Spacer(minLength:0)
        }.padding(16).background(accountSheetBackground).presentationCornerRadius(38)
    }
}
// Seven columns, a persistent six-reaction glass preview and an edge-to-edge
// emoji panel; the only scrolling content is the emoji catalogue itself.
private struct ReactionSectionPosition:PreferenceKey{
    static var defaultValue:[Int:CGFloat]{[:]}
    static func reduce(value:inout [Int:CGFloat],nextValue:()->[Int:CGFloat]){
        value.merge(nextValue(),uniquingKeysWith:{_,next in next})
    }
}
struct AccountReactionsView:View{
    @Environment(\.dismiss) private var dismiss
    @Environment(\.pixelAccent) private var accent
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("pixel.reaction.defaults.v1") private var saved=""
    @AppStorage("pixel.demo.reactionRecent.v1") private var recent=""
    @State private var selected=0
    @State private var morphMenu=false
    @State private var search=""
    @State private var plus=false
    @State private var category = -1
    @FocusState private var searchFocused:Bool
    private let columns=Array(repeating:GridItem(.flexible(minimum:28),spacing:0),count:7)
    private let panelColor=pixelAdaptiveColor(dark:0x242625,light:0xF5F5F5)
    private var reactions:[String]{GroupReactionDefaults.fromGlobalStorage(saved)}
    private var query:String{search.trimmingCharacters(in:.whitespacesAndNewlines)}
    private var frequent:[String]{
        var seen=Set<String>()
        return Array((recent.split(separator:"\n").map(String.init)+["👏","🙊","🥺","❤️","👍"]).filter{seen.insert($0).inserted}.prefix(14))
    }
    private var results:[PixelEmojiEntry]{
        PixelEmojiCatalog.entries.filter{entry in
            query.isEmpty || (entry.n+" "+entry.k+" "+entry.e+" "+(entry.s ?? []).joined()).range(of:query,options:[.caseInsensitive,.diacriticInsensitive],locale:Locale(identifier:"pt_BR")) != nil
        }
    }
    var body:some View{
        GeometryReader{geo in
            let compact=geo.size.height<610
            VStack(spacing:0){
                AccountHeader(title:"Reações padrão",action:{dismiss()}){PixelMorphMenuPlaceholder()}
                reactionPreview(width:geo.size.width)
                    .padding(.top,compact ? 8:32)
                    .padding(.bottom,compact ? 8:40)
                benefits
                    .padding(.horizontal,26)
                    .padding(.bottom,compact ? 10:20)
                emojiPanel
                    .frame(maxWidth:.infinity,maxHeight:.infinity)
            }
        }
        .background(pixelBackground.ignoresSafeArea())
        .toolbar(.hidden,for:.navigationBar).toolbar(.hidden,for:.tabBar)
        .modifier(PixelAccountTabHidden())
        .pixelAccountResetMenu(expanded:$morphMenu){PixelMorphMenuRow(title:"Redefinir reações"){
                morphMenu=false;saved="";selected=0
            }
        }
        .sheet(isPresented:$plus){AccountCustomizationPreview()}
    }
    private func reactionPreview(width:CGFloat)->some View{
        let slot=max(36,min(43,(width-42)/6))
        return HStack(spacing:0){
            ForEach(reactions.indices,id:\.self){i in
                Button{
                    selected=i
                }label:{
                    Text(reactions[i]).font(.system(size:32))
                        .frame(width:slot,height:44)
                        .background(selected==i ? pixelSurface(0.32):.clear,in:Circle())
                        .contentShape(Rectangle())
                }.buttonStyle(.plain)
                    .accessibilityLabel("Reação \(i+1): "+reactions[i])
                    .accessibilityAddTraits(selected==i ? .isSelected:[])
            }
        }.padding(6).pixelGlass(Capsule())
            .frame(maxWidth:.infinity)
    }
    private var benefits:some View{
        Button{searchFocused=false;plus=true}label:{
            (Text(Image(systemName:"diamond.fill")).foregroundColor(pixelInk)+Text(" Personalize as reações padrão das suas conversas. ").foregroundColor(pixelMuted)+Text("Saiba como personalizar").foregroundColor(accent).fontWeight(.semibold))
                .font(.system(size:13.5))
                .lineSpacing(2)
                .multilineTextAlignment(.center).frame(maxWidth:.infinity)
        }.buttonStyle(.plain)
    }
    private var emojiPanel:some View{
        VStack(spacing:0){
            searchBar.padding(.horizontal,18).padding(.top,12).padding(.bottom,14)
            ScrollViewReader{reader in
                ScrollView{
                    LazyVStack(alignment:.leading,spacing:10){
                        if query.isEmpty{
                            sectionHeading("FREQUENTES",id:-1)
                            LazyVGrid(columns:columns,spacing:0){
                                ForEach(frequent,id:\.self){glyph in
                                    emojiCell(glyph,name:glyph,variants:nil)
                                }
                            }
                            ForEach(PixelEmojiCatalog.categories.indices,id:\.self){g in
                                sectionHeading(PixelEmojiCatalog.categories[g].title,id:g)
                                LazyVGrid(columns:columns,spacing:0){
                                    ForEach(results.filter{$0.g==g}){entry in emojiCell(entry.e,name:entry.n,variants:entry.s)}
                                }
                            }
                        }else{
                            if results.isEmpty{
                                ContentUnavailableView.search(text:query).padding(.top,24)
                            }else{
                                Text("RESULTADOS").font(.system(size:14)).foregroundStyle(pixelMuted).padding(.leading,6)
                                LazyVGrid(columns:columns,spacing:0){
                                    ForEach(results){entry in emojiCell(entry.e,name:entry.n,variants:entry.s)}
                                }
                            }
                        }
                    }.padding(.horizontal,10).padding(.bottom,8)
                }.coordinateSpace(name:"reactions-scroll")
                    .scrollIndicators(.hidden).scrollDismissesKeyboard(.interactively)
                    .onPreferenceChange(ReactionSectionPosition.self){positions in
                        if query.isEmpty,let current=positions.filter({$0.value<=12}).max(by:{$0.value<$1.value}){category=current.key}
                    }
                categoryBar(reader)
            }
        }.background(panelColor,in:UnevenRoundedRectangle(topLeadingRadius:30,topTrailingRadius:30))
            .clipShape(UnevenRoundedRectangle(topLeadingRadius:30,topTrailingRadius:30))
    }
    private var searchBar:some View{
        HStack(spacing:10){
            Image(systemName:"magnifyingglass").font(.system(size:20,weight:.medium)).foregroundStyle(pixelInk)
            TextField("Pesquisar",text:$search).font(.system(size:17,weight:.medium))
                .focused($searchFocused).autocorrectionDisabled().submitLabel(.search)
            if !search.isEmpty{
                Button{search=""}label:{Image(systemName:"xmark.circle.fill").foregroundStyle(pixelMuted)}
                    .buttonStyle(.plain).accessibilityLabel("Limpar pesquisa")
            }
        }.padding(.horizontal,13).frame(height:44).pixelGlass(Capsule(),interactive:true)
    }
    private func sectionHeading(_ title:String,id:Int)->some View{
        Text(title).font(.system(size:14)).foregroundStyle(pixelMuted)
            .padding(.leading,10)
            .frame(maxWidth:.infinity,alignment:.leading)
            .background{GeometryReader{g in
                Color.clear.preference(key:ReactionSectionPosition.self,value:[id:g.frame(in:.named("reactions-scroll")).minY])
            }}.id(id)
    }
    @ViewBuilder private func emojiCell(_ glyph:String,name:String,variants:[String]?)->some View{
        let button=Button{choose(glyph)}label:{
            // SwiftUI text uses the installed Apple Color Emoji fallback.
            Text(glyph).font(.system(size:30))
                .frame(maxWidth:.infinity,minHeight:50)
                .contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel(name)
        if let variants,!variants.isEmpty{
            button.contextMenu{
                Button{choose(glyph)}label:{Text(glyph)}
                ForEach(variants,id:\.self){v in Button{choose(v)}label:{Text(v)}}
            }
        }else{button}
    }
    private func choose(_ emoji:String){
        saved=GroupReactionDefaults.replacing(emoji,at:selected,in:reactions).joined(separator:"\n")
        recent=([emoji]+frequent.filter{$0 != emoji}).prefix(24).joined(separator:"\n")
        searchFocused=false
    }
    private func categoryBar(_ reader:ScrollViewProxy)->some View{
        VStack(spacing:0){
            Rectangle().fill(pixelInk.opacity(0.06)).frame(height:0.5)
            HStack(spacing:0){
                ForEach(-1..<PixelEmojiCatalog.categories.count,id:\.self){i in
                    Button{
                        searchFocused=false
                        search=""
                        category=i
                        DispatchQueue.main.async{
                            withAnimation(reduceMotion ? nil:.snappy(duration:0.25)){reader.scrollTo(i,anchor:.top)}
                        }
                    }label:{
                        Image(systemName:i == -1 ? "clock":PixelEmojiCatalog.categories[i].icon)
                            .font(.system(size:17,weight:.medium))
                            .foregroundStyle(category==i ? pixelInk:pixelMuted)
                            .frame(width:32,height:32)
                            .background(category==i ? pixelSurface(0.27):.clear,in:Circle())
                            .frame(maxWidth:.infinity,minHeight:41)
                            .contentShape(Rectangle())
                    }.buttonStyle(.plain)
                        .accessibilityLabel(i == -1 ? "Frequentes":PixelEmojiCatalog.categories[i].title)
                        .accessibilityAddTraits(category==i ? .isSelected:[])
                }
            }.padding(.horizontal,16)
        }.background(pixelCard)
    }
}
