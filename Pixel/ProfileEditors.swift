import SwiftUI
import Foundation
import UIKit

private struct ProfileEditorSavePill:View{
    @Environment(\.pixelAccent) private var accent
    var enabled:Bool
    let action:()->Void
    var title:String="Salvar"
    var body:some View{
        Button(action:action){
            Text(title).font(.system(size:17,weight:.semibold))
                .foregroundStyle(enabled ? Color.black:pixelMuted)
                .padding(.horizontal,17).frame(height:44)
                .background(enabled ? accent:pixelSurface(0.25),in:Capsule())
        }.buttonStyle(.plain).disabled(!enabled)
    }
}

struct ProfileNameSheet:View{
    @EnvironmentObject private var model:PixelStore
    @Environment(\.dismiss) private var dismiss
    @State private var draft=""
    @FocusState private var focused:Bool
    private let limit=25
    private var clean:String{draft.trimmingCharacters(in:.whitespacesAndNewlines)}
    private var enabled:Bool{!clean.isEmpty && clean != model.profile.name}
    var body:some View{
        VStack(spacing:0){
            AccountHeader(title:"Nome",left:.close,leftLabel:"Cancelar",action:{dismiss()}){
                ProfileEditorSavePill(enabled:enabled,action:{
                    model.profile.name=clean;dismiss()
                })
            }.padding(.top,16)
            HStack(spacing:12){
                TextField("Nome",text:$draft)
                    .textInputAutocapitalization(.words).font(.system(size:17)).focused($focused)
                    .onChange(of:draft){_,value in if value.count>limit{draft=String(value.prefix(limit))}}
                if !draft.isEmpty{
                    Button{draft=""}label:{Image(systemName:"xmark.circle.fill").font(.system(size:17)).foregroundStyle(pixelMuted)}
                        .buttonStyle(.plain).accessibilityLabel("Limpar nome")
                }
            }.padding(.horizontal,18).frame(height:52)
                .background(accountSheetCard,in:Capsule())
                .padding(.top,20).padding(.horizontal,16)
            AccountNote(text:"Este não é seu nome de usuário. É o nome que aparece no seu perfil e nas conversas do Pixel.")
                .padding(.horizontal,12).padding(.top,5)
            Spacer(minLength:0)
        }.frame(maxWidth:.infinity,maxHeight:.infinity)
            .background(accountSheetBackground)
            .presentationDetents([.large]).presentationCornerRadius(38).presentationDragIndicator(.hidden)
            .onAppear{draft=model.profile.name;focused=true}
    }
}

struct ProfileUsernameView:View{
    @EnvironmentObject private var model:PixelStore
    @Environment(\.pixelAccent) private var accent
    @State private var edit=false
    @State private var audience=false
    @State private var info=false
    var body:some View{
        AccountPage("Nome de usuário",keepTab:true,right:{EmptyView()}){
            VStack(spacing:0){
                Text("@").font(.system(size:81,weight:.regular)).foregroundStyle(accent)
                    .padding(.top,45)
                Text(model.profile.handle.isEmpty ? "Nome de usuário":"@"+model.profile.handle)
                    .font(.system(size:26,weight:.semibold)).multilineTextAlignment(.center)
                    .padding(.top,11)
                Text("Use seu nome de usuário em vez do número de telefone para que outras pessoas encontrem você.").font(.system(size:16))
                    .foregroundStyle(pixelMuted).multilineTextAlignment(.center).fixedSize(horizontal:false,vertical:true)
                    .padding(.top,14).padding(.horizontal,22)
                Button("Saiba mais"){info=true}
                    .font(.system(size:16,weight:.medium)).foregroundStyle(accent).buttonStyle(.plain)
                    .padding(.top,7).padding(.bottom,38)
                AccountCard{
                    Button{audience=true}label:{
                        AccountRow(title:"Fale comigo usando meu nome de usuário",value:model.profile.usernameAudience ?? "Todos")
                    }.buttonStyle(.plain)
                }
                AccountNote(text:"Preferência salva somente neste dispositivo; a descoberta por nome de usuário ainda não está conectada.")
                Button{edit=true}label:{
                    Text("Editar").font(.system(size:17,weight:.medium)).foregroundStyle(accent)
                        .frame(maxWidth:.infinity,minHeight:53).contentShape(Rectangle())
                }.buttonStyle(.plain)
                    .background(pixelCard,in:RoundedRectangle(cornerRadius:26,style:.continuous))
                    .padding(.top,22)
            }
        }
        .sheet(isPresented:$edit){ProfileUsernameEditor()}
        .pixelBottomSheet(isPresented:$audience){
            ProfileAudienceSheet(title:"Nome de usuário",selection:model.profile.usernameAudience ?? "Todos"){model.profile.usernameAudience=$0}
        }
        .alert("Nome de usuário",isPresented:$info){Button("OK",role:.cancel){}}message:{
            Text("Este recurso organiza o seu perfil local do Pixel. O nome não foi registrado em um servidor e ninguém pode localizar sua conta por ele ainda.")
        }
    }
}
private struct ProfileUsernameEditor:View{
    @EnvironmentObject private var model:PixelStore
    @Environment(\.dismiss) private var dismiss
    @State private var draft=""
    @FocusState private var focused:Bool
    private var clean:String{
        let value=draft.trimmingCharacters(in:.whitespacesAndNewlines).lowercased()
        return value.hasPrefix("@") ? String(value.dropFirst()):value
    }
    private var valid:Bool{
        clean.count>=3 && clean.count<=30 && clean.unicodeScalars.allSatisfy{
            ($0.value>=97 && $0.value<=122) || ($0.value>=48 && $0.value<=57) || $0.value==95 || $0.value==46
        }
    }
    private var enabled:Bool{valid && clean != model.profile.handle}
    var body:some View{
        VStack(spacing:0){
            AccountHeader(title:"Nome de usuário",left:.close,leftLabel:"Cancelar",action:{dismiss()}){
                ProfileEditorSavePill(enabled:enabled,action:{model.profile.handle=clean;dismiss()})
            }.padding(.top,16)
            HStack(spacing:9){
                Text("@").font(.system(size:18)).foregroundStyle(pixelMuted)
                TextField("Nome de usuário",text:$draft).font(.system(size:17))
                    .textInputAutocapitalization(.never).autocorrectionDisabled().focused($focused)
                    .onChange(of:draft){_,value in if value.count>31{draft=String(value.prefix(31))}}
            }.padding(.horizontal,17).frame(height:52)
                .background(accountSheetCard,in:Capsule())
                .padding(.horizontal,16).padding(.top,24)
            AccountNote(text:"Use de 3 a 30 caracteres: letras minúsculas, números, pontos e sublinhados. A disponibilidade do nome não é consultada nesta demonstração.")
                .padding(.top,6).padding(.horizontal,12)
            if !draft.isEmpty && !valid{
                Text("Nome de usuário inválido").font(.footnote).foregroundStyle(.red).frame(maxWidth:.infinity,alignment:.leading).padding(.horizontal,32).padding(.top,5)
            }
            Spacer(minLength:0)
        }.frame(maxWidth:.infinity,maxHeight:.infinity)
            .background(accountSheetBackground)
            .presentationDetents([.large]).presentationCornerRadius(38).presentationDragIndicator(.hidden)
            .onAppear{draft=model.profile.handle;focused=true}
    }
}
private struct ProfileAudienceSheet:View{
    @Environment(\.dismiss) private var dismiss
    @Environment(\.pixelAccent) private var accent
    let title:String
    let selection:String
    let onSelect:(String)->Void
    var body:some View{
        VStack(spacing:14){
            AccountHeader(title:title,left:.close,leftLabel:"Fechar",action:{dismiss()}){EmptyView()}.padding(.top,16)
            AccountCard(sheet:true){
                ForEach(["Todos","Meus contatos","Ninguém"],id:\.self){choice in
                    Button{onSelect(choice);dismiss()}label:{
                        HStack{
                            Text(choice).font(.body).foregroundStyle(pixelInk)
                            Spacer(minLength:8)
                            if selection==choice{Image(systemName:"checkmark").font(.body.weight(.semibold)).foregroundStyle(accent)}
                        }.padding(.horizontal,20).frame(minHeight:51).contentShape(Rectangle())
                    }.buttonStyle(.plain)
                    if choice != "Ninguém"{AccountDivider()}
                }
            }.padding(.horizontal,16)
            AccountNote(text:"A seleção é local. O Pixel ainda não compartilha seu perfil com outras contas.")
            Spacer(minLength:0)
        }.background(accountSheetBackground).presentationDetents([.medium,.large]).pixelBottomSheetLayout([.medium,.large]).presentationCornerRadius(38)
    }
}

// Real photo options. Only a selected, resized JPEG becomes part of this
// local profile; no other library images are copied.
struct ProfilePhotoOptions:View{
    @EnvironmentObject private var model:PixelStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.pixelAccent) private var accent
    @AppStorage("pixel.demo.avatar") private var avatarIndex=0
    @State private var gallery=false
    @State private var camera=false
    @State private var picked=false
    @State private var remove=false
    var body:some View{
        VStack(spacing:15){
            AccountHeader(title:"Foto do perfil",left:.close,leftLabel:"Fechar",action:{dismiss()}){EmptyView()}.padding(.top,14)
            Avatar(initials:pixelProfileInitials(model.profile.name),color:avatarIndex%5,size:92,photoJPEG:model.profile.photoJPEG)
                .padding(.top,4)
            HStack(spacing:10){
                photoOption("Câmera",icon:"camera"){camera=true}
                photoOption("Fotos",icon:"photo.on.rectangle"){gallery=true}
                if model.profile.photoJPEG != nil{
                    photoOption("Remover",icon:"trash",destructive:true){remove=true}
                }
            }.padding(.horizontal,18).padding(.top,4)
            Spacer(minLength:0)
        }.frame(maxWidth:.infinity,maxHeight:.infinity).background(accountSheetBackground)
            .presentationDetents([.medium]).pixelBottomSheetLayout([.medium]).presentationCornerRadius(38)
            .sheet(isPresented:$gallery,onDismiss:{if picked{dismiss()}}){
                GroupPhotoLibrary(title:"Foto do perfil"){data in save(data)}
            }
            .fullScreenCover(isPresented:$camera,onDismiss:{if picked{dismiss()}}){
                PixelCameraCapture(onPhoto:{data in save(data)})
            }
            .confirmationDialog("Remover foto do perfil?",isPresented:$remove,titleVisibility:.visible){
                Button("Remover foto",role:.destructive){model.profile.photoJPEG=nil;dismiss()}
                Button("Cancelar",role:.cancel){}
            }
    }
    private func save(_ data:Data){
        guard let image=UIImage(data:data) else{return}
        let size=CGSize(width:512,height:512)
        guard image.size.width>0,image.size.height>0 else{return}
        let format=UIGraphicsImageRendererFormat();format.scale=1;format.opaque=true
        let rendered=UIGraphicsImageRenderer(size:size,format:format).image{ctx in
            ctx.cgContext.setFillColor(UIColor.black.cgColor);ctx.cgContext.fill(CGRect(origin:.zero,size:size))
            let scale=max(size.width/image.size.width,size.height/image.size.height)
            let fitted=CGSize(width:image.size.width*scale,height:image.size.height*scale)
            image.draw(in:CGRect(x:(size.width-fitted.width)*0.5,y:(size.height-fitted.height)*0.5,width:fitted.width,height:fitted.height))
        }
        guard let jpeg=rendered.jpegData(compressionQuality:0.85) else{return}
        model.profile.photoJPEG=jpeg;picked=true
    }
    private func photoOption(_ title:String,icon:String,destructive:Bool=false,action:@escaping()->Void)->some View{
        Button(action:action){
            VStack(spacing:7){
                PixelControlGlyph(name:icon,size:24,color:destructive ? .red:accent)
                    .frame(width:48,height:48).background(pixelSurface(0.17),in:Circle())
                Text(title).font(.system(size:14)).foregroundStyle(destructive ? .red:pixelInk).lineLimit(1)
            }.frame(maxWidth:.infinity,minHeight:72).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
}

struct ProfilePhoneChangeSheet:View{
    @EnvironmentObject private var model:PixelStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.pixelAccent) private var accent
    @State private var next=false
    @State private var ddi="+55"
    @State private var phone=""
    @FocusState private var focus:Bool
    private var digits:String{phone.filter{("0123456789").contains($0)}}
    private var prefix:String{ddi.filter{("0123456789").contains($0)}}
    private var valid:Bool{(1...4).contains(prefix.count) && digits.count>=7 && (prefix.count+digits.count)<=15}
    var body:some View{
        VStack(spacing:0){
            AccountHeader(title:"Mudar número",left:next ? .back:.close,leftLabel:next ? "Voltar":"Cancelar",action:{
                if next{focus=false;next=false}else{dismiss()}
            }){
                ProfileEditorSavePill(enabled:!next || valid,action:{
                    if next{guard valid else{return};model.profile.phone="+"+prefix+" "+digits;dismiss()}
                    else{next=true;focus=true}
                },title:next ? "Salvar":"Avançar")
            }.padding(.top,16)
            ScrollView{
                if next{numberForm}
                else{intro}
            }.scrollIndicators(.hidden).scrollDismissesKeyboard(.interactively)
        }.frame(maxWidth:.infinity,maxHeight:.infinity)
            .background(accountSheetBackground)
            .presentationDetents([.large]).presentationCornerRadius(38).presentationDragIndicator(.hidden)
    }
    private var intro:some View{
        VStack(spacing:24){
            ProfileSIMIllustration().frame(width:198,height:156).padding(.top,46)
            Text("Mudar seu número de telefone").font(.system(size:23,weight:.semibold))
                .multilineTextAlignment(.center)
            VStack(alignment:.leading,spacing:16){
                Text("Ao avançar, você poderá atualizar o número de telefone exibido no seu perfil do Pixel.")
                Text("O número é salvo apenas neste dispositivo. Esta versão não envia SMS, não verifica números e não transfere contas, mensagens, grupos ou configurações para outra linha.")
                Text("Você poderá confirmar a alteração antes de salvar.")
            }.font(.system(size:17)).foregroundStyle(pixelMuted)
                .frame(maxWidth:.infinity,alignment:.leading)
        }.padding(.horizontal,30).padding(.bottom,32)
    }
    private var numberForm:some View{
        VStack(alignment:.leading,spacing:14){
            if let old=model.profile.phone{
                Text("Número atual").font(.subheadline).foregroundStyle(pixelMuted).padding(.horizontal,16)
                AccountCard(sheet:true){
                    Text(old).padding(.horizontal,20).frame(maxWidth:.infinity,minHeight:51,alignment:.leading)
                }
            }
            Text("Novo número").font(.subheadline).foregroundStyle(pixelMuted).padding(.horizontal,16)
            AccountCard(sheet:true){
                HStack(spacing:12){
                    TextField("+55",text:$ddi).keyboardType(.phonePad).font(.body).frame(width:65).accessibilityLabel("Código do país")
                    Rectangle().fill(pixelDivider).frame(width:1,height:30)
                    TextField("Número de telefone",text:$phone).keyboardType(.phonePad).focused($focus)
                        .textContentType(.telephoneNumber)
                }.padding(.horizontal,18).frame(minHeight:51)
            }
            AccountNote(text:"Digite o código do país e o número. Ao tocar em Salvar, somente o perfil local será atualizado. Este número não será verificado nem comunicado a contatos.")
        }.padding(.horizontal,16).padding(.top,32)
    }
}
private struct ProfileSIMIllustration:View{
    var body:some View{
        ZStack{
            ProfileSIMCard(tint:Color(red:0.63,green:0.78,blue:0.69))
                .frame(width:84,height:121).rotationEffect(.degrees(-16)).offset(x:-41,y:9)
            ProfileSIMCard(tint:Color(red:0.14,green:0.72,blue:0.40))
                .frame(width:84,height:121).rotationEffect(.degrees(13)).offset(x:42,y:-9)
            Image(systemName:"arrow.left.arrow.right")
                .font(.system(size:26,weight:.semibold)).foregroundStyle(pixelInk)
                .frame(width:49,height:49).background(pixelSurface(0.18),in:Circle())
                .overlay{Circle().strokeBorder(pixelInk.opacity(0.15),lineWidth:1)}
        }.accessibilityHidden(true)
    }
}
private struct ProfileSIMCard:View{
    let tint:Color
    var body:some View{
        GeometryReader{geo in
            let w=geo.size.width,h=geo.size.height
            let shape=Path{p in
                p.move(to:CGPoint(x:8,y:0));p.addLine(to:CGPoint(x:w*0.67,y:0));p.addLine(to:CGPoint(x:w,y:h*0.22));p.addLine(to:CGPoint(x:w,y:h-8));p.addQuadCurve(to:CGPoint(x:w-8,y:h),control:CGPoint(x:w,y:h));p.addLine(to:CGPoint(x:8,y:h));p.addQuadCurve(to:CGPoint(x:0,y:h-8),control:CGPoint(x:0,y:h));p.addLine(to:CGPoint(x:0,y:8));p.addQuadCurve(to:CGPoint(x:8,y:0),control:CGPoint.zero);p.closeSubpath()
            }
            shape.fill(tint)
            shape.strokeBorderFallback()
            VStack(spacing:0){
                Spacer(minLength:0)
                RoundedRectangle(cornerRadius:8).fill(Color(white:0.94)).frame(width:48,height:58)
                    .overlay{
                        VStack(spacing:0){
                            ForEach(0..<3){idx in
                                HStack(spacing:0){ForEach(0..<2){_ in Rectangle().stroke(Color(white:0.40),lineWidth:0.8)}}
                                    .frame(height:18)
                            }
                        }.clipShape(RoundedRectangle(cornerRadius:7)).padding(2)
                    }
                Spacer(minLength:12)
            }.frame(width:w,height:h)
        }
    }
}
private extension Path{
    func strokeBorderFallback()->some View{stroke(Color.black.opacity(0.25),lineWidth:1)}
}

private enum ProfileSocial:String,CaseIterable,Identifiable{
    case instagram="Instagram",facebook="Facebook"
    var id:String{rawValue}
    var domain:String{self == .instagram ? "instagram.com":"facebook.com"}
    func accepts(_ raw:String)->Bool{
        guard let host=URLComponents(string:raw)?.host?.lowercased() else{return false}
        return host==domain || host.hasSuffix("."+domain)
    }
}

struct ProfileLinksView:View{
    @EnvironmentObject private var model:PixelStore
    @Environment(\.pixelAccent) private var accent
    @AppStorage("pixel.profile.links.audience") private var audience="Todos"
    @State private var editing:ProfileSocial?
    @State private var privacy=false
    private var links:[String]{model.profile.links ?? []}
    var body:some View{
        AccountPage("Links",keepTab:true,right:{EmptyView()}){
            VStack(spacing:30){
                Text("Adicione links das suas redes sociais para que outras pessoas conheçam você melhor.")
                    .font(.system(size:17)).foregroundStyle(pixelMuted).multilineTextAlignment(.center)
                    .fixedSize(horizontal:false,vertical:true).padding(.horizontal,16).padding(.top,25)
                AccountCard{
                    ForEach(ProfileSocial.allCases){social in
                        Button{editing=social}label:{linkRow(social)}.buttonStyle(.plain)
                        if social != ProfileSocial.allCases.last{AccountDivider(leading:64)}
                    }
                }
                Button{privacy=true}label:{
                    Text("Configurações de privacidade").font(.system(size:15,weight:.medium))
                        .foregroundStyle(accent)
                        .frame(maxWidth:.infinity,minHeight:44)
                }.buttonStyle(.plain)
            }
        }
        .sheet(item:$editing){social in
            ProfileSocialEditor(social:social,existing:links.first(where:{social.accepts($0)})){value in
                var all=(model.profile.links ?? []).filter{!social.accepts($0)}
                if let value{all.append(value)}
                model.profile.links=all
            }
        }
        .pixelBottomSheet(isPresented:$privacy){
            ProfileAudienceSheet(title:"Privacidade dos links",selection:audience){audience=$0}
        }
    }
    private func linkRow(_ social:ProfileSocial)->some View{
        let current=links.first(where:{social.accepts($0)})
        return HStack(spacing:14){
            ProfileSocialIcon(social:social).frame(width:32,height:32)
            VStack(alignment:.leading,spacing:4){
                Text(social.rawValue).font(.body).foregroundStyle(pixelInk)
                if let current{
                    Text(current).font(.footnote).foregroundStyle(pixelMuted).lineLimit(1).truncationMode(.middle)
                }
            }
            Spacer(minLength:6)
            Image(systemName:current == nil ? "plus.circle.fill":"pencil").font(.system(size:23)).foregroundStyle(accent)
        }.padding(.horizontal,20).padding(.vertical,10).frame(minHeight:58).contentShape(Rectangle())
            .accessibilityLabel(current == nil ? "Adicionar \(social.rawValue)":"Editar \(social.rawValue)")
    }
}
private struct ProfileSocialEditor:View{
    @Environment(\.dismiss) private var dismiss
    let social:ProfileSocial
    let existing:String?
    let onSave:(String?)->Void
    @State private var draft=""
    @State private var remove=false
    @FocusState private var focused:Bool
    private var normalized:String?{
        let value=draft.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !value.isEmpty else{return nil}
        let withScheme=value.contains("://") ? value:"https://"+value
        guard let components=URLComponents(string:withScheme),["https","http"].contains(components.scheme?.lowercased() ?? ""),components.user==nil,components.password==nil,
              social.accepts(withScheme),let url=components.url else{return nil}
        return url.absoluteString
    }
    var body:some View{
        VStack(spacing:0){
            AccountHeader(title:social.rawValue,left:.close,leftLabel:"Cancelar",action:{dismiss()}){
                ProfileEditorSavePill(enabled:normalized != nil && normalized != existing,action:{if let normalized{onSave(normalized);dismiss()}})
            }.padding(.top,16)
            TextField(social.domain+"/seuperfil",text:$draft)
                .font(.system(size:17)).textInputAutocapitalization(.never).autocorrectionDisabled().textContentType(.URL).keyboardType(.URL).focused($focused)
                .padding(.horizontal,18).frame(height:52).background(accountSheetCard,in:Capsule())
                .padding(.horizontal,16).padding(.top,23)
            AccountNote(text:draft.isEmpty || normalized != nil ? "Adicione o link do seu perfil. O link fica salvo localmente no Pixel, sem conexão com a rede social.":"Insira um endereço válido de "+social.domain+".")
                .padding(.top,8).padding(.horizontal,12)
            if existing != nil{
                Button{remove=true}label:{
                    Text("Remover link").foregroundStyle(.red).frame(maxWidth:.infinity,minHeight:51)
                        .background(accountSheetCard,in:RoundedRectangle(cornerRadius:25))
                }.buttonStyle(.plain).padding(16)
            }
            Spacer(minLength:0)
        }.frame(maxWidth:.infinity,maxHeight:.infinity)
            .background(accountSheetBackground).presentationDetents([.large]).presentationCornerRadius(38).presentationDragIndicator(.hidden)
            .onAppear{draft=existing ?? "";focused=true}
            .confirmationDialog("Remover link?",isPresented:$remove,titleVisibility:.visible){
                Button("Remover",role:.destructive){onSave(nil);dismiss()}
                Button("Cancelar",role:.cancel){}
            }
    }
}
private struct ProfileSocialIcon:View{
    let social:ProfileSocial
    var body:some View{
        ZStack{
            if social == .instagram{
                RoundedRectangle(cornerRadius:8).fill(LinearGradient(colors:[.purple,.pink,.orange,.yellow],startPoint:.topTrailing,endPoint:.bottomLeading))
                RoundedRectangle(cornerRadius:6).strokeBorder(Color.white,lineWidth:2).padding(5)
                Circle().strokeBorder(Color.white,lineWidth:2).padding(10)
                Circle().fill(Color.white).frame(width:3.5,height:3.5).offset(x:7,y:-7)
            }else{
                Circle().fill(Color(red:0.09,green:0.47,blue:0.95))
                Text("f").font(.system(size:29,weight:.bold)).foregroundStyle(pixelInk).offset(y:3)
            }
        }.accessibilityHidden(true)
    }
}

