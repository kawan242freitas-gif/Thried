import SwiftUI
import UniformTypeIdentifiers

struct PixelChatList: Identifiable,Codable,Equatable {
    var id:String
    var title:String
    var members:[UUID]=[]
    var standard:Bool=false
    static let defaults:[Self] = [.init(id:"unread",title:"Não lidas",standard:true),.init(id:"favorites",title:"Favoritos",standard:true),.init(id:"groups",title:"Grupos",standard:true),.init(id:"communities",title:"Comunidades",standard:true)]
    var display:String {standard && id != "favorites" ? title+" (padrão)":title}
}
struct AccountPrimaryButton:View {
    @Environment(\.pixelAccent) private var pixelGreen
    
    var title:String;var dark=false;var icon:AccountIcon?=nil;var action:()->Void
    var body:some View{Button(action:action){HStack(spacing:10){if let icon{AccountGlyph(icon:icon,color:dark ? Color(red:0.82,green:0.98,blue:0.82):pixelAccentButtonInk,size:19)};Text(title).font(.body.weight(.semibold)).multilineTextAlignment(.center)}.foregroundStyle(dark ? Color(red:0.82,green:0.98,blue:0.82):pixelAccentButtonInk).padding(.vertical,8).padding(.horizontal,12).frame(maxWidth:.infinity).frame(minHeight:45).background(dark ? Color(red:0.05,green:0.20,blue:0.16):pixelGreen,in:Capsule()).overlay{Capsule().strokeBorder(.white.opacity(0.10),lineWidth:1)}}.buttonStyle(.plain)}
}
struct ListIllustration:View {
    var body:some View{HStack(spacing:4){ForEach([AccountIcon.heart,.caseBag,.plus],id:\.self){icon in ZStack{ForEach(0..<3,id:\.self){i in Capsule().fill(i==2 ? Color(red:0.86,green:0.99,blue:0.82):Color(red:0.98,green:0.96,blue:0.91)).overlay{Capsule().strokeBorder(Color(red:0.04,green:0.14,blue:0.12),lineWidth:1.6)}.frame(width:70,height:49).offset(x:CGFloat(i-2)*8,y:CGFloat(2-i)*7)};AccountGlyph(icon:icon,color:Color(red:0.02,green:0.75,blue:0.29),size:35)}}}.padding(.leading,15).frame(height:115)}
}
struct AccountListsView:View {
    @Environment(\.pixelAccent) private var pixelGreen
    
    @EnvironmentObject private var model:PixelStore
    @State private var reorder=false
    @State private var create=false
    var body:some View{AccountPage("Listas",right:{AccountPill(text:"Reordenar"){reorder=true}}){
        AccountCard{VStack(spacing:14){ListIllustration();Text("As listas que você cria viram um filtro na parte de cima da aba Conversas.").font(.system(size:17)).foregroundStyle(pixelMuted).multilineTextAlignment(.center);AccountPrimaryButton(title:"Criar lista personalizada",dark:true,icon:.plus){create=true}}.padding(16).padding(.top,20)}
        VStack(spacing:0){AccountSectionLabel(title:"Suas listas");AccountCard{ForEach(Array(model.chatLists.enumerated()),id:\.element.id){i,list in NavigationLink{AccountListDetail(listID:list.id)}label:{AccountRow(title:list.display)}.buttonStyle(.plain);if i<model.chatLists.count-1{AccountDivider()}}}}.padding(.top,26)
        VStack(spacing:0){AccountSectionLabel(title:"Listas padrão disponíveis");AccountCard{if model.availableStandardLists.isEmpty{AccountNote(text:"Se você remover uma lista padrão, como Não lidas ou Grupos, ela ficará disponível nesta tela.",centered:true).padding(.vertical,5)}else{ForEach(model.availableStandardLists){list in Button{model.chatLists.append(list)}label:{AccountRow(title:list.display,icon:.plus,arrow:false,color:pixelGreen)}.buttonStyle(.plain)}}}}.padding(.top,26)
    }.sheet(isPresented:$reorder){AccountReorderSheet()}.sheet(isPresented:$create){AccountNewListSheet()}}
}
struct AccountReorderSheet:View {
    @Environment(\.pixelAccent) private var pixelGreen
    @EnvironmentObject private var model:PixelStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var order:[PixelChatList]=[]
    @State private var viewport:CGRect = .zero
    @State private var moving=false
    @State private var initialized=false
    private let cardColor=pixelSurface(0.14)
    private var available:[PixelChatList] {
        PixelChatList.defaults.filter { item in !order.contains { $0.id == item.id } }
    }

    var body:some View {
        VStack(spacing:12) {
            AccountHeader(title:"Reordenar listas",left:nil,action:{}) {
                AccountCircleButton(icon:.check,label:"Concluir",tint:.white,foreground:.black) {
                    model.chatLists=order
                    dismiss()
                }.disabled(moving)
            }
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing:26) {
                        VStack(spacing:0) {
                            AccountSectionLabel(title:"Suas listas")
                            if order.isEmpty {
                                AccountNote(text:"Nenhuma lista. Adicione uma lista padrão abaixo.",centered:true)
                                    .background(cardColor,in:RoundedRectangle(cornerRadius:25))
                            } else {
                                PixelReorderRows(order:$order,moving:$moving,viewport:viewport,scrollTo:{ index,anchor in
                                    withAnimation(reduceMotion ? nil:.easeInOut(duration:0.16)) {
                                        proxy.scrollTo("pixel-reorder-slot-\(index)",anchor:anchor)
                                    }
                                })
                            }
                        }
                        VStack(spacing:0) {
                            AccountSectionLabel(title:"Listas padrão disponíveis")
                            VStack(spacing:0) {
                                if available.isEmpty {
                                    AccountNote(text:"Se você remover uma lista padrão, como Não lidas ou Grupos, ela ficará disponível nesta tela.",centered:true)
                                        .padding(.vertical,5)
                                } else {
                                    ForEach(available) { list in
                                        Button {
                                            withAnimation(.easeInOut(duration:0.2)) { order.append(list) }
                                        } label: {
                                            AccountRow(title:list.display,icon:.plus,arrow:false,color:pixelGreen)
                                        }.buttonStyle(.plain)
                                        if list.id != available.last?.id { AccountDivider() }
                                    }
                                }
                            }.frame(maxWidth:.infinity)
                                .background(cardColor,in:RoundedRectangle(cornerRadius:25))
                        }.disabled(moving)
                    }.padding(.horizontal,16)
                        .padding(.bottom,24)
                }
                .scrollIndicators(.hidden)
                .scrollBounceBehavior(.basedOnSize)
                .background {
                    GeometryReader { geo in
                        Color.clear.preference(key:PixelReorderViewportKey.self,value:geo.frame(in:.global))
                    }
                }
                .onPreferenceChange(PixelReorderViewportKey.self) { viewport=$0 }
            }
        }.padding(.top,16)
            .frame(maxWidth:.infinity,maxHeight:.infinity)
            .background(accountSheetBackground)
            .onAppear {if !initialized{order=model.chatLists;initialized=true}}
            .presentationDetents([.large])
            .presentationDragIndicator(.hidden)
            .presentationCornerRadius(38)
            .interactiveDismissDisabled(moving)
    }
}
struct AccountListDetail:View {
    @EnvironmentObject private var model:PixelStore
    @Environment(\.dismiss) private var dismiss
    let listID:String
    @State private var remove=false
    @State private var adding=false
    @State private var editing=false
    @AppStorage("pixel.favorites.mute") private var mute="Desativada"
    var list:PixelChatList?{model.chatLists.first{$0.id==listID}}
    private var isFavorite:Bool{listID=="favorites"}
    private var summary:String{switch listID{case "unread":return "as mensagens não lidas.";case "groups":return "as mensagens dos grupos.";default:return "as mensagens da comunidade."}}
    private var rowText:String{listID=="unread" ? "Conversas não lidas":listID=="groups" ? "Conversas em grupo":"Conversas da comunidade"}
    private var selected:Set<UUID>{Set(isFavorite ? model.conversations.filter(\.favorite).map(\.id):list?.members ?? [])}
    var body:some View{AccountPage(list?.title ?? "Lista",right:{if isFavorite || list?.standard==false{AccountPill(text:editing ? "Concluir":"Editar"){editing.toggle()}.disabled(selected.isEmpty).opacity(selected.isEmpty ? 0.35:1)}}){
        if let list{
            if list.standard && !isFavorite{
                Text("Esta lista é atualizada automaticamente com "+summary).font(.system(size:17)).multilineTextAlignment(.center).frame(maxWidth:.infinity).padding(.top,12).padding(.bottom,26)
                AccountSectionLabel(title:"Na lista")
                AccountCard{AccountRow(title:rowText,icon:listID=="unread" ? .unread:.people,arrow:false,circular:true).frame(minHeight:54)}
                Button{remove=true}label:{AccountCard{AccountRow(title:"Apagar lista",arrow:false,color:.red)}}.buttonStyle(.plain).padding(.top,35)
            }else{
                AccountSectionLabel(title:isFavorite ? "Favoritos":"Na lista")
                AccountCard{Button{adding=true}label:{AccountRow(title:"Adicionar pessoas ou grupos",icon:.plus,arrow:false,circular:true)}.buttonStyle(.plain)
                    ForEach(model.conversations.filter{selected.contains($0.id)}){chat in AccountDivider(leading:75);HStack{Avatar(initials:chat.initials,color:chat.color,size:40);Text(chat.title);Spacer();if editing{Button{if isFavorite{model.toggleFavorite(chat.id)}else{model.updateListMembers(listID,members:selected.subtracting([chat.id]))}}label:{AccountGlyph(icon:.close,color:.red,size:20)}.buttonStyle(.plain)}}.padding(.horizontal,20).frame(height:51)}
                }
                AccountNote(text:isFavorite ? "Você pode editar os favoritos nesta tela ou reordenar como eles aparecem na aba Ligações.":"Só você pode ver quem está incluído nas suas listas.")
                if isFavorite{AccountSectionLabel(title:"Notificações").padding(.top,10);AccountCard{Menu{ForEach(["Desativada","8 horas","1 semana","Sempre"],id:\.self){x in Button(x){mute=x}}}label:{AccountRow(title:"Silenciar",value:mute)}.buttonStyle(.plain)};AccountNote(text:"Reduza o número de notificações de conversas desta lista.")}
                if !list.standard{Button{remove=true}label:{AccountCard{AccountRow(title:"Apagar lista",arrow:false,color:.red)}}.buttonStyle(.plain).padding(.top,35)}
            }
        }
    }.confirmationDialog("Apagar lista?",isPresented:$remove,titleVisibility:.visible){Button("Apagar lista",role:.destructive){model.chatLists.removeAll{$0.id==listID};dismiss()};Button("Cancelar",role:.cancel){}}message:{Text("Nenhuma conversa será apagada.")}.sheet(isPresented:$adding){AccountMemberPicker(initial:selected){ids in if isFavorite{for chat in model.conversations where chat.favorite != ids.contains(chat.id){model.toggleFavorite(chat.id)}}else{model.updateListMembers(listID,members:ids)}}}}
}
struct AccountNewListSheet:View {
    @EnvironmentObject private var model:PixelStore
    @Environment(\.dismiss) private var dismiss
    @State private var name=""
    @State private var members=Set<UUID>()
    @State private var adding=false
    @State private var plus=false
    @FocusState private var focused:Bool
    init(initialMembers:Set<UUID> = []) {_members=State(initialValue:initialMembers)}
    var valid:Bool{!name.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty && !model.chatLists.contains{$0.title.localizedCaseInsensitiveCompare(name.trimmingCharacters(in:.whitespacesAndNewlines)) == .orderedSame}}
    var body:some View{VStack(spacing:0){
        AccountHeader(title:"Nova lista",left:.close,leftLabel:"Cancelar",action:{dismiss()}){AccountCircleButton(icon:.check,label:"Salvar",tint:valid ? .white:nil,foreground:valid ? .black:pixelMuted){guard valid else{return};model.chatLists.append(.init(id:UUID().uuidString,title:name.trimmingCharacters(in:.whitespacesAndNewlines),members:Array(members)));dismiss()}.disabled(!valid).opacity(valid ? 1:0.5)}
        ScrollView{VStack(spacing:0){
            AccountSectionLabel(title:"Nome da lista")
            AccountCard(sheet:true){TextField("Exemplos: Trabalho, Amigos",text:$name).font(.system(size:17)).focused($focused).submitLabel(.done).padding(20).frame(minHeight:52)}
            AccountNote(text:"As listas que você cria viram um filtro na parte de cima da aba Conversas.")
            AccountSectionLabel(title:"Na lista").padding(.top,12)
            AccountCard(sheet:true){Button{focused=false;adding=true}label:{AccountRow(title:"Adicionar pessoas ou grupos",icon:.plus,arrow:false,circular:true)}.buttonStyle(.plain);ForEach(model.conversations.filter{members.contains($0.id)}){chat in AccountDivider(leading:75);HStack{Avatar(initials:chat.initials,color:chat.color,size:40);Text(chat.title);Spacer()}.padding(.horizontal,20).frame(height:51)}}
            AccountSectionLabel(title:"Personalização").padding(.top,26)
            Button{focused=false;plus=true}label:{AccountCard(sheet:true){AccountRow(title:"Horário de foco",value:"Desativada")}}.buttonStyle(.plain)
            AccountCard(sheet:true){ForEach(["Tema","Toque de alerta","Toque"],id:\.self){s in Button{focused=false;plus=true}label:{AccountRow(title:s,value:s=="Tema" ? nil:"Padrão")}.buttonStyle(.plain);if s != "Toque"{AccountDivider()}}}.padding(.top,18)
            AccountNote(text:"As opções adicionais de personalização estão em desenvolvimento.")
        }.padding(16)}.scrollIndicators(.hidden)
    }.padding(.top,10).background(accountSheetBackground).presentationCornerRadius(38).sheet(isPresented:$adding){AccountMemberPicker(initial:members){members=$0}}.sheet(isPresented:$plus){AccountCustomizationPreview().presentationDetents([.large])}.onAppear{DispatchQueue.main.asyncAfter(deadline:.now()+0.35){focused=true}}}
}
struct AccountMemberPicker:View {
    @Environment(\.pixelAccent) private var pixelGreen
    
    @EnvironmentObject private var model:PixelStore
    @Environment(\.dismiss) private var dismiss
    var initial:Set<UUID>=[];var broadcast=false;var onSave:(Set<UUID>)->Void
    @State private var selected=Set<UUID>()
    @State private var search=""
    var chats:[Conversation]{model.conversations.filter{(!broadcast || $0.isPerson) && (search.isEmpty || $0.title.localizedCaseInsensitiveContains(search))}.sorted{$0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending}}
    var letters:[String]{Array(Set(chats.map{String($0.title.prefix(1)).uppercased()})).sorted()}
    var body:some View{VStack(spacing:9){
        AccountHeader(title:broadcast ? "Destinatários":"Adicionar à lista",left:.close,leftLabel:"Cancelar",action:{dismiss()}){AccountPill(text:broadcast ? "Criar":"Adicionar"){onSave(selected);dismiss()}.disabled(broadcast && selected.isEmpty).opacity(broadcast && selected.isEmpty ? 0.35:1)}
        if broadcast {Text("\(selected.count)/256").font(.system(size:13)).padding(.top,-12)}
        PixelSearchField(text:$search,placeholder:"Pesquisar",glass:true).padding(.horizontal,16)
        ScrollViewReader{reader in ZStack(alignment:.trailing){
            ScrollView{VStack(spacing:24){AccountCard(sheet:true){AccountNote(text:broadcast ? "Crie uma lista local de destinatários. O envio de transmissões ainda não está conectado.":"Adicione quantas pessoas ou grupos quiser. Só você pode ver quem está incluído nas suas listas.",centered:true).padding(.vertical,6)}
                if !broadcast && search.isEmpty{VStack(spacing:0){AccountSectionLabel(title:"Contatos frequentes");AccountCard(sheet:true){ForEach(Array(chats.prefix(3))){chat in member(chat);if chat.id != chats.prefix(3).last?.id{AccountDivider(leading:76)}}}}}
                ForEach(letters,id:\.self){letter in VStack(spacing:0){AccountSectionLabel(title:letter);AccountCard(sheet:true){let rows=chats.filter{String($0.title.prefix(1)).uppercased()==letter};ForEach(rows){chat in member(chat);if chat.id != rows.last?.id{AccountDivider(leading:76)}}}}.id(letter)}
            }.padding(.horizontal,16).padding(.bottom,20)}.scrollIndicators(.hidden)
            VStack(spacing:0){ForEach(Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ#"),id:\.self){c in Button{withAnimation(.snappy){reader.scrollTo(String(c),anchor:.top)}}label:{Text(String(c)).font(.system(size:10,weight:.semibold)).foregroundStyle(pixelGreen).frame(width:14,height:14)}.buttonStyle(.plain)}}
        }}
    }.padding(.top,10).background(accountSheetBackground).presentationCornerRadius(38).onAppear{selected=initial}}
    private func member(_ chat:Conversation)->some View{Button{if selected.contains(chat.id){selected.remove(chat.id)}else if !broadcast || selected.count<256{selected.insert(chat.id)}}label:{HStack(spacing:16){Avatar(initials:chat.initials,color:chat.color,size:40);Text(chat.title).font(.system(size:17,weight:.medium)).lineLimit(1);Spacer();ZStack{Circle().strokeBorder(selected.contains(chat.id) ? pixelGreen:pixelMuted,lineWidth:1.5).frame(width:22,height:22);if selected.contains(chat.id){Circle().fill(pixelGreen).frame(width:22,height:22);AccountGlyph(icon:.check,size:14)}}}.padding(.horizontal,20).frame(height:50).contentShape(Rectangle())}.buttonStyle(.plain)}
}
struct AccountCustomizationPreview:View {
    @Environment(\.dismiss) private var dismiss
    var body:some View{
        VStack(spacing:20){
            HStack{Spacer();AccountCircleButton(icon:.close,label:"Fechar"){dismiss()}}
            Spacer()
            ListIllustration().scaleEffect(1.2)
            Text("Personalização").font(.title2.bold())
            AccountNote(text:"Esta opção ainda está em desenvolvimento. Você pode experimentar as configurações locais já disponíveis.",centered:true)
            Spacer()
            AccountPrimaryButton(title:"OK"){dismiss()}
        }.padding(16).background(accountSheetBackground).presentationCornerRadius(38)
    }
}
