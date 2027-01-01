import SwiftUI
import LocalAuthentication
import Security
import CryptoKit
import UIKit

// This is a local device UI lock, not message encryption or multi-device sync.
// Store a salted verifier in device-only Keychain, never the displayed code.
enum PixelLockSecret {
    private static let query:[String:Any] = [
        kSecClass as String:kSecClassGenericPassword,
        kSecAttrService as String:"com.pixel.messenger.ios.locked-chats",
        kSecAttrAccount as String:"secret-verifier-v1"
    ]
    private static func saved()->Data? {
        var q=query;q[kSecReturnData as String]=true;q[kSecMatchLimit as String]=kSecMatchLimitOne
        var result:CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary,&result)==errSecSuccess else{return nil}
        return result as? Data
    }
    static var exists:Bool { saved()?.count == 48 }
    private static func digest(_ code:String,salt:Data)->Data {
        Data(SHA256.hash(data:salt+Data(code.utf8)))
    }
    static func matches(_ code:String)->Bool {
        guard !code.isEmpty,let stored=saved(),stored.count==48 else{return false}
        let salt=Data(stored.prefix(16)), expected=Data(stored.suffix(32)), actual=digest(code,salt:salt)
        return zip(expected,actual).reduce(UInt8(0)){$0 | ($1.0 ^ $1.1)} == 0
    }
    static func save(_ code:String)->Bool {
        guard !code.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty,code.utf8.count<=256 else{return false}
        var bytes=[UInt8](repeating:0,count:16)
        let random=bytes.withUnsafeMutableBytes{SecRandomCopyBytes(kSecRandomDefault,16,$0.baseAddress!)}
        guard random==errSecSuccess else{return false}
        let salt=Data(bytes),data=salt+digest(code,salt:salt)
        let status=SecItemUpdate(query as CFDictionary,[kSecValueData as String:data] as CFDictionary)
        if status==errSecSuccess{return true}
        guard status==errSecItemNotFound else{return false}
        var q=query;q[kSecValueData as String]=data
        q[kSecAttrAccessible as String]=kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        return SecItemAdd(q as CFDictionary,nil)==errSecSuccess
    }
    static func remove()->Bool {
        let status=SecItemDelete(query as CFDictionary)
        return status==errSecSuccess || status==errSecItemNotFound
    }
}

@MainActor func pixelAuthenticateLock(_ reason:String) async -> Bool {
    let context=LAContext()
    context.localizedCancelTitle="Cancelar"
    var error:NSError?
    guard context.canEvaluatePolicy(.deviceOwnerAuthentication,error:&error) else{return false}
    do{return try await context.evaluatePolicy(.deviceOwnerAuthentication,localizedReason:reason)}
    catch{return false}
}

// A direct route (e.g. from the contact picker or call history) cannot bypass
// the folder. Backgrounding invalidates the temporary UI authorization.
struct PixelLockGate<Content:View>:View {
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dismiss) private var dismiss
    @State private var granted:Bool
    @State private var waiting=false
    @State private var failed=false
    @State private var typedSecret=""
    @AppStorage("pixel.lock.hideFolder") private var hideFolder=false
    let required:Bool
    let content:()->Content
    init(required:Bool,authorized:Bool=false,@ViewBuilder content:@escaping()->Content){
        self.required=required;_granted=State(initialValue:authorized);self.content=content
    }
    var body:some View {
        Group {
            if !required || granted {
                content().overlay{if required && scenePhase != .active{pixelBackground.ignoresSafeArea()}}
            } else {
                VStack(spacing:22){
                    HStack{AccountCircleButton(icon:.back,label:"Voltar"){dismiss()};Spacer()}.padding(.horizontal,16)
                    Spacer()
                    LockIntroArtwork().frame(width:120,height:120)
                    Text("Conversa trancada").font(.title2.bold())
                    Text(hideFolder && PixelLockSecret.exists ? "Insira seu código secreto para continuar.":"Autentique-se neste dispositivo para continuar.").font(.body).foregroundStyle(pixelMuted).multilineTextAlignment(.center)
                    if hideFolder && PixelLockSecret.exists{
                        SecureField("Código secreto",text:$typedSecret).textInputAutocapitalization(.never).autocorrectionDisabled().padding(14).background(accountSheetCard,in:Capsule()).padding(.horizontal,32)
                        AccountPrimaryButton(title:"Destrancar"){if PixelLockSecret.matches(typedSecret){granted=true;typedSecret=""}else{typedSecret="";failed=true}}.disabled(typedSecret.isEmpty).padding(.horizontal,32)
                    }else{AccountPrimaryButton(title:waiting ? "Verificando…":"Destrancar"){authenticate()}.disabled(waiting).padding(.horizontal,32)}
                    Spacer()
                }.background(pixelBackground.ignoresSafeArea())
                    .toolbar(.hidden,for:.navigationBar).toolbar(.hidden,for:.tabBar)
                    .alert("Não foi possível autenticar",isPresented:$failed){Button("OK",role:.cancel){}}message:{Text(hideFolder && PixelLockSecret.exists ? "Confira o código secreto e tente novamente.":"Use o Face ID ou o código do dispositivo configurado no iPhone.")}
            }
        }.onChange(of:scenePhase){_,phase in if phase == .background {granted=false;typedSecret=""}}
    }
    private func authenticate(){
        guard !waiting else{return};waiting=true
        Task{let result=await pixelAuthenticateLock("Destrancar conversa do Pixel");waiting=false;granted=result;failed = !result}
    }
}

struct LockIntroArtwork:View {
    var body:some View {
        ZStack{
            Circle().fill(Color(red:0.90,green:0.99,blue:0.85))
            RoundedRectangle(cornerRadius:22).fill(Color(red:0.97,green:0.95,blue:0.90))
                .overlay{RoundedRectangle(cornerRadius:22).strokeBorder(pixelSurface(0.10),lineWidth:1.8)}
                .frame(width:110,height:110).offset(x:17,y:20)
            VStack(alignment:.leading,spacing:10){
                HStack(spacing:5){RoundedRectangle(cornerRadius:2).fill(Color(red:0.37,green:0.79,blue:0.43)).frame(width:8,height:8);Capsule().fill(Color(red:0.37,green:0.79,blue:0.43)).frame(width:68,height:8)}
                RoundedRectangle(cornerRadius:4).fill(Color(red:0.70,green:0.89,blue:0.43)).frame(width:74,height:22)
                RoundedRectangle(cornerRadius:4).fill(Color(red:0.70,green:0.89,blue:0.43)).frame(width:60,height:22)
            }.offset(x:16,y:28)
        }.frame(width:110,height:110).clipShape(Circle())
            .overlay(alignment:.bottomTrailing){
                ZStack{Circle().fill(Color(red:0.40,green:0.82,blue:0.45));Circle().strokeBorder(Color(white:0.10),lineWidth:1.8)
                    LockChatGlyph().stroke(Color(white:0.10),style:StrokeStyle(lineWidth:1.7,lineCap:.round,lineJoin:.round)).frame(width:29,height:29)
                }.frame(width:46,height:46).offset(x:8,y:1)
            }.accessibilityHidden(true)
    }
}

struct LockChatGlyph:Shape {
    func path(in r:CGRect)->Path {
        let sx=r.width/24,sy=r.height/24
        func p(_ x:CGFloat,_ y:CGFloat)->CGPoint{CGPoint(x:r.minX+x*sx,y:r.minY+y*sy)}
        var a=Path()
        a.move(to:p(7,7));a.addLine(to:p(7,5));a.addQuadCurve(to:p(12,1.5),control:p(7,1.5));a.addQuadCurve(to:p(17,5),control:p(17,1.5));a.addLine(to:p(17,7))
        a.move(to:p(4,7));a.addQuadCurve(to:p(2,10),control:p(2,7));a.addLine(to:p(2,18));a.addQuadCurve(to:p(5,21),control:p(2,21));a.addLine(to:p(8,21));a.addLine(to:p(8,23));a.addLine(to:p(12,21));a.addLine(to:p(19,21));a.addQuadCurve(to:p(22,18),control:p(22,21));a.addLine(to:p(22,10));a.addQuadCurve(to:p(19,7),control:p(22,7));a.addLine(to:p(4,7))
        a.move(to:p(6,12));a.addLine(to:p(18,12));a.move(to:p(6,16));a.addLine(to:p(14,16))
        return a
    }
}

struct LockChangeSheet:View {
    @EnvironmentObject private var model:PixelStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.pixelAccent) private var accent
    let id:UUID
    var dismissBeforeAuth=false
    var afterChange:()->Void = {}
    @State private var busy=false
    @State private var error=false
    @State private var help=false
    private var unlocking:Bool {model.chat(id)?.locked==true}
    var body:some View {
        VStack(spacing:0){
            HStack{Spacer();AccountCircleButton(icon:.close,label:"Fechar"){dismiss()}}.padding(.horizontal,16).padding(.top,16)
            ScrollView{
                VStack(spacing:24){
                    LockIntroArtwork().frame(height:125).padding(.top,22)
                    Text(unlocking ? "Destrancar conversa":"Trancar e ocultar a conversa")
                        .font(.title2.weight(.semibold)).multilineTextAlignment(.center).padding(.top,10)
                    VStack(alignment:.leading,spacing:0){
                        Text(unlocking ? "Use a autenticação do dispositivo para devolver a conversa à lista normal.":"Use o Face ID ou o código do dispositivo para abrir a conversa. Para maior privacidade, as conversas trancadas ficarão separadas das demais.")
                            .font(.body).fixedSize(horizontal:false,vertical:true)
                        Button("Saiba mais"){help=true}.font(.body.weight(.semibold)).foregroundStyle(accent).buttonStyle(.plain)
                    }.frame(maxWidth:.infinity,alignment:.leading)
                }.padding(.horizontal,20)
            }.scrollIndicators(.hidden)
            AccountPrimaryButton(title:busy ? "Verificando…":"Continuar"){change()}.disabled(busy).padding(.horizontal,16).padding(.bottom,22).padding(.top,12)
        }.background(accountSheetBackground).presentationDetents([.height(478),.large]).pixelBottomSheetLayout([.height(478),.large], radius: 36, grabber: false)
            .presentationDragIndicator(.hidden).presentationCornerRadius(36).pixelNativeSheetBackground(accountSheetBackground)
            .alert("Autenticação não concluída",isPresented:$error){Button("OK",role:.cancel){}}message:{Text("A conversa não foi alterada. Configure ou use a autenticação do iPhone.")}
            .alert("Conversas trancadas",isPresented:$help){Button("OK",role:.cancel){}}message:{Text("Proteção da interface neste aparelho. As mensagens de demonstração ainda não possuem criptografia nem sincronização.")}
    }
    private func change(){
        guard !busy, model.chat(id) != nil else{return}
        let wasLocked=unlocking;busy=true
        // The introductory panel leaves before the system authentication prompt
        // when launched from the conversation list, matching the captured flow.
        if dismissBeforeAuth{dismiss()}
        Task{
            if dismissBeforeAuth{try? await Task.sleep(nanoseconds:320_000_000)}
            let ok=await pixelAuthenticateLock(wasLocked ? "Destrancar conversa do Pixel":"Trancar conversa do Pixel")
            busy=false
            guard ok else{
                if dismissBeforeAuth{model.lockAuthFailed=true}else{error=true}
                return
            }
            model.setLocked(id,!wasLocked)
            if !wasLocked{model.lockNotice=true}
            if !dismissBeforeAuth{dismiss()}
            afterChange()
        }
    }
}

struct LockSuccessOverlay:View {
    @EnvironmentObject private var model:PixelStore
    @Environment(\.pixelAccent) private var accent
    var body:some View {
        ZStack{
            Color.black.opacity(0.48).ignoresSafeArea().onTapGesture{model.lockNotice=false}
            VStack(alignment:.leading,spacing:12){
                Text("Conversa trancada").font(.headline)
                Text("Para maior privacidade, a conversa ficará separada das demais neste dispositivo.").font(.subheadline).foregroundStyle(pixelMuted)
                HStack(spacing:8){
                    Button{model.lockNotice=false}label:{Text("OK").font(.headline).frame(maxWidth:.infinity,minHeight:48).background(accent,in:Capsule()).foregroundStyle(.black)}
                    Button{model.lockNotice=false;model.lockHelp=true}label:{Text("Saiba mais").font(.headline).frame(maxWidth:.infinity,minHeight:48).background(pixelInk.opacity(0.12),in:Capsule())}
                }.buttonStyle(.plain).padding(.top,8)
            }.padding(18).frame(maxWidth:320).pixelGlass(RoundedRectangle(cornerRadius:34,style:.continuous))
                .padding(.horizontal,24)
        }
    }
}

struct LockedChatsView:View {
    @EnvironmentObject private var model:PixelStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.pixelAccent) private var accent
    @AppStorage("pixel.lock.hideFolder") private var hideFolder=false
    @AppStorage("pixel.lock.bannerDismissed") private var bannerDismissed=false
    @State private var secretEditor=false
    @State private var refresh=0
    @State private var changeRequest:Conversation?
    @State private var settings=false
    @State private var toast=false
    let authorized:Bool
    private var locked:[Conversation]{model.pinnedFirst(model.conversations.filter{$0.locked==true})}
    var body:some View{
        PixelLockGate(required:true,authorized:authorized){
            VStack(spacing:0){
                HStack(spacing:12){
                    AccountCircleButton(icon:.back,label:"Voltar"){dismiss()}
                    Text("Conversas trancadas").font(.headline).lineLimit(1).frame(maxWidth:.infinity,alignment:.leading)
                    AccountPill(text:"Configurações"){settings=true}
                }.padding(.horizontal,16).padding(.bottom,8)
                ScrollView{
                    VStack(spacing:0){
                        if !locked.isEmpty && !PixelLockSecret.exists && !bannerDismissed{
                            HStack(alignment:.top,spacing:12){
                                PixelControlGlyph(name:"lock",size:24,color:accent)
                                VStack(alignment:.leading,spacing:5){
                                    Text("Conversas trancadas em dispositivos conectados").font(.subheadline.weight(.semibold))
                                    Text("Crie um código secreto para acessar as conversas pela pesquisa neste dispositivo.").font(.footnote)
                                    Button("Crie um código secreto."){secretEditor=true}.font(.footnote.weight(.semibold)).foregroundStyle(accent).buttonStyle(.plain)
                                }.frame(maxWidth:.infinity,alignment:.leading)
                                Button{bannerDismissed=true}label:{PixelControlGlyph(name:"xmark",size:14,color:pixelMuted).frame(width:28,height:28)}.buttonStyle(.plain).accessibilityLabel("Fechar aviso")
                            }.padding(13).background(pixelCard,in:RoundedRectangle(cornerRadius:22)).padding(.horizontal,16).padding(.vertical,10).id(refresh)
                        }
                        ForEach(locked){chat in
                            NavigationLink{ChatView(id:chat.id,authorized:true)}label:{ConversationRow(chat:chat)}
                                .buttonStyle(.plain).contextMenu{Button("Destrancar conversa",systemImage:"lock.open"){changeRequest=chat}}
                            Rectangle().fill(pixelDivider).frame(height:0.5).padding(.leading,84).padding(.trailing,16)
                        }
                        if locked.isEmpty {LockedChatsEmptyState()}
                    }
                }.scrollIndicators(.hidden)
            }.background(pixelBackground.ignoresSafeArea())
            .navigationDestination(isPresented:$settings){PixelLockGate(required:true,authorized:true){LockedChatsSettings()}}
            .pixelBottomSheet(item:$changeRequest){chat in LockChangeSheet(id:chat.id)}
            .sheet(isPresented:$secretEditor){SecretCodeEditor{refresh+=1;showToast()}}
            .overlay(alignment:.bottom){if toast{LockToast(text:"Código secreto definido.").padding(.bottom,20)}}
        }.toolbar(.hidden,for:.navigationBar).toolbar(.hidden,for:.tabBar)
    }
    private func showToast(){toast=true;DispatchQueue.main.asyncAfter(deadline:.now()+2.5){toast=false}}
}

// Proportion of the empty-state asset in the supplied iPhone reference:
// 80pt round backing, 48pt custom filled lock/message artwork, 20pt to heading.
private struct LockedChatsEmptyState:View{
    @Environment(\.pixelAccent) private var accent
    var body:some View{
        VStack(spacing:10){
            ZStack{
                Circle().fill(pixelSurface(0.10)).frame(width:80,height:80)
                Canvas{ctx,size in
                    let x=size.width/48,y=size.height/48
                    func point(_ a:CGFloat,_ b:CGFloat)->CGPoint{CGPoint(x:a*x,y:b*y)}
                    var shackle=Path()
                    shackle.move(to:point(14,15))
                    shackle.addLine(to:point(14,10))
                    shackle.addQuadCurve(to:point(24,1.8),control:point(14,1.8))
                    shackle.addQuadCurve(to:point(34,10),control:point(34,1.8))
                    shackle.addLine(to:point(34,15))
                    ctx.stroke(shackle,with:.color(accent),style:StrokeStyle(lineWidth:3,lineCap:.round,lineJoin:.round))
                    // One continuous filled outline: no overlapped paths or holes.
                    var bubble=Path();bubble.move(to:point(11,14));bubble.addLine(to:point(37,14))
                    bubble.addQuadCurve(to:point(43,20),control:point(43,14))
                    bubble.addLine(to:point(43,36));bubble.addQuadCurve(to:point(37,42),control:point(43,42))
                    bubble.addLine(to:point(24,42));bubble.addLine(to:point(16,47))
                    bubble.addQuadCurve(to:point(13,46),control:point(13,49));bubble.addLine(to:point(13,42))
                    bubble.addLine(to:point(11,42));bubble.addQuadCurve(to:point(5,36),control:point(5,42))
                    bubble.addLine(to:point(5,20));bubble.addQuadCurve(to:point(11,14),control:point(5,14));bubble.closeSubpath()
                    ctx.fill(bubble,with:.color(accent))
                    var lines=Path();lines.move(to:point(14,24));lines.addLine(to:point(34,24));lines.move(to:point(14,32));lines.addLine(to:point(28,32))
                    ctx.stroke(lines,with:.color(pixelSurface(0.10)),style:StrokeStyle(lineWidth:3,lineCap:.round))
                }.frame(width:48,height:48)
            }.accessibilityHidden(true).padding(.bottom,8)
            Text("Nenhuma conversa trancada").font(.title2.weight(.semibold)).multilineTextAlignment(.center)
            Text("Para trancar suas conversas mais privadas, abra a conversa e acesse os dados do contato ou do grupo.")
                .font(.body).multilineTextAlignment(.center).fixedSize(horizontal:false,vertical:true)
        }.frame(maxWidth:.infinity).padding(.horizontal,20).padding(.top,26)
    }
}

struct LockToast:View{
    @Environment(\.pixelAccent) private var accent
    let text:String
    var body:some View{HStack(spacing:12){Image(systemName:"checkmark.circle").foregroundStyle(accent);Text(text).font(.subheadline.weight(.semibold))}.padding(.horizontal,20).frame(minHeight:48).background(pixelSurface(0.13),in:Capsule()).shadow(color:.black.opacity(0.4),radius:16)}
}

struct LockedChatsSettings:View{
    @Environment(\.pixelAccent) private var accent
    @AppStorage("pixel.lock.hideFolder") private var hidden=false
    @State private var codeExists=PixelLockSecret.exists
    @State private var hideExplanation=false
    @State private var editor=false
    @State private var secretOptions=false
    @State private var hideAfter=false
    @State private var toast=false
    @State private var removeFailed=false
    var body:some View{
        AccountPage("Configurar conversas trancadas",right:{EmptyView()}){
            AccountCard{
                Toggle(isOn:Binding(get:{hidden && codeExists},set:{value in if value{hideExplanation=true}else{hidden=false}})){
                    Text("Ocultar conversas trancadas").font(.body)
                }.tint(accent).padding(.horizontal,20).frame(minHeight:52)
            }.padding(.top,35)
            AccountNote(text:"As conversas trancadas não serão exibidas na sua lista de conversas. Para acessá-las, insira seu código secreto na barra de pesquisa na aba Conversas.")
            AccountCard{
                Button{if codeExists{secretOptions=true}else{hideAfter=false;editor=true}}label:{AccountRow(title:"Código secreto",value:codeExists ? "Ativado":"Desativado")}.buttonStyle(.plain)
            }.padding(.top,17)
            AccountNote(text:"Destranque suas conversas com um código secreto em vez do código do dispositivo. Apenas a interface local é protegida nesta versão.")
        }
        .sheet(isPresented:$hideExplanation){
            HideLockedExplanation(hasCode:codeExists,useExisting:{hidden=true;hideExplanation=false},create:{hideAfter=true;hideExplanation=false;DispatchQueue.main.asyncAfter(deadline:.now()+0.3){editor=true}})
        }
        .sheet(isPresented:$editor){SecretCodeEditor{codeExists=PixelLockSecret.exists;if hideAfter && codeExists{hidden=true};hideAfter=false;toast=true;DispatchQueue.main.asyncAfter(deadline:.now()+2.5){toast=false}}}
        .confirmationDialog("Código secreto",isPresented:$secretOptions,titleVisibility:.visible){
            Button("Mudar código secreto"){hideAfter=false;editor=true}
            Button("Desativar código secreto",role:.destructive){if PixelLockSecret.remove(){codeExists=false;hidden=false}else{removeFailed=true}}
            Button("Cancelar",role:.cancel){}
        }
        .alert("Não foi possível remover o código",isPresented:$removeFailed){Button("OK",role:.cancel){}}
        .overlay(alignment:.bottom){if toast{LockToast(text:"Código secreto definido.").padding(.bottom,20)}}
    }
}

struct HideLockedExplanation:View{
    @Environment(\.dismiss) private var dismiss
    let hasCode:Bool
    var useExisting:()->Void
    var create:()->Void
    var body:some View{
        VStack(spacing:0){
            AccountHeader(title:"Ocultar conversas trancadas",left:.close,leftLabel:"Fechar",action:{dismiss()}){EmptyView()}.padding(.top,16)
            ScrollView{
                VStack(spacing:18){
                    ZStack{
                        RoundedRectangle(cornerRadius:56).fill(Color(red:0.62,green:0.74,blue:0.80)).frame(width:150,height:100).rotationEffect(.degrees(-12))
                        RoundedRectangle(cornerRadius:14).fill(Color(red:0.87,green:0.91,blue:0.96)).overlay{RoundedRectangle(cornerRadius:14).strokeBorder(Color(red:0.30,green:0.46,blue:0.60),lineWidth:4)}
                            .frame(width:66,height:124).overlay(alignment:.top){VStack(alignment:.leading,spacing:9){Capsule().fill(Color(red:0.30,green:0.46,blue:0.60)).frame(width:32,height:4);HStack(spacing:3){Image(systemName:"magnifyingglass");Text("••••")}.font(.system(size:8)).foregroundStyle(.blue);ForEach(0..<3){i in HStack(spacing:4){Circle().fill(.blue.opacity(0.5)).frame(width:10,height:10);Capsule().fill(.blue.opacity(0.5)).frame(width:27,height:3)}}}.padding(.top,8)}
                    }.frame(height:140).padding(.top,35).accessibilityHidden(true)
                    Text("Oculte suas conversas usando um código secreto para maior privacidade").font(.title2.weight(.semibold)).multilineTextAlignment(.center)
                    Text("Para encontrar as conversas trancadas, insira seu código secreto na barra de pesquisa na aba Conversas. Se esquecer o código, use as configurações de privacidade para recuperar o acesso.").font(.body).multilineTextAlignment(.center)
                }.padding(.horizontal,24)
            }.scrollIndicators(.hidden)
            VStack(spacing:9){
                AccountPrimaryButton(title:hasCode ? "Usar código secreto":"Criar código secreto"){if hasCode{useExisting()}else{create()}}
                if hasCode{Button(action:create){Text("Mudar código secreto").font(.headline).frame(maxWidth:.infinity,minHeight:45).pixelGlass(Capsule(),interactive:true)}.buttonStyle(.plain)}
            }.padding(.horizontal,16).padding(.bottom,24)
        }.background(accountSheetBackground).presentationDetents([.large]).presentationCornerRadius(36).presentationDragIndicator(.hidden)
    }
}

struct SecretCodeEditor:View{
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dismiss) private var dismiss
    @Environment(\.pixelAccent) private var accent
    @FocusState private var focused:Bool
    @State private var first=""
    @State private var confirmation=""
    @State private var confirming=false
    @State private var error=false
    let onSaved:()->Void
    private var valid:Bool{!first.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty && first.utf8.count<=256}
    private var matches:Bool{valid && first==confirmation}
    var body:some View{
        VStack(alignment:.leading,spacing:20){
            AccountHeader(title:confirming ? "Confirmar código secreto":"Criar código secreto",left:confirming ? .back:.close,leftLabel:confirming ? "Voltar":"Fechar",action:{
                if confirming{confirming=false;confirmation="";focused=true}else{dismiss()}
            }){
                if confirming {
                    PixelRoundButton(icon:"checkmark",glyph:24,color:pixelAccentActionIconInk,tint:accent,label:"Confirmar"){save()}.disabled(!matches).opacity(matches ? 1:0.45)
                }else{
                    Button{advance()}label:{Text("Avançar").font(.body.weight(.medium)).foregroundStyle(.black).padding(.horizontal,15).frame(minHeight:44).background(accent,in:Capsule())}.buttonStyle(.plain).disabled(!valid).opacity(valid ? 1:0.45)
                }
            }.padding(.top,16)
            Text("O código secreto permite encontrar as conversas trancadas na barra de pesquisa e abri-las neste dispositivo.").font(.body).foregroundStyle(pixelMuted).fixedSize(horizontal:false,vertical:true).padding(.horizontal,24).padding(.top,12)
            VStack(alignment:.leading,spacing:8){
                HStack{
                    // SecureField prevents code exposure in keyboard suggestions or snapshots.
                    SecureField("Código secreto",text:confirming ? $confirmation:$first).textContentType(.none).textInputAutocapitalization(.never).autocorrectionDisabled().focused($focused).submitLabel(confirming ? .done:.next)
                        .onSubmit{if confirming{save()}else{advance()}}
                    if !(confirming ? confirmation:first).isEmpty{Button{if confirming{confirmation=""}else{first=""}}label:{Image(systemName:confirming && matches ? "checkmark.circle.fill":"xmark.circle.fill").foregroundStyle(confirming && matches ? accent:pixelMuted).frame(width:36,height:36)}.buttonStyle(.plain).accessibilityLabel("Limpar código")}
                }.frame(minHeight:44)
                if confirming && !confirmation.isEmpty{Text(matches ? "Os códigos que você inseriu são iguais.":"Os códigos ainda não são iguais.").font(.footnote).foregroundStyle(matches ? accent:pixelMuted)}
            }.padding(.horizontal,18).padding(.vertical,confirming && !confirmation.isEmpty ? 8:0).background(accountSheetCard,in:RoundedRectangle(cornerRadius:25)).padding(.horizontal,16)
            if !confirming{Text("Use uma palavra ou emoji fácil de lembrar.").font(.footnote).foregroundStyle(pixelMuted).padding(.horizontal,24).padding(.top,-12)}
            Spacer(minLength:0)
        }.background(accountSheetBackground).presentationDetents([.large]).presentationCornerRadius(36).presentationDragIndicator(.hidden)
            .onAppear{DispatchQueue.main.asyncAfter(deadline:.now()+0.35){focused=true}}
            .onDisappear{first="";confirmation=""}
            .onChange(of:scenePhase){_,phase in if phase == .background{first="";confirmation="";dismiss()}}
            .alert("Não foi possível salvar o código",isPresented:$error){Button("OK",role:.cancel){}}
    }
    private func advance(){guard valid else{return};confirming=true;confirmation="";focused=true}
    private func save(){guard matches else{return};guard PixelLockSecret.save(first) else{error=true;return};first="";confirmation="";focused=false;onSaved();dismiss()}
}
