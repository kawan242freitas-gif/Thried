import SwiftUI
import UIKit
import MessageUI
import CoreImage
import CoreImage.CIFilterBuiltins
import CoreTransferable
import UniformTypeIdentifiers

// RFC-reserved .example host. No backend exists for these codes; neither
// sharing nor scanning them can add anyone to a real group.
private enum GroupInviteDemoLink {
    static func key(for id: UUID) -> String {
        "pixel.demo.groupInviteToken.v1." + id.uuidString
    }
    static func validToken(_ token: String) -> String? {
        UUID(uuidString: token)?.uuidString.lowercased()
    }
    static func newToken() -> String { UUID().uuidString.lowercased() }
    static func url(_ token: String) -> URL {
        let path = validToken(token) ?? "demonstracao"
        return URL(string: "https://pixel.example/convite/" + path)!
    }
    static func text(group: String, token: String) -> String {
        "Link de demonstração do grupo \(group): \(url(token).absoluteString)\nEste link não permite entrar em um grupo real."
    }
}

private struct GroupInviteAvatar: View {
    let chat: Conversation?
    var size: CGFloat
    var body: some View {
        Avatar(initials: chat?.initials ?? "G",
               color: chat?.color ?? 0,
               size: size,
               photoJPEG: chat?.groupPreferences?.photoJPEG)
    }
}

private struct InviteActionRow: View {
    var title: String
    var icon: String
    var color: Color = pixelInk
    var chevron = false
    var body: some View {
        HStack(spacing:16) {
            Image(systemName:icon)
                .font(.system(size:22,weight:.regular))
                .frame(width:28,height:30)
                .accessibilityHidden(true)
            Text(title)
                .font(.body)
                .fixedSize(horizontal:false,vertical:true)
            Spacer(minLength:6)
            if chevron {
                Image(systemName:"chevron.right")
                    .font(.system(size:13,weight:.semibold))
                    .foregroundStyle(pixelMuted)
                    .accessibilityHidden(true)
            }
        }
        .foregroundStyle(color)
        .padding(.horizontal,20)
        .padding(.vertical,10)
        .frame(minHeight:51)
        .contentShape(Rectangle())
    }
}

private struct GroupLinkPNGRow: View {
    let title: String
    let asset: String
    var color: Color = pixelInk
    var body: some View {
        HStack(spacing: 8) {
            Text(title).font(.body).foregroundStyle(color).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 6)
            Image(asset).renderingMode(.template)
                .foregroundStyle(asset == "GroupPNGPermissions" ? pixelMuted : color)
                .frame(width: 32, height: 30)
                .offset(x: asset == "GroupPNGPermissions" ? 7.87 : (asset == "GroupPNGQR" ? -0.45 : 0))
                .accessibilityHidden(true)
        }
        .padding(.leading, 20).padding(.trailing, 16).padding(.vertical, 10)
        .frame(minHeight: 51).contentShape(Rectangle())
    }
}

// MARK: - Link do grupo
struct GroupInviteView: View {
    @EnvironmentObject private var model: PixelStore
    @Environment(\.pixelAccent) private var accent
    let id: UUID
    @AppStorage private var token: String
    @State private var forward=false
    @State private var sms=false
    @State private var reset=false
    @State private var copied=false
    @State private var smsUnavailable=false

    init(id: UUID) {
        self.id=id
        _token=AppStorage(wrappedValue:"",GroupInviteDemoLink.key(for:id))
    }
    private var chat: Conversation? { model.chat(id) }
    private var title: String { chat?.title ?? "Grupo" }
    private var inviteURL: URL { GroupInviteDemoLink.url(token) }
    private var invitation: String { GroupInviteDemoLink.text(group:title,token:token) }

    var body: some View {
        AccountPage("Link do grupo",right:{EmptyView()}) {
            VStack(spacing:23) {
                identity
                AccountCard {
                    Button {
                        UIPasteboard.general.url=inviteURL
                        copied=true
                    } label: {
                        GroupLinkPNGRow(title:"Copiar link",asset:"GroupPNGCopy",color:accent)
                    }.buttonStyle(.plain)
                    AccountDivider(leading:64)
                    Button{forward=true}label:{
                        GroupLinkPNGRow(title:"Encaminhar link no Pixel",asset:"GroupPNGForward",color:accent)
                    }.buttonStyle(.plain)
                    AccountDivider(leading:64)
                    Button {
                        if MFMessageComposeViewController.canSendText(){sms=true}
                        else{smsUnavailable=true}
                    } label: {
                        GroupLinkPNGRow(title:"Enviar link por SMS",asset:"GroupPNGSMS",color:accent)
                    }.buttonStyle(.plain)
                    AccountDivider(leading:64)
                    ShareLink(item:invitation) {
                        GroupLinkPNGRow(title:"Enviar link",asset:"GroupPNGShare",color:accent)
                    }.buttonStyle(.plain)
                    AccountDivider(leading:64)
                    NavigationLink {
                        GroupInviteQRView(id:id).modifier(PixelGroupTabHidden())
                    } label: {
                        GroupLinkPNGRow(title:"QR code",asset:"GroupPNGQR",color:accent)
                    }.buttonStyle(.plain)
                }
                AccountCard {
                    NavigationLink {
                        GroupInvitePermissionView(id:id).modifier(PixelGroupTabHidden())
                    } label: {
                        GroupLinkPNGRow(title:"Gerenciar permissões do link",asset:"GroupPNGPermissions")
                    }.buttonStyle(.plain)
                    AccountDivider(leading:64)
                    Button(role:.destructive){reset=true}label:{
                        GroupLinkPNGRow(title:"Redefinir link",asset:"GroupPNGReset",color:Color(red:1,green:0.34,blue:0.40))
                    }.buttonStyle(.plain)
                }
                AccountNote(text:"Este endereço é reservado a demonstrações. Compartilhe apenas para testar o layout; não há conexão com servidor nem entrada real no grupo.",centered:true)
            }
        }
        .onAppear{if GroupInviteDemoLink.validToken(token)==nil{token=GroupInviteDemoLink.newToken()}}
        .sheet(isPresented:$forward){
            GroupInviteForwardView(groupTitle:title,invitation:invitation)
        }
        .sheet(isPresented:$sms){
            InviteSMSComposer(text:invitation,onFinish:{sms=false})
                .ignoresSafeArea()
        }
        .alert("Link copiado",isPresented:$copied){
            Button("OK",role:.cancel){}
        } message: {
            Text("O endereço fictício foi copiado para a área de transferência.")
        }
        .alert("SMS indisponível",isPresented:$smsUnavailable){
            Button("OK",role:.cancel){}
        } message: {
            Text("Este dispositivo não permite abrir o compositor de SMS. Use Enviar link para escolher outro método.")
        }
        .confirmationDialog("Redefinir link?",isPresented:$reset,titleVisibility:.visible){
            Button("Redefinir link",role:.destructive){token=GroupInviteDemoLink.newToken()}
            Button("Cancelar",role:.cancel){}
        } message: {
            Text("O link e o QR code de demonstração serão substituídos por um novo endereço local. Nenhum convite real será alterado.")
        }
    }
    private var identity: some View {
        VStack(spacing:11){
            GroupInviteAvatar(chat:chat,size:76)
            Text(title).font(.title2.bold()).multilineTextAlignment(.center)
                .fixedSize(horizontal:false,vertical:true)
            Text(inviteURL.absoluteString)
                .font(.subheadline)
                .foregroundStyle(accent)
                .multilineTextAlignment(.center)
                .textSelection(.enabled)
                .fixedSize(horizontal:false,vertical:true)
                .padding(.horizontal,8)
            Text("Link de demonstração")
                .font(.caption)
                .foregroundStyle(pixelMuted)
        }
        .frame(maxWidth:.infinity)
        .padding(.vertical,9)
    }
}

// MARK: - QR code
private enum DemoInviteQR {
    static let context=CIContext()
    static func image(for url: URL) -> UIImage? {
        let filter=CIFilter.qrCodeGenerator()
        filter.message=Data(url.absoluteString.utf8)
        filter.correctionLevel="M"
        guard let output=filter.outputImage else{return nil}
        // Use a whole-number module scale, no smoothing, and a four-module
        // white quiet zone supplied by the card around the image.
        let scaled=output.transformed(by:CGAffineTransform(scaleX:12,y:12))
        guard let cg=context.createCGImage(scaled,from:scaled.extent) else{return nil}
        return UIImage(cgImage:cg)
    }
    static func shareImage(for qr: UIImage) -> UIImage {
        // One module remains exactly 12 pixels. A 48px margin gives
        // four whole white modules on every side of the shared PNG.
        let size=CGSize(width:qr.size.width+96,height:qr.size.height+96)
        let format=UIGraphicsImageRendererFormat()
        format.scale=1
        format.opaque=true
        let renderer=UIGraphicsImageRenderer(size:size,format:format)
        return renderer.image { ctx in
            ctx.cgContext.setFillColor(UIColor.white.cgColor)
            ctx.cgContext.fill(CGRect(origin:.zero,size:size))
            ctx.cgContext.interpolationQuality = .none
            qr.draw(in:CGRect(x:48,y:48,width:qr.size.width,height:qr.size.height),blendMode:.normal,alpha:1)
        }
    }
}

private struct InviteQRTransfer: Transferable {
    let data: Data
    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType:.png){item in item.data}
    }
}

struct GroupInviteQRView: View {
    @EnvironmentObject private var model: PixelStore
    @Environment(\.pixelAccent) private var accent
    @Environment(\.dismiss) private var dismiss
    let id: UUID
    @AppStorage private var token: String
    @State private var reset=false

    init(id: UUID) {
        self.id=id
        _token=AppStorage(wrappedValue:"",GroupInviteDemoLink.key(for:id))
    }
    private var chat: Conversation? {model.chat(id)}
    private var title:String {chat?.title ?? "Grupo"}
    private var inviteURL:URL {GroupInviteDemoLink.url(token)}
    private var qrImage:UIImage? {DemoInviteQR.image(for:inviteURL)}
    var body: some View {
        AccountPage("QR code",right:{qrShareButton}) {
            VStack(spacing:21) {
                if let qrImage {
                    qrCard(qrImage)
                } else {
                    ContentUnavailableView("QR code indisponível",systemImage:"qrcode",description:Text("Redefina o link para tentar novamente."))
                }
                AccountNote(text:"Este QR code contém somente o endereço fictício do grupo. Aponte uma câmera para testar a leitura; o endereço não abre uma conversa ou grupo real.",centered:true)
                AccountCard {
                    Button(role:.destructive){reset=true}label:{
                        InviteActionRow(title:"Redefinir QR code",icon:"arrow.clockwise",color:Color(red:1,green:0.34,blue:0.40))
                    }.buttonStyle(.plain)
                }
            }
            .padding(.top,21)
        }
        .onAppear{if GroupInviteDemoLink.validToken(token)==nil{token=GroupInviteDemoLink.newToken()}}
        .confirmationDialog("Redefinir QR code?",isPresented:$reset,titleVisibility:.visible){
            Button("Redefinir QR code",role:.destructive){token=GroupInviteDemoLink.newToken()}
            Button("Cancelar",role:.cancel){}
        } message: {
            Text("Será gerado um novo QR code e link local de demonstração para este grupo.")
        }
    }
    private func qrCard(_ qr:UIImage)->some View {
        VStack(spacing:12) {
            GroupInviteAvatar(chat:chat,size:64)
            VStack(spacing:5) {
                Text(title)
                    .font(.title2.weight(.semibold)).foregroundStyle(.black)
                    .multilineTextAlignment(.center).fixedSize(horizontal:false,vertical:true)
                Text("Grupo do Pixel")
                    .font(.subheadline).foregroundStyle(Color(white:0.36))
            }
            Image(uiImage:qr)
                .resizable().interpolation(.none).scaledToFit()
                .frame(maxWidth:216)
                .padding(20)
                .background(.white)
                .accessibilityLabel("QR code do link fictício")
            Text("DEMONSTRAÇÃO")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color(white:0.35))
                .accessibilityLabel("Código de demonstração")
        }
        .frame(maxWidth:320)
        .padding(.horizontal,22)
        .padding(.vertical,24)
        .background(.white,in:RoundedRectangle(cornerRadius:24,style:.continuous))
        .frame(maxWidth:.infinity)
    }
    @ViewBuilder private var qrShareButton:some View {
        if let qrImage,let png=DemoInviteQR.shareImage(for:qrImage).pngData(){
            ShareLink(item:InviteQRTransfer(data:png),preview:SharePreview("QR code de demonstração",image:Image(uiImage:qrImage))) {
                Image(systemName:"square.and.arrow.up")
                    .font(.system(size:22,weight:.medium))
                    .frame(width:44,height:44)
                    .pixelGlass(Circle(),interactive:true)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Compartilhar QR code")
        }
    }
}

// MARK: - Permissões do convite
private struct GroupInvitePermissionView: View {
    @EnvironmentObject private var model: PixelStore
    let id: UUID
    private var current:String{model.chat(id)?.groupPreferences?.share ?? "Somente admins"}
    var body: some View {
        AccountPage("Permissões do link",headerTopPadding:14,right:{EmptyView()}) {
            VStack(alignment:.leading,spacing:14){
                AccountSectionLabel(title:"Quem pode compartilhar o link do grupo")
                AccountCard{
                    ForEach(["Todos","Somente admins"],id:\.self){choice in
                        Button{
                            var prefs=model.chat(id)?.groupPreferences ?? DemoGroupPreferences()
                            prefs.share=choice
                            model.setGroupPreferences(id,prefs)
                        }label:{
                            AccountChoiceRow(title:choice,selected:current==choice)
                        }.buttonStyle(.plain)
                        if choice=="Todos"{AccountDivider()}
                    }
                }
                AccountNote(text:"A preferência fica salva neste dispositivo. Nesta versão, nenhum servidor verifica as permissões de convite.")
            }
        }
    }
}

// MARK: - Encaminhar para
private struct GroupInviteForwardView: View {
    @EnvironmentObject private var model:PixelStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.pixelAccent) private var accent
    @AppStorage("pixel.demo.avatar") private var avatarIndex=0
    // This is a local status draft, not a public or delivered update.
    @AppStorage("pixel.demo.groupInviteStatusDraft") private var statusDraft=""
    let groupTitle:String
    let invitation:String
    @State private var search=""
    @State private var selected:Set<UUID>=[]
    @State private var selectedStatus=false
    @State private var createGroup=false
    @State private var result:String?
    @State private var resultVisible=false
    @State private var sendError=false

    private var candidates:[Conversation] {
        model.conversations.filter{$0.blocked != true && $0.locked != true && !$0.isUnknownSender}
    }
    private var matching:[Conversation] {
        let query=search.trimmingCharacters(in:.whitespacesAndNewlines)
        return candidates.filter{query.isEmpty || $0.title.localizedCaseInsensitiveContains(query) || ($0.phone ?? "").localizedCaseInsensitiveContains(query) || ($0.username ?? "").localizedCaseInsensitiveContains(query)}
    }
    private var frequent:[Conversation] {
        Array(matching.sorted {
            let first=$0.favorite ? 1:0,second=$1.favorite ? 1:0
            if first != second{return first>second}
            return $0.messages.filter{$0.mine}.count > $1.messages.filter{$0.mine}.count
        }.prefix(4))
    }
    private var recent:[Conversation] {
        let existing=Set(frequent.map(\.id))
        return model.pinnedFirst(matching.filter{!existing.contains($0.id)})
    }
    private var total:Int {selected.count+(selectedStatus ? 1:0)}
    var body: some View {
        VStack(spacing:9){
            AccountHeader(title:"Encaminhar para",left:.close,leftLabel:"Fechar",action:{dismiss()}){
                Button {createGroup=true} label:{
                    Image(systemName:"person.2.badge.plus")
                        .font(.system(size:21,weight:.medium))
                        .frame(width:44,height:44)
                        .pixelGlass(Circle(),interactive:true)
                }.buttonStyle(.plain).accessibilityLabel("Novo grupo")
            }.padding(.top,16)
            PixelSearchField(text:$search,placeholder:"Pesquisar",glass:true).padding(.horizontal,16)
            ScrollView {
                VStack(alignment:.leading,spacing:18){
                    if search.isEmpty || "Meu status".localizedCaseInsensitiveContains(search) {
                        AccountCard(sheet:true){
                            Button {selectedStatus.toggle()}label:{statusRow}.buttonStyle(.plain)
                        }
                    }
                    if search.isEmpty{
                        if !frequent.isEmpty{section("Frequentes",chats:frequent)}
                        if !recent.isEmpty{section("Recentes",chats:recent)}
                    }else if !matching.isEmpty{
                        section("Resultados",chats:model.pinnedFirst(matching))
                    }else if !"Meu status".localizedCaseInsensitiveContains(search){
                        ContentUnavailableView.search(text:search)
                    }
                    AccountNote(text:"Os encaminhamentos são registrados apenas nas conversas locais. Meu status salva uma prévia de texto neste dispositivo.")
                }.padding(.horizontal,16).padding(.vertical,8)
            }.scrollIndicators(.hidden).scrollDismissesKeyboard(.interactively)
            .safeAreaInset(edge:.bottom,spacing:0){footer}
        }
        .background(accountSheetBackground)
        .presentationDetents([.large])
        .presentationCornerRadius(38)
        .presentationDragIndicator(.hidden)
        .sheet(isPresented:$createGroup){
            GroupCreationDemo(onCreate:{newID in
                selected.insert(newID)
                search=""
                createGroup=false
            })
        }
        .alert(result ?? "Concluído",isPresented:$resultVisible) {
            Button("OK",role:.cancel){dismiss()}
        } message:{
            Text(selectedStatus ? "A prévia do status ficou salva neste dispositivo. Nenhum conteúdo foi publicado na internet.":"Nenhum convite foi enviado a uma pessoa ou grupo real.")
        }
        .alert("Encaminhamento incompleto",isPresented:$sendError){
            Button("OK",role:.cancel){}
        } message:{
            Text("Uma ou mais conversas não estavam mais disponíveis. As demais foram registradas localmente.")
        }
    }
    private var statusRow:some View {
        HStack(spacing:14){
            Avatar(initials:pixelProfileInitials(model.profile.name),color:avatarIndex%5,size:47,photoJPEG:model.profile.photoJPEG)
                .overlay{Circle().strokeBorder(accent,style:StrokeStyle(lineWidth:1.7,dash:[12,3])).padding(-3)}
            VStack(alignment:.leading,spacing:4){
                Text("Meu status").font(.body.weight(.semibold))
                Text("Prévia de demonstração").font(.footnote).foregroundStyle(pixelMuted)
            }
            Spacer(minLength:6)
            selectionMark(selectedStatus)
        }.padding(.horizontal,16).padding(.vertical,11).frame(minHeight:66).contentShape(Rectangle())
    }
    private func section(_ title:String,chats:[Conversation])->some View {
        VStack(alignment:.leading,spacing:5){
            AccountSectionLabel(title:title)
            AccountCard(sheet:true){
                ForEach(chats){chat in
                    Button {
                        if selected.contains(chat.id){selected.remove(chat.id)}
                        else{selected.insert(chat.id)}
                    } label:{
                        HStack(spacing:13){
                            Avatar(initials:chat.initials,color:chat.color,size:47,photoJPEG:chat.groupPreferences?.photoJPEG)
                            Text(chat.title).font(.body.weight(.medium)).lineLimit(1).truncationMode(.tail)
                            Spacer(minLength:6)
                            selectionMark(selected.contains(chat.id))
                        }.padding(.horizontal,16).padding(.vertical,10).frame(minHeight:64).contentShape(Rectangle())
                    }.buttonStyle(.plain)
                    .accessibilityAddTraits(selected.contains(chat.id) ? .isSelected:[])
                    if chat.id != chats.last?.id{AccountDivider(leading:76)}
                }
            }
        }
    }
    private func selectionMark(_ checked:Bool)->some View{
        Image(systemName:checked ? "checkmark.circle.fill":"circle")
            .font(.system(size:23))
            .foregroundStyle(checked ? accent:pixelMuted)
            .accessibilityHidden(true)
    }
    private var footer:some View {
        HStack(spacing:9){
            VStack(alignment:.leading,spacing:4){
                Text(total==0 ? "Selecione os destinatários":"\(total) \(total==1 ? "destinatário":"destinatários")")
                    .font(.subheadline.weight(.semibold))
                Text(groupTitle)
                    .font(.caption).foregroundStyle(pixelMuted)
                    .lineLimit(1).truncationMode(.tail)
            }
            Spacer(minLength:6)
            PixelRoundButton(icon:"paperplane.fill",size:48,glyph:21,color:pixelAccentActionIconInk,tint:accent,label:"Encaminhar na demonstração"){send()}
                .opacity(total==0 ? 0.45:1).disabled(total==0)
        }
        .padding(.horizontal,20).padding(.vertical,12)
        .background(.ultraThinMaterial)
    }
    private func send(){
        guard total>0 else{return}
        var failedIDs:Set<UUID>=[]
        for id in selected{
            guard let destination=model.chat(id),destination.locked != true,destination.blocked != true,
                  !destination.isUnknownSender,model.send(invitation,to:id) else {
                failedIDs.insert(id);continue
            }
        }
        if selectedStatus{statusDraft=invitation}
        if !failedIDs.isEmpty {
            // Don't send a second copy to a destination already succeeded.
            selected=failedIDs.intersection(Set(candidates.map(\.id)))
            selectedStatus=false
            sendError=true
        }else{
            result=selectedStatus && selected.isEmpty ? "Prévia do status salva":"Link encaminhado localmente"
            resultVisible=true
        }
    }
}

// MARK: - Compositor de SMS do próprio iOS
private struct InviteSMSComposer:UIViewControllerRepresentable{
    let text:String
    var onFinish:()->Void
    func makeCoordinator()->Coordinator{Coordinator(onFinish:onFinish)}
    func makeUIViewController(context:Context)->MFMessageComposeViewController{
        let controller=MFMessageComposeViewController()
        controller.messageComposeDelegate=context.coordinator
        controller.body=text
        return controller
    }
    func updateUIViewController(_ controller:MFMessageComposeViewController,context:Context){}
    final class Coordinator:NSObject,MFMessageComposeViewControllerDelegate{
        var onFinish:()->Void
        init(onFinish:@escaping()->Void){self.onFinish=onFinish}
        func messageComposeViewController(_ controller:MFMessageComposeViewController,didFinishWith result:MessageComposeResult){onFinish()}
    }
}
