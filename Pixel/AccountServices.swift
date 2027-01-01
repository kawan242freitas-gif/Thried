import SwiftUI
import PhotosUI
import UIKit

private struct AccountStarredItem:Identifiable { let conversation:Conversation;let message:Message;var id:UUID{message.id} }
struct AccountStarredView:View {
    @Environment(\.pixelAccent) private var pixelGreen
    
    @EnvironmentObject private var model:PixelStore
    @Environment(\.dismiss) private var dismiss
    var conversationID:UUID?=nil
    init(conversationID:UUID?=nil){self.conversationID=conversationID}
    @State private var editing=false
    @State private var selection=Set<UUID>()
    private var starred:[AccountStarredItem]{model.conversations.filter{conversationID == nil ? $0.locked != true : $0.id==conversationID}.flatMap{c in c.messages.filter{$0.starred==true}.map{AccountStarredItem(conversation:c,message:$0)}}.sorted{$0.message.date>$1.message.date}}
    private var selectedFiles:[PixelSharedFile]{
        let selectedItems=starred.filter{selection.contains($0.message.id) && $0.conversation.groupPreferences?.restricted != true}
        guard !selectedItems.isEmpty else{return []}
        let lines=selectedItems.map{p in
            "\(p.conversation.title) — \(p.message.date.formatted(date:.numeric,time:.shortened)): \(chatMessageSnippet(p.message))"
        }
        return [PixelSharedFile.text(lines.joined(separator:"\n"),title:"Mensagens favoritas")]+selectedItems.flatMap{pair in
            let message=pair.message
            return message.isMediaAlbum ? (message.albumMedia ?? []).compactMap{PixelSharedFile.media($0.message(parent:message))} : [PixelSharedFile.media(message)].compactMap{$0}
        }
    }
    var body:some View{VStack(spacing:0){
        AccountHeader(title:"Favoritas",left:editing ? nil:.back,action:{dismiss()}){if editing{AccountCircleButton(icon:.check,label:"Concluir",tint:pixelGreen,foreground:pixelAccentActionIconInk){editing=false;selection=[]}}else{AccountPill(text:"Editar"){editing=true}.disabled(starred.isEmpty).opacity(starred.isEmpty ? 0.4:1)}}
        if starred.isEmpty{Spacer();Text("Nenhuma mensagem favorita").font(.system(size:17)).foregroundStyle(pixelMuted);Text("Marque mensagens com uma estrela para encontrá-las aqui.").font(.system(size:14)).foregroundStyle(pixelMuted).multilineTextAlignment(.center).padding(20);Spacer()}
        else {ScrollView{VStack(spacing:0){ForEach(starred){pair in HStack(alignment:.center,spacing:14){if editing{Button{if selection.contains(pair.message.id){selection.remove(pair.message.id)}else{selection.insert(pair.message.id)}}label:{Circle().strokeBorder(selection.contains(pair.message.id) ? pixelGreen:pixelMuted,lineWidth:1.5).frame(width:22,height:22).overlay{if selection.contains(pair.message.id){Circle().fill(pixelGreen);AccountGlyph(icon:.check,size:13)}}}.buttonStyle(.plain)};VStack(alignment:.leading,spacing:10){HStack{Avatar(initials:pair.conversation.initials,color:pair.conversation.color,size:26);Text(pair.conversation.title).font(.system(size:15,weight:.semibold));Spacer();Text(pair.message.date.formatted(date:.numeric,time:.omitted)).font(.system(size:14)).foregroundStyle(pixelMuted)};Text(pair.message.kind=="voice" ? "Mensagem de voz (\(pair.message.duration ?? 0)s)":pair.message.text).font(.system(size:17)).padding(14).background(accountSheetCard,in:RoundedRectangle(cornerRadius:18)).padding(.leading,40);Text("★ "+pair.message.date.formatted(date:.omitted,time:.shortened)).font(.caption).foregroundStyle(pixelMuted).padding(7).background(accountSheetCard,in:Capsule()).padding(.leading,40)};if !editing{NavigationLink{ChatView(id:pair.conversation.id)}label:{AccountGlyph(icon:.chevron,color:pixelMuted,size:16)}.buttonStyle(.plain)}}.padding(.vertical,10);Divider()}}.padding(.horizontal,16)}.scrollIndicators(.hidden)}
        if editing{HStack{PixelFileShareButton(files:selectedFiles){AccountGlyph(icon:.send)}.disabled(selection.isEmpty);Spacer();Button{for p in starred where selection.contains(p.message.id){model.toggleStar(p.message.id,in:p.conversation.id)};selection=[]}label:{AccountGlyph(icon:.star)}.disabled(selection.isEmpty);Spacer();PixelFileShareButton(files:selectedFiles){AccountGlyph(icon:.arrow)}.disabled(selection.isEmpty)}.padding(17).pixelGlass(Capsule()).padding(.horizontal,16)}
    }.background(pixelBackground.ignoresSafeArea()).toolbar(.hidden,for:.navigationBar).toolbar(.hidden,for:.tabBar)}
}
struct AccountDeviceArtwork:View {
    @Environment(\.pixelAccent) private var pixelGreen
    
    var body:some View{ZStack{RoundedRectangle(cornerRadius:10).fill(Color(red:0.87,green:0.99,blue:0.83)).frame(width:53,height:82).overlay{RoundedRectangle(cornerRadius:10).stroke(Color.black,lineWidth:2);AccountGlyph(icon:.chat,color:.black,size:28)}.offset(x:-63,y:0);ZStack{RoundedRectangle(cornerRadius:5).fill(pixelGreen).frame(width:104,height:65).rotationEffect(.degrees(-13));AccountGlyph(icon:.laptop,color:.black,size:87)}.offset(x:50,y:12);AccountGlyph(icon:.heart,color:pixelGreen,size:32).frame(width:49,height:42).background(.white,in:RoundedRectangle(cornerRadius:15)).offset(x:-9,y:-8)}.frame(height:125)}
}
struct AccountDevicesView:View {
    @State private var connect=false
    var body:some View{AccountPage("Dispositivos conectados",keepTab:false,right:{EmptyView()}){
        AccountCard{VStack(spacing:14){AccountDeviceArtwork();Text("Você poderá conectar mais dispositivos a essa conta.").font(.system(size:15)).foregroundStyle(pixelMuted).multilineTextAlignment(.center);AccountPrimaryButton(title:"Conectar dispositivo"){connect=true}}.padding(16)}
        VStack(spacing:0){AccountSectionLabel(title:"Dispositivos conectados");NavigationLink{AccountDeviceInfo()}label:{AccountCard{AccountRow(title:"Este iPhone",icon:.laptop,subtitle:"Sessão local • dispositivo atual",circular:true)}}.buttonStyle(.plain);AccountNote(text:"Nenhuma sessão externa está conectada.")}.padding(.top,26)
        AccountNote(text:"As mensagens deste protótipo são armazenadas apenas neste dispositivo. A sincronização e a criptografia de ponta a ponta ainda não estão implementadas.",centered:true).padding(.top,26)
    }.modifier(PixelAccountTabHidden()).sheet(isPresented:$connect){AccountPairingSheet()}}
}
struct AccountDeviceInfo:View {
    @Environment(\.pixelAccent) private var pixelGreen
    var body:some View{AccountPage("Informações do dispositivo",keepTab:false,right:{EmptyView()}){
    AccountGlyph(icon:.laptop,color:pixelGreen,size:67).frame(width:100,height:100).background(Color(red:0.84,green:0.98,blue:0.81),in:Circle()).frame(maxWidth:.infinity).padding(.bottom,27)
    AccountSectionLabel(title:"Nome do dispositivo");AccountCard{AccountRow(title:"Este iPhone",arrow:false)}
    AccountSectionLabel(title:"Status do dispositivo").padding(.top,27);AccountCard{AccountRow(title:"Atividade",value:"Sessão local",arrow:false);AccountDivider();AccountRow(title:"Plataforma",value:"iOS",arrow:false);AccountDivider();AccountRow(title:"Localização",value:"Não coletada",arrow:false)}
    AccountSectionLabel(title:"Histórico de conversas").padding(.top,27);AccountCard{AccountRow(title:"As mensagens são armazenadas localmente.",arrow:false)}
}.modifier(PixelAccountTabHidden())}}
struct AccountPairingSheet:View {
    @Environment(\.pixelAccent) private var pixelGreen
    
    @Environment(\.dismiss) private var dismiss
    var profileOnly=false
    @State private var notice=true
    var body:some View{
        if profileOnly{PixelProfileQRCodeView()}
        else{devicePairingPreview}
    }
    private var devicePairingPreview:some View{VStack(spacing:0){
        AccountHeader(title:profileOnly ? "Meu QR code":"Escanear QR code",left:.close,leftLabel:"Fechar",action:{dismiss()}){EmptyView()}
        Text(profileOnly ? "Prévia do QR code do perfil Pixel.":"A conexão de dispositivos será disponibilizada quando o servidor do Pixel estiver integrado.").font(.system(size:17,weight:.medium)).foregroundStyle(pixelMuted).multilineTextAlignment(.center).padding(24).padding(.top,20)
        Spacer()
        if notice{VStack(spacing:25){ZStack{AccountGlyph(icon:.laptop,color:.gray.opacity(0.45),size:140).offset(x:-15);RoundedRectangle(cornerRadius:10).fill(Color(white:0.18)).frame(width:80,height:154).overlay{AccountGlyph(icon:.qr,size:36)}.offset(x:45)}.frame(height:190);AccountPrimaryButton(title:"OK"){notice=false}}.padding(22).background(.white,in:RoundedRectangle(cornerRadius:24)).padding(.horizontal,55)}
        else{RoundedRectangle(cornerRadius:16).strokeBorder(pixelInk.opacity(0.7),style:StrokeStyle(lineWidth:3,dash:[25,12])).frame(width:220,height:220).overlay{Text("Vinculação ainda indisponível").font(.caption).foregroundStyle(pixelMuted)}}
        Spacer()
        if !profileOnly{Text("Conectar com número de telefone").font(.system(size:17,weight:.medium)).foregroundStyle(pixelGreen).padding(.bottom,45)}
    }.padding(.top,10).background(accountSheetBackground).presentationCornerRadius(38)}
}
struct AccountPaymentsView:View {
    @Environment(\.pixelAccent) private var pixelGreen
    
    @State private var notice=false
    @State private var key=false
    var body:some View{AccountPage("Pagamentos",keepTab:false,right:{EmptyView()}){
        HStack(spacing:8){AccountGlyph(icon:.pix,color:.black,size:58).frame(width:76,height:76).background(pixelGreen,in:RoundedRectangle(cornerRadius:19)).rotationEffect(.degrees(-5));AccountGlyph(icon:.lock,color:.black,size:58).frame(width:65,height:76).background(Color(red:0.87,green:0.99,blue:0.83),in:RoundedRectangle(cornerRadius:14))}.frame(maxWidth:.infinity).padding(.vertical,23)
        Text("Pagamentos com Pix no Pixel").font(.system(size:23,weight:.bold)).multilineTextAlignment(.center).frame(maxWidth:.infinity).padding(.bottom,12)
        AccountNote(text:"Prévia visual. Nenhum banco está conectado e nenhum pagamento pode ser efetuado.",centered:true)
        AccountPrimaryButton(title:"Conectar banco"){notice=true}.padding(.top,10)
        Text("Área Pix").font(.system(size:21,weight:.semibold)).padding(.leading,16).padding(.top,36).padding(.bottom,16)
        HStack(spacing:8){ForEach([("Compartilhe seu Pix",AccountIcon.send),("Adicionar chaves Pix",.pix),("Fazer pagamento",.people)],id:\.0){label,icon in Button{if icon == .pix{key=true}else{notice=true}}label:{VStack(alignment:.leading,spacing:10){AccountGlyph(icon:icon,color:pixelGreen,size:24);Text(label).font(.system(size:15)).frame(maxWidth:.infinity,alignment:.leading)}.padding(16).frame(height:103,alignment:.topLeading).background(pixelCard,in:RoundedRectangle(cornerRadius:25))}.buttonStyle(.plain)}}
        Text("Seu banco conectado").font(.system(size:21,weight:.semibold)).padding(.leading,16).padding(.top,25).padding(.bottom,16)
        Button{notice=true}label:{AccountCard{AccountRow(title:"Banco",icon:.plus,arrow:false,circular:true)}}.buttonStyle(.plain)
        AccountNote(text:"A integração bancária ainda não está disponível.")
        HStack {Text("Transações").font(.system(size:21,weight:.semibold));Spacer();NavigationLink{AccountTransactionsView()}label:{Text("Mostrar tudo").font(.system(size:15,weight:.semibold)).padding(.horizontal,13).frame(height:30).background(pixelSurface(0.13),in:Capsule())}.buttonStyle(.plain)}.padding(.leading,16).padding(.top,20).padding(.bottom,12)
        NavigationLink{AccountPaymentDetail(transaction:.example)}label:{AccountTransactionRow(transaction:.example,showChevron:true)}.buttonStyle(.plain)
        AccountNote(text:"Exemplo fictício, sem transação financeira real.")
        Text("Privacidade e segurança").font(.system(size:21,weight:.semibold)).padding(.leading,16).padding(.top,25).padding(.bottom,12)
        AccountCard{AccountRow(title:"Chave de acesso",icon:.lock,subtitle:"Disponível somente após a integração de pagamentos.",arrow:false);AccountDivider(leading:64);NavigationLink{AccountPixPrivacy()}label:{AccountRow(title:"Quem pode ver minha chave Pix",icon:.eye,subtitle:"Preferência da prévia")}.buttonStyle(.plain)}
    }.modifier(PixelAccountTabHidden()).alert("Pagamentos indisponíveis",isPresented:$notice){Button("OK",role:.cancel){}}message:{Text("Não informe dados bancários. Este é apenas o protótipo visual do Pixel.")}.sheet(isPresented:$key){PixelNavigationStack{AccountPixKeyPreview()}}}
}
struct AccountPixKeyPreview:View {
    @Environment(\.pixelAccent) private var pixelGreen
    
    @Environment(\.dismiss) private var dismiss
    @State private var type="Celular"
    @State private var showType=false
    var body:some View{VStack(spacing:10){AccountHeader(title:"Adicionar chave Pix",left:.close,leftLabel:"Fechar",action:{dismiss()}){EmptyView()}.padding(.top,14)
        ScrollView{VStack(spacing:24){Image("PixBank").renderingMode(.original).frame(width:120,height:80).accessibilityHidden(true).padding(.top,12);Text("Adicione sua chave Pix para compartilhá-la com facilidade").font(.system(size:23,weight:.bold)).multilineTextAlignment(.center);AccountNote(text:"Prévia visual. Não informe uma chave real: o Pixel não armazena nem valida dados de pagamento.",centered:true)
            Button{showType=true}label:{AccountCard{AccountRow(title:"Tipo",value:type)}}.buttonStyle(.plain)
            ForEach(["Chave de exemplo","Nome completo na conta","Apelido da chave Pix (opcional)"],id:\.self){s in AccountCard{AccountRow(title:s,arrow:false,color:pixelMuted)}}
            NavigationLink{AccountPixPrivacy()}label:{AccountCard{AccountRow(title:"Quem pode ver minha chave Pix",icon:.eye,subtitle:"Meus contatos")}}.buttonStyle(.plain)
            AccountPill(text:"Salvar",color:pixelMuted){}.disabled(true).frame(maxWidth:.infinity)
        }.padding(16)}.scrollIndicators(.hidden)
    }.background(pixelBackground).toolbar(.hidden,for:.navigationBar).pixelBottomSheet(isPresented:$showType){VStack{AccountHeader(title:"Tipo",left:nil,action:{}){AccountCircleButton(icon:.close,label:"Fechar"){showType=false}};AccountCard(sheet:true){ForEach(["CPF","CNPJ","Email","Chave aleatória","Celular"],id:\.self){x in Button{type=x;showType=false}label:{AccountRow(title:x,icon:x==type ? .check:nil,arrow:false,color:x==type ? pixelGreen:pixelInk)}.buttonStyle(.plain);if x != "Celular"{AccountDivider()}}}.padding(16);Spacer()}.padding(.top,10).background(accountSheetBackground).presentationDetents([.medium]).pixelBottomSheetLayout([.medium]).presentationCornerRadius(38)}}
}
struct AccountPixPrivacy:View { var body:some View{PrivacyAudienceView(field:.pix)} }
