import SwiftUI
import UIKit

struct AccountLocalSettings:View {
    @State private var menu=false
    @State private var add=false
    @State private var report=false
    @State private var remove=false
    var body:some View{AccountPage("Conta",right:{PixelMorphMenuPlaceholder()}){
        Button{add=true}label:{AccountCard{AccountRow(title:"Adicionar conta")}}.buttonStyle(.plain).padding(.top,35)
        AccountSectionLabel(title:"Acesso e segurança").padding(.top,26)
        AccountCard{NavigationLink{SecurityPasskeys()}label:{AccountRow(title:"Chaves de acesso")}.buttonStyle(.plain);AccountDivider();NavigationLink{SecurityPassword()}label:{AccountRow(title:"Senha")}.buttonStyle(.plain);AccountDivider();NavigationLink{SecurityEmail()}label:{AccountRow(title:"Endereço de email")}.buttonStyle(.plain);AccountDivider();NavigationLink{SecurityTwoStep()}label:{AccountRow(title:"Verificação em duas etapas")}.buttonStyle(.plain);AccountDivider();NavigationLink{SecurityNotifications()}label:{AccountRow(title:"Notificações de segurança")}.buttonStyle(.plain)}
        AccountSectionLabel(title:"Sua conta").padding(.top,26)
        AccountCard{NavigationLink{SecurityUsername()}label:{AccountRow(title:"Nome de usuário")}.buttonStyle(.plain);AccountDivider();NavigationLink{SecurityPhone()}label:{AccountRow(title:"Mudar número")}.buttonStyle(.plain);AccountDivider();NavigationLink{SecurityLogout()}label:{AccountRow(title:"Desconectar",arrow:false,color:.red)}.buttonStyle(.plain)}
    }.pixelAccountMorphMenu(expanded:$menu,menuHeight:135){
        PixelMorphMenuRow(title:"Pedir dados da conta",icon:"doc.text"){menu=false;report=true}
        PixelMorphMenuRow(title:"Apagar conta",icon:"trash",destructive:true){menu=false;remove=true}
    }.fullScreenCover(isPresented:$add){SecurityAddAccount()}.sheet(isPresented:$report){PixelNavigationStack{AccountUnavailable(title:"Pedir dados da conta",detail:"O relatório da conta será habilitado quando o serviço de contas for conectado.")}}.alert("Apagar conta",isPresented:$remove){Button("OK",role:.cancel){}}message:{Text("Não existe conta conectada ao servidor. Nenhum dado será apagado.")}}
}
// One fixed, edge-attached account selector. Unlike a native compact detent,
// this panel cannot float above the home indicator or expand to full screen.
struct SecurityAddAccount:View {
    @Environment(\.pixelAccent) private var pixelGreen
    @EnvironmentObject private var model:PixelStore
    @Environment(\.dismiss) private var dismiss
    @State private var notice=false
    @AppStorage("pixel.demo.avatar") private var avatarIndex=0
    private let panelHeight:CGFloat=225

    var body:some View{
        GeometryReader{geo in
            let bottom=geo.safeAreaInsets.bottom
            ZStack(alignment:.bottom){
                Color.black.opacity(0.48).ignoresSafeArea()
                    .contentShape(Rectangle()).onTapGesture{dismiss()}
                    .accessibilityHidden(true)
                VStack(spacing:0){
                    Capsule().fill(pixelMuted.opacity(0.65))
                        .frame(width:52,height:4).padding(.top,9).padding(.bottom,10)
                        .frame(maxWidth:.infinity)
                        .contentShape(Rectangle())
                        .gesture(DragGesture(minimumDistance:8).onEnded{value in
                            if value.translation.height>42{dismiss()}
                        }).accessibilityHidden(true)
                    ViewThatFits(in:.vertical){
                        content(minimumOnly:false)
                        ScrollView{content(minimumOnly:true)}.scrollIndicators(.hidden)
                    }.padding(.horizontal,16).padding(.bottom,10)
                }
                .frame(height:min(panelHeight,max(148,geo.size.height-20)))
                .padding(.bottom,bottom)
                .frame(maxWidth:.infinity)
                .background(accountSheetBackground,in:UnevenRoundedRectangle(topLeadingRadius:30,topTrailingRadius:30))
                .accessibilityElement(children:.contain)
                .accessibilityAction(.escape){dismiss()}
            }
            .frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.bottom)
            .ignoresSafeArea(.container,edges:[.top,.bottom])
        }
        .presentationBackground(.clear)
        .alert("Prévia de contas",isPresented:$notice){Button("OK",role:.cancel){}}message:{Text("O Pixel ainda não possui autenticação de contas.")}
    }

    private func content(minimumOnly:Bool)->some View{
        VStack(alignment:.leading,spacing:12){
            Text("Adicione outra conta do Pixel para alternar facilmente entre suas contas.")
                .font(.system(size:14,weight:.semibold))
                .foregroundStyle(pixelMuted).fixedSize(horizontal:false,vertical:true)
            VStack(spacing:0){
                HStack(spacing:12){
                    Avatar(initials:pixelProfileInitials(model.profile.name),color:avatarIndex%5,size:40,photoJPEG:model.profile.photoJPEG)
                    VStack(alignment:.leading,spacing:3){
                        Text(model.profile.name).font(.system(size:17))
                        Text("Perfil local").font(.system(size:15)).foregroundStyle(pixelMuted)
                    }
                    Spacer(minLength:4)
                    AccountGlyph(icon:.check,color:.black,size:14).frame(width:20,height:20)
                        .background(pixelGreen,in:Circle())
                }.padding(.horizontal,15).padding(.vertical,8)
                .frame(minHeight:60,maxHeight:minimumOnly ? nil:.infinity)
                AccountDivider(leading:0)
                Button{notice=true}label:{
                    HStack(spacing:14){
                        AccountGlyph(icon:.plus,size:24).frame(width:40,height:40)
                            .background(pixelSurface(0.18),in:Circle())
                        Text("Adicionar conta do Pixel").font(.system(size:17))
                            .multilineTextAlignment(.leading)
                        Spacer(minLength:0)
                    }.foregroundStyle(pixelInk).padding(.horizontal,15).padding(.vertical,6)
                        .frame(minHeight:52,maxHeight:minimumOnly ? nil:.infinity)
                        .contentShape(Rectangle())
                }.buttonStyle(.plain)
            }
            .overlay{RoundedRectangle(cornerRadius:18).strokeBorder(pixelMuted.opacity(0.5),lineWidth:1)}
        }
    }
}
struct SecurityArtwork:View {
    @Environment(\.pixelAccent) private var pixelGreen
    
    let icon:AccountIcon
    var body:some View{ZStack{if icon == .key{Circle().fill(pixelGreen).frame(width:29,height:29).offset(x:-4,y:-15);RoundedRectangle(cornerRadius:10).fill(pixelGreen).frame(width:42,height:25).offset(x:-6,y:16);AccountGlyph(icon:.key,color:Color(red:0.87,green:0.99,blue:0.83),size:38).offset(x:19,y:8)}
        else if icon == .envelope{RoundedRectangle(cornerRadius:7).fill(pixelGreen).frame(width:70,height:56).overlay{AccountGlyph(icon:.envelope,color:.black,size:68)}}
        else if icon == .lock {AccountGlyph(icon:.lock,color:pixelGreen,size:75)}
        else {AccountGlyph(icon:icon,color:pixelGreen,size:72)}
    }.frame(maxWidth:.infinity).frame(height:95)}
}
struct SecurityPasskeys:View{
    @Environment(\.pixelAccent) private var pixelGreen
    
    @State private var notice=false
    var body:some View{AccountPage("Chaves de acesso",right:{EmptyView()}){
        SecurityArtwork(icon:.key).padding(.top,12)
        Text("Gerenciar chaves\nde acesso").font(.system(size:28,weight:.semibold)).multilineTextAlignment(.center).frame(maxWidth:.infinity).padding(.top,8)
        Text("Acesse o Pixel da mesma forma que você desbloqueia seu celular: com Face ID, Touch ID ou código do dispositivo.").font(.system(size:17)).multilineTextAlignment(.center).padding(.top,20)
        AccountNote(text:"As chaves de acesso serão integradas ao gerenciador de senhas quando a autenticação estiver disponível. Nenhuma chave real está cadastrada.",centered:true).padding(.top,10)
        AccountCard{Button{notice=true}label:{AccountRow(title:"Adicionar chave de acesso",icon:.plus,arrow:false,color:pixelGreen)}.buttonStyle(.plain);AccountDivider(leading:60);AccountRow(title:"Nenhuma chave de acesso",subtitle:"Prévia visual",arrow:false,color:pixelMuted)}.padding(.top,42)
    }.alert("Chaves de acesso",isPresented:$notice){Button("OK",role:.cancel){}}message:{Text("A autenticação ainda não está integrada.")}}
}
struct SecurityPassword:View{
    @Environment(\.pixelAccent) private var pixelGreen
    
    @Environment(\.dismiss) private var dismiss
    @State private var create=false
    var body:some View{VStack(spacing:0){AccountHeader(title:"Senha",action:{dismiss()}){EmptyView()};Text("* * *").font(.system(size:28)).foregroundStyle(.black).frame(width:92,height:40).background(pixelGreen,in:RoundedRectangle(cornerRadius:7)).padding(.top,50);Text("Você poderá usar uma senha para se conectar e fazer a verificação em duas etapas.").font(.system(size:17)).multilineTextAlignment(.center).padding(24).padding(.top,33);Spacer();AccountPrimaryButton(title:"Criar senha"){create=true}.padding(16).padding(.bottom,9)}.background(pixelBackground.ignoresSafeArea()).toolbar(.hidden,for:.navigationBar).toolbar(.hidden,for:.tabBar).sheet(isPresented:$create){SecurityPasswordSheet()}}
}
struct SecurityPasswordSheet:View {
    @Environment(\.pixelAccent) private var pixelGreen
    
    @Environment(\.dismiss) private var dismiss
    @State private var first=""
    @State private var second=""
    @State private var showFirst=false
    @State private var showSecond=false
    @State private var notice=false
    var checks:[Bool]{[first.count>=8,first.contains(where:{$0.isLetter}) && first.contains(where:{$0.isNumber}),!first.isEmpty && first==second]}
    private func field(_ title:String,text:Binding<String>,show:Binding<Bool>)->some View{HStack{Group{if show.wrappedValue{TextField(title,text:text)}else{SecureField(title,text:text)}}.textInputAutocapitalization(.never).autocorrectionDisabled();Button{show.wrappedValue.toggle()}label:{AccountGlyph(icon:.eye,color:pixelMuted,size:24)}.buttonStyle(.plain)}.padding(.horizontal,16).frame(height:44).background(accountSheetCard,in:RoundedRectangle(cornerRadius:11))}
    var body:some View{VStack(spacing:0){AccountHeader(title:"Criar senha",left:.close,leftLabel:"Fechar",action:{dismiss()}){EmptyView()};VStack(spacing:24){field("Senha de teste",text:$first,show:$showFirst);field("Insira a senha de teste novamente",text:$second,show:$showSecond);VStack(alignment:.leading,spacing:6){ForEach(Array(["Pelo menos 8 caracteres","Pelo menos 1 letra e 1 número","As senhas correspondem"].enumerated()),id:\.offset){i,label in HStack(spacing:6){AccountGlyph(icon:.check,color:checks[i] ? pixelGreen:pixelMuted,size:14);Text(label).font(.system(size:13.5)).foregroundStyle(checks[i] ? pixelGreen:pixelMuted)}};Text("Use apenas uma senha inventada. Nada será salvo ou transmitido.").font(.caption).foregroundStyle(pixelMuted)}.frame(maxWidth:.infinity,alignment:.leading)}.padding(20).padding(.top,25);Spacer();AccountPrimaryButton(title:"Salvar"){first="";second="";notice=true}.disabled(!checks.allSatisfy{$0}).opacity(checks.allSatisfy{$0} ? 1:0.35).padding(16)}.padding(.top,10).background(accountSheetBackground).presentationCornerRadius(38).alert("Teste concluído",isPresented:$notice){Button("OK"){dismiss()}}message:{Text("Nenhuma senha foi armazenada.")}}
}
struct SecurityEmail:View{
    @State private var menu=false
    @State private var edit=false
    @State private var removed=false
    @State private var email="perfil@example.invalid"
    var body:some View{AccountPage("Endereço de email",right:{AccountPill(text:"Editar"){menu=true}}){
        SecurityArtwork(icon:.envelope).padding(.top,18)
        Text("O email poderá ser utilizado para avisos sobre login, segurança ou atualizações da conta. Seu email não será exibido a outras pessoas.").font(.system(size:17)).multilineTextAlignment(.center).padding(.top,38).padding(.horizontal,10)
        AccountSectionLabel(title:"EMAIL").padding(.top,34)
        AccountCard{AccountRow(title:removed ? "Nenhum email":email,arrow:false,color:pixelMuted)}
        AccountNote(text:"Endereço fictício • não verificado.")
    }.pixelBottomSheet(isPresented:$menu){VStack{AccountHeader(title:"Editar email",left:nil,action:{}){AccountCircleButton(icon:.close,label:"Fechar"){menu=false}};AccountCard(sheet:true){Button{menu=false;DispatchQueue.main.asyncAfter(deadline:.now()+0.3){edit=true}}label:{AccountRow(title:"Mudar email",icon:.pencil,arrow:false)}.buttonStyle(.plain);AccountDivider();Button{removed=true;menu=false}label:{AccountRow(title:"Remover email",icon:.trash,arrow:false,color:.red)}.buttonStyle(.plain)}.padding(16);Spacer()}.padding(.top,10).background(accountSheetBackground).presentationDetents([.height(215),.large]).pixelBottomSheetLayout([.height(215),.large]).presentationCornerRadius(38)}.sheet(isPresented:$edit){SecurityEmailSheet(email:email){email=$0;removed=false}}}
}
struct SecurityEmailSheet:View{
    @Environment(\.dismiss) private var dismiss
    @State var email:String
    var onSave:(String)->Void
    @FocusState private var focus:Bool
    var body:some View{VStack(spacing:0){AccountHeader(title:"Mudar e-mail",left:.close,leftLabel:"Fechar",action:{dismiss()}){EmptyView()};Text("Use apenas um endereço de exemplo. Nenhum email será enviado ou verificado.").font(.system(size:17)).multilineTextAlignment(.center).padding(25).padding(.top,26);HStack{TextField("exemplo@example.invalid",text:$email).textInputAutocapitalization(.never).keyboardType(.emailAddress).autocorrectionDisabled().focused($focus);Button{email=""}label:{AccountGlyph(icon:.close,color:pixelMuted,size:17)}}.padding(16).frame(height:51).background(accountSheetCard,in:Capsule()).padding(.horizontal,16);Spacer();AccountPrimaryButton(title:"Mudar email"){onSave(email);dismiss()}.disabled(!email.contains("@")).opacity(email.contains("@") ? 1:0.4).padding(16);if focus{HStack(spacing:8){ForEach(["@example.invalid","@example.com","@example.org"],id:\.self){domain in Button{email=String(email.split(separator:"@").first ?? "")+domain}label:{Text(domain).font(.caption2).padding(8).background(accountSheetCard,in:Capsule())}.buttonStyle(.plain)}}}}.padding(.top,10).background(accountSheetBackground).presentationCornerRadius(38)}
}
struct SecurityTwoStep:View{
    @State private var notice=false
    var body:some View{AccountPage("Verificação em duas etapas",keepTab:true,right:{EmptyView()}){SecurityArtwork(icon:.lock);Text("Adicione uma camada extra de segurança para ajudar a proteger sua conta.").font(.system(size:17)).multilineTextAlignment(.center).padding(.top,12).padding(.bottom,25);AccountCard{Button{notice=true}label:{HStack{Text("Verificação em duas etapas");Spacer();Toggle("",isOn:.constant(false)).labelsHidden().allowsHitTesting(false)}.padding(.horizontal,20).frame(height:51)}.buttonStyle(.plain)};NavigationLink{SecurityTrustedDevices()}label:{AccountCard{AccountRow(title:"Dispositivos confiáveis")}}.buttonStyle(.plain).padding(.top,35);AccountNote(text:"Visualize e gerencie a lista de dispositivos confiáveis quando a autenticação estiver integrada.")}.alert("Ainda indisponível",isPresented:$notice){Button("OK",role:.cancel){}}message:{Text("A verificação não está implementada no protótipo.")}}
}
struct SecurityTrustedDevices:View {
    @Environment(\.dismiss) private var dismiss
    var body:some View{VStack(spacing:0){AccountHeader(title:"Dispositivos confiáveis",action:{dismiss()}){EmptyView()};AccountCard{AccountRow(title:"Nenhum dispositivo confiável",arrow:false,color:pixelMuted)}.padding(.top,35).padding(.horizontal,16);AccountNote(text:"Quando a verificação em duas etapas estiver disponível, você poderá gerenciar dispositivos confiáveis.").padding(.horizontal,16);Spacer();AccountPrimaryButton(title:"Confiar neste dispositivo"){}.disabled(true).opacity(0.5).padding(16)}.background(pixelBackground.ignoresSafeArea()).toolbar(.hidden,for:.navigationBar).toolbar(.hidden,for:.tabBar)}
}
struct SecurityNotifications:View {
    @Environment(\.pixelAccent) private var pixelGreen
    
    @AppStorage("pixel.security.notifications.preview") private var show=false
    var body:some View{AccountPage("Notificações de segurança",keepTab:true,right:{EmptyView()}){SecurityArtwork(icon:.lock).padding(.top,45).padding(.bottom,22);VStack(alignment:.leading,spacing:12){Text("Privacidade das conversas e ligações").font(.system(size:18,weight:.semibold));Text("A criptografia de ponta a ponta é uma proteção planejada para o Pixel. Neste protótipo, os dados ainda são locais, sem criptografia de ponta a ponta ou serviço de mensagens.");ForEach([("Mensagens de texto e de voz",AccountIcon.chat),("Ligações de voz e de vídeo",.broadcast),("Fotos, vídeos e documentos",.document),("Compartilhamento de localização",.eye),("Atualizações de status",.notification)],id:\.0){x in HStack(spacing:12){AccountGlyph(icon:x.1,size:20);Text(x.0).font(.system(size:15))}}}.font(.system(size:17)).padding(.horizontal,16);AccountCard{AccountToggle(title:"Mostrar notificações de segurança neste dispositivo",value:$show)}.padding(.top,20);AccountNote(text:"Preferência local de demonstração; nenhuma notificação de segurança será emitida.")}.tint(pixelGreen)}
}
struct SecurityUsername:View {
    @Environment(\.pixelAccent) private var pixelGreen
    
    @EnvironmentObject private var model:PixelStore
    @AppStorage("pixel.username.visibility") private var visibility="Todos"
    @State private var menu=false
    @State private var edit=false
    @State private var delete=false
    var body:some View{AccountPage("Nome de usuário",keepTab:true,right:{AccountPill(text:"Editar"){menu=true}}){
        Text("@").font(.system(size:76,weight:.medium)).foregroundStyle(pixelGreen).frame(maxWidth:.infinity).padding(.top,20);Text(model.profile.handle.isEmpty ? "Sem nome de usuário":model.profile.handle).font(.system(size:28,weight:.semibold)).frame(maxWidth:.infinity).padding(.top,10)
        Text("Seu nome de usuário identifica seu perfil no Pixel. O contato pelo nome de usuário será integrado ao servidor futuramente.").font(.system(size:17)).multilineTextAlignment(.center).padding(.top,16).padding(.horizontal,12)
        NavigationLink{SecurityUsernameVisibility()}label:{AccountCard{AccountRow(title:"Fale comigo usando meu nome de usuário",subtitle:visibility)}}.buttonStyle(.plain).padding(.top,35)
    }.pixelBottomSheet(isPresented:$menu){VStack{AccountHeader(title:"Editar nome de usuário",left:nil,action:{}){AccountCircleButton(icon:.close,label:"Fechar"){menu=false}};AccountCard(sheet:true){Button{menu=false;DispatchQueue.main.asyncAfter(deadline:.now()+0.3){edit=true}}label:{AccountRow(title:"Mudar nome de usuário",icon:.pencil,arrow:false)}.buttonStyle(.plain);AccountDivider();Button{menu=false;DispatchQueue.main.asyncAfter(deadline:.now()+0.3){delete=true}}label:{AccountRow(title:"Apagar nome de usuário",icon:.trash,arrow:false,color:.red)}.buttonStyle(.plain)}.padding(16);Spacer()}.padding(.top,10).background(accountSheetBackground).presentationDetents([.height(220),.large]).pixelBottomSheetLayout([.height(220),.large]).presentationCornerRadius(38)}.sheet(isPresented:$edit){SecurityEditUsername()}.confirmationDialog("Apagar nome de usuário?",isPresented:$delete,titleVisibility:.visible){Button("Apagar",role:.destructive){var p=model.profile;p.handle="";model.profile=p};Button("Cancelar",role:.cancel){}}}
}
struct SecurityEditUsername:View {
    @EnvironmentObject private var model:PixelStore
    @Environment(\.dismiss) private var dismiss
    @State private var name=""
    var valid:Bool{!name.isEmpty && name != model.profile.handle && name.allSatisfy{$0.isLetter || $0.isNumber || $0=="_" || $0=="."}}
    var body:some View{VStack{AccountHeader(title:"Mudar nome de usuário",left:.close,leftLabel:"Fechar",action:{dismiss()}){AccountPill(text:"Salvar"){var p=model.profile;p.handle=name;model.profile=p;dismiss()}.disabled(!valid).opacity(valid ? 1:0.35)};HStack{Text("@").foregroundStyle(pixelMuted);TextField("Nome de usuário",text:$name).textInputAutocapitalization(.never).autocorrectionDisabled()}.padding(20).frame(height:53).background(accountSheetCard,in:Capsule()).padding(.horizontal,16).padding(.top,36);Spacer()}.padding(.top,10).background(accountSheetBackground).presentationCornerRadius(38).onAppear{name=model.profile.handle}}
}
struct SecurityUsernameVisibility:View {
    @AppStorage("pixel.username.visibility") private var visibility="Todos"
    @State private var generate=false
    var body:some View{AccountPage("Fale comigo usando meu nome de usuário",keepTab:true,right:{EmptyView()}){
        AccountSectionLabel(title:"Quem pode entrar em contato usando meu nome de usuário");AccountCard{Button{visibility="Todos"}label:{AccountChoiceRow(title:"Todos",selected:visibility=="Todos")}.buttonStyle(.plain);AccountDivider();Button{generate=true}label:{AccountRow(title:"Pessoas que sabem minha chave",value:visibility=="Pessoas que sabem minha chave" ? "✓":nil)}.buttonStyle(.plain)}
        AccountNote(text:"Preferência de demonstração, sem controle de acesso no servidor.")
    }.sheet(isPresented:$generate){SecurityUsernameKey{visibility="Pessoas que sabem minha chave"}}}
}
struct SecurityUsernameKey:View{
    @Environment(\.pixelAccent) private var pixelGreen
    
    @Environment(\.dismiss) private var dismiss
    var onSave:()->Void
    @State private var alpha=false
    @State private var key=String(Int.random(in:100000...999999))
    private func refresh(){key=alpha ? String((0..<6).compactMap{_ in "ABCDEFGHJKLMNPQRSTUVWXYZ23456789".randomElement()}):String(Int.random(in:100000...999999))}
    var body:some View{VStack{AccountHeader(title:"Chave do nome de usuário",left:.close,leftLabel:"Fechar",action:{dismiss()}){AccountPill(text:"Salvar chave",color:pixelGreen){onSave();dismiss()}};AccountCard(sheet:true){VStack(spacing:25){Text(key).font(.system(size:47,weight:.semibold,design:.monospaced)).tracking(7);Button("↻ Gerar outra chave"){refresh()}.font(.system(size:15,weight:.semibold)).foregroundStyle(pixelGreen)}.frame(maxWidth:.infinity).padding(24)}.padding(.horizontal,16).padding(.top,35);Button(alpha ? "Mudar para chave numérica":"Mudar para chave alfanumérica"){alpha.toggle();refresh()}.foregroundStyle(pixelGreen).font(.system(size:15,weight:.semibold)).padding(.top,50);AccountNote(text:"Código fictício, não utilizado para autenticação.",centered:true);Spacer()}.padding(.top,10).background(accountSheetBackground).presentationCornerRadius(38)}
}
struct SecurityPhone:View{
    @Environment(\.pixelAccent) private var pixelGreen
    
    @Environment(\.dismiss) private var dismiss
    @State private var next=false
    var body:some View{VStack(spacing:0){AccountHeader(title:"Mudar número",left:.close,leftLabel:"Fechar",action:{dismiss()}){AccountPill(text:"Avançar",color:next ? pixelMuted:pixelGreen){next=true}.disabled(next)}
        if next {VStack(spacing:25){VStack(spacing:0){AccountSectionLabel(title:"Confirme o número antigo:");AccountCard{AccountRow(title:"País",value:"Brasil");AccountDivider();AccountRow(title:"Telefone",value:"+55 ••• ••••-••••",arrow:false)}};VStack(spacing:0){AccountSectionLabel(title:"Número novo:");AccountCard{AccountRow(title:"País",value:"Brasil");AccountDivider();AccountRow(title:"Telefone",value:"Número de exemplo",arrow:false,color:pixelMuted)}};AccountNote(text:"Prévia. Nenhum número real é solicitado ou alterado.")}.padding(16)}
        else {HStack(spacing:15){AccountGlyph(icon:.document,color:.black,size:36).frame(width:51,height:64).background(pixelGreen,in:RoundedRectangle(cornerRadius:8));Text("•••").foregroundStyle(pixelGreen);AccountGlyph(icon:.document,color:.black,size:36).frame(width:51,height:64).background(Color(red:0.87,green:0.99,blue:0.83),in:RoundedRectangle(cornerRadius:8))}.padding(.top,35);Text("O recurso mudar número permitirá transferir os dados da sua conta e suas configurações para um novo número de telefone.\n\nA mudança de número requer verificação por SMS ou ligação.\n\nNesta prévia, nenhuma conta nem número de telefone será alterado.").font(.system(size:15)).foregroundStyle(pixelMuted).multilineTextAlignment(.center).padding(16).padding(.top,24)}
        Spacer()
    }.background(pixelBackground.ignoresSafeArea()).toolbar(.hidden,for:.navigationBar).toolbar(.hidden,for:.tabBar)}
}
struct SecurityLogout:View{
    @State private var add=false
    @State private var notice=false
    var body:some View{AccountPage("Sair",keepTab:true,right:{EmptyView()}){
        Text("Confira as opções disponíveis para sua conta antes de desconectar.").font(.system(size:17)).padding(.horizontal,16).padding(.bottom,30)
        AccountCard{Button{add=true}label:{AccountRow(title:"Adicionar conta",icon:.people)}.buttonStyle(.plain);AccountDivider(leading:64);NavigationLink{AccountAppLockView()}label:{AccountRow(title:"Bloqueio do app",icon:.lock)}.buttonStyle(.plain);AccountDivider(leading:64);NavigationLink{AccountNotificationsView()}label:{AccountRow(title:"Gerenciar notificações",icon:.bell)}.buttonStyle(.plain);AccountDivider(leading:64);NavigationLink{AccountStorageView()}label:{AccountRow(title:"Liberar espaço de armazenamento",icon:.folder)}.buttonStyle(.plain);AccountDivider(leading:64);NavigationLink{AccountBackupView()}label:{AccountRow(title:"Fazer backup das conversas",icon:.cloud,subtitle:"Nenhum backup na nuvem")}.buttonStyle(.plain)}
        Button{notice=true}label:{AccountCard{AccountRow(title:"Sair",icon:.exit,arrow:false,color:.red)}}.buttonStyle(.plain).padding(.top,35);AccountNote(text:"Seu histórico e os demais dados permanecem neste dispositivo.")
    }.fullScreenCover(isPresented:$add){SecurityAddAccount()}.alert("Sessão local",isPresented:$notice){Button("OK",role:.cancel){}}message:{Text("Não há uma conta remota para desconectar. Nenhum dado será removido.")}}
}
struct AccountAppLockView:View{
    @Environment(\.pixelAccent) private var pixelGreen
    @EnvironmentObject private var appLock:PixelAppLockController
    var body:some View{
        PrivacyPage("Bloqueio do app"){
            AccountCard{
                AccountToggle(title:"Exigir o "+appLock.biometricName,value:Binding(
                    get:{appLock.enabled},set:{appLock.changeEnabled($0)}
                )).disabled(appLock.authenticating)
            }.padding(.top,35)
            AccountNote(text:"Quando ativado, o Pixel exigirá autenticação do iPhone ao abrir e após o intervalo escolhido fora do app. Você também pode usar o código do dispositivo quando oferecido pelo iOS.")
            if appLock.enabled{
                AccountCard{
                    ForEach(PixelAppLockDelay.allCases,id:\.self){value in
                        Button{appLock.chooseDelay(value)}label:{
                            AccountChoiceRow(title:value.rawValue,selected:appLock.delay==value)
                        }.buttonStyle(.plain).disabled(appLock.authenticating)
                        if value != .hour{AccountDivider()}
                    }
                }.padding(.top,25)
            }
            if appLock.authenticating{
                ProgressView("Verificando…").frame(maxWidth:.infinity).padding(.top,20)
            }
        }.tint(pixelGreen)
        .alert("Bloqueio do app",isPresented:Binding(get:{appLock.errorMessage != nil && !appLock.locked},set:{if !$0{appLock.clearError()}})){
            Button("OK",role:.cancel){appLock.clearError()}
        }message:{Text(appLock.errorMessage ?? "")}
    }
}
