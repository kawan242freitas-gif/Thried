import SwiftUI

struct NewConversationView:View {
    @Environment(\.pixelAccent) private var pixelGreen
    
    @EnvironmentObject private var model:PixelStore
    @Environment(\.dismiss) private var dismiss
    var onChoose:(UUID)->Void = {_ in}
    @State private var search=""
    @State private var creating=false
    @State private var groupCreation=false
    @State private var eventCreation=false
    @State private var transmissionCreation=false
    @State private var pendingBroadcast:UUID?
    @State private var communityCreation=false
    @AppStorage("pixel.events.local") private var eventData=Data()
    @State private var notice:String?=nil
    @State private var openedNotice=false
    private var contacts:[Conversation]{model.conversations.filter{!$0.isUnknownSender && !$0.isBroadcast && (search.isEmpty || $0.title.localizedCaseInsensitiveContains(search) || ($0.phone?.localizedCaseInsensitiveContains(search) ?? false) || ($0.username?.localizedCaseInsensitiveContains(search.replacingOccurrences(of:"@",with:"")) ?? false))}.sorted{$0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending}}
    var body:some View{VStack(spacing:0){ZStack{Text("Nova conversa").font(.system(size:17,weight:.semibold));HStack{Spacer();PixelRoundButton(icon:"xmark",glyph:25,label:"Fechar"){dismiss()}}}.padding(.horizontal,16).padding(.vertical,14)
        PixelSearchField(text:$search,placeholder:"Nome, telefone ou @nomedeusuario",glass:true).padding(.horizontal,16).padding(.bottom,12)
        ScrollViewReader{reader in ZStack(alignment:.trailing){ScrollView{VStack(alignment:.leading,spacing:16){if search.isEmpty{VStack(spacing:0){option("Novo grupo",icon:"person.2",action:{startCreate(true)});line;option("Novo contato",icon:"person.badge.plus",action:{startCreate(false)});line;option("Nova comunidade",icon:"person.3",subtitle:"Reúna grupos de assuntos específicos."){communityCreation=true};line;option("Nova transmissão",icon:"bubble.left.and.exclamationmark.bubble.right",action:{transmissionCreation=true});line;option("Novo evento",icon:"calendar",action:{eventCreation=true})}.background(accountSheetCard,in:RoundedRectangle(cornerRadius:25));Text("Contatos frequentes").font(.system(size:17,weight:.semibold)).foregroundStyle(pixelMuted).padding(.horizontal,20).padding(.top,10)}
                    if contacts.isEmpty { ContentUnavailableView("Nenhum contato",systemImage:"person.crop.circle.badge.questionmark") }else{VStack(spacing:0){ForEach(contacts){c in Button{onChoose(c.id);dismiss()}label:{HStack(spacing:16){Avatar(initials:c.initials,color:c.color,size:40,photoJPEG:c.groupPreferences?.photoJPEG);VStack(alignment:.leading,spacing:3){Text(c.title).font(.system(size:17)).foregroundStyle(pixelInk);if let phone=c.phone{Text(phone).font(.system(size:13)).foregroundStyle(pixelMuted)}};Spacer()}.padding(.horizontal,20).frame(height:52).contentShape(Rectangle())}.buttonStyle(.plain).id(c.id);if c.id != contacts.last?.id{line}}}.background(accountSheetCard,in:RoundedRectangle(cornerRadius:25))}
                }.padding(.horizontal,16).padding(.bottom,25)}.scrollIndicators(.hidden)
                VStack(spacing:1){ForEach(Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ#"),id:\.self){letter in Button{if let c=contacts.first(where:{$0.title.uppercased().hasPrefix(String(letter))}){withAnimation(.easeOut(duration:0.2)){reader.scrollTo(c.id,anchor:.top)}}}label:{Text(String(letter)).font(.system(size:10,weight:.semibold)).foregroundStyle(pixelGreen).frame(width:14,height:12)}.buttonStyle(.plain)}}.padding(.trailing,1)
            }}
        }.background(pixelSurface(0.09)).presentationDragIndicator(.hidden).presentationDetents([.large])
            .sheet(isPresented:$groupCreation){GroupCreationDemo{ id in groupCreation=false;onChoose(id);dismiss() }}
            .sheet(isPresented:$eventCreation){AccountEventEditor{event in var events=(try? JSONDecoder().decode([LocalPixelEvent].self,from:eventData)) ?? [];events.append(event);if let d=try? JSONEncoder().encode(events){eventData=d};eventCreation=false}}
            .sheet(isPresented:$transmissionCreation,onDismiss:{if let id=pendingBroadcast{pendingBroadcast=nil;onChoose(id);dismiss()}}){BroadcastRecipientPicker{ids in pendingBroadcast=model.createBroadcast(ids)}}
            .sheet(isPresented:$communityCreation){CommunitiesCreationEntry()}
            .sheet(isPresented:$creating){NewContactForm(initialName:search){id in creating=false;onChoose(id);dismiss()}}
            .alert(notice ?? "Recurso",isPresented:$openedNotice){Button("OK",role:.cancel){}}message:{Text("Este recurso ainda não está conectado ao servidor.")}}
    private var line:some View{Rectangle().fill(pixelInk.opacity(0.10)).frame(height:0.5).padding(.leading,76).padding(.trailing,16)}
    private func option(_ name:String,icon:String,subtitle:String?=nil,action:@escaping()->Void)->some View{Button(action:action){HStack(spacing:20){Group{if name=="Nova transmissão"{AccountGlyph(icon:.broadcast,color:pixelGreen,size:25)}else{Image(systemName:icon).font(.system(size:23,weight:.light)).foregroundStyle(pixelGreen)}}.frame(width:36);VStack(alignment:.leading,spacing:3){Text(name).font(.system(size:17)).foregroundStyle(pixelInk);if let subtitle{Text(subtitle).font(.system(size:13)).foregroundStyle(pixelMuted).lineLimit(2)}};Spacer()}.padding(.horizontal,20).frame(minHeight:51).contentShape(Rectangle())}.buttonStyle(.plain)}
    private func startCreate(_ isGroup:Bool){if isGroup{groupCreation=true}else{creating=true}}
    private func showNotice(_ label:String){notice=label;openedNotice=true}
}
