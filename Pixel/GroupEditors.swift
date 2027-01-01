import SwiftUI
import UIKit

// A plain local document with Markdown formatting. The real keyboard remains
// in control; the toolbar wraps the current text selection rather than adding
// unrelated characters to the end of the description.
struct GroupDescriptionEditor:View{
    let initial:String
    let onSave:(String)->Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.pixelAccent) private var accent
    @State private var text=""
    @State private var selection=NSRange(location:0,length:0)
    @State private var initialized=false
    private var changed:Bool{text != initial}
    var body:some View{
        VStack(spacing:0){
            AccountHeader(title:"Descrição do grupo",left:.close,leftLabel:"Fechar",action:{dismiss()}){
                Button{onSave(text);dismiss()}label:{Text("Salvar").font(.headline).foregroundStyle(changed ? .black:pixelMuted.opacity(0.7)).padding(.horizontal,16).frame(height:44).background(changed ? accent:pixelSurface(0.32),in:Capsule())}.buttonStyle(.plain).disabled(!changed)
            }.padding(.top,16).padding(.bottom,12)
            ScrollView{VStack(alignment:.leading,spacing:8){
            ZStack(alignment:.topLeading){
                RoundedRectangle(cornerRadius:28).fill(accountSheetCard)
                if text.isEmpty{Text("Adicionar descrição ao grupo").font(.body).foregroundStyle(pixelMuted).padding(.horizontal,20).padding(.top,16).allowsHitTesting(false)}
                GroupDescriptionTextView(text:$text,selection:$selection,accent:UIColor(accent)).padding(.horizontal,14).padding(.vertical,8)
            }.frame(height:140).padding(.horizontal,16)
            Text("A descrição será exibida aos membros e às pessoas convidadas para o grupo quando o serviço estiver conectado.").font(.footnote).foregroundStyle(pixelMuted).frame(maxWidth:.infinity,alignment:.leading ).padding(.horizontal,16).padding(.top,8)
            }.padding(.top,33)}.scrollIndicators(.hidden).scrollDismissesKeyboard(.interactively)
            Spacer(minLength:0)
            HStack(spacing:5){
                formatButton("bold","Negrito"){wrap("**","**")}
                formatButton("italic","Itálico"){wrap("*","*")}
                formatButton("list.bullet","Lista com marcadores"){prefix("- ")}
                formatButton("list.number","Lista numerada"){prefix("1. ")}
                formatButton("link","Link"){wrap("[","](https://)")}
                Spacer(minLength:0)
            }.padding(.horizontal,14).padding(.bottom,16)
        }.background(accountSheetBackground).presentationDetents([.large]).presentationCornerRadius(38).presentationDragIndicator(.hidden)
            .onAppear{if !initialized{initialized=true;text=initial;selection=NSRange(location:(initial as NSString).length,length:0)}}
    }
    private func formatButton(_ icon:String,_ label:String,action:@escaping()->Void)->some View{
        Button(action:action){Image(systemName:icon).font(.system(size:22,weight:.medium)).frame(width:44,height:44)}.buttonStyle(.plain).accessibilityLabel(label)
    }
    private func validRange(_ string:NSString)->NSRange{
        let start=min(selection.location,string.length)
        return NSRange(location:start,length:min(selection.length,string.length-start))
    }
    private func wrap(_ before:String,_ after:String){
        let original=text as NSString;let range=validRange(original)
        let selected=original.substring(with:range)
        text=original.replacingCharacters(in:range,with:before+selected+after)
        selection=NSRange(location:range.location+(before as NSString).length,length:(selected as NSString).length)
    }
    private func prefix(_ prefix:String){
        let original=text as NSString;let range=validRange(original);let line=original.lineRange(for:range)
        let part=original.substring(with:line)
        text=original.replacingCharacters(in:line,with:prefix+part)
        selection=NSRange(location:line.location+(prefix as NSString).length+range.length,length:0)
    }
}
private struct GroupDescriptionTextView:UIViewRepresentable{
    @Binding var text:String
    @Binding var selection:NSRange
    let accent:UIColor
    func makeCoordinator()->Coordinator{Coordinator(parent:self)}
    func makeUIView(context:Context)->UITextView{
        let view=UITextView();view.delegate=context.coordinator;view.backgroundColor = .clear
        view.font=UIFont.preferredFont(forTextStyle:.body);view.adjustsFontForContentSizeCategory=true;view.textColor = .white;view.tintColor=accent
        view.keyboardAppearance = .dark
        view.textContainerInset=UIEdgeInsets(top:8,left:0,bottom:8,right:0)
        view.textContainer.lineFragmentPadding=5
        view.accessibilityLabel="Descrição do grupo"
        DispatchQueue.main.asyncAfter(deadline:.now()+0.35){if view.window != nil{view.becomeFirstResponder()}}
        return view
    }
    func updateUIView(_ view:UITextView,context:Context){
        context.coordinator.parent=self
        if view.text != text{context.coordinator.updating=true;view.text=text
            if selection.location+selection.length <= (text as NSString).length{view.selectedRange=selection}
            context.coordinator.updating=false
        }
    }
    final class Coordinator:NSObject,UITextViewDelegate{
        var parent:GroupDescriptionTextView
        var updating=false
        init(parent:GroupDescriptionTextView){self.parent=parent}
        func textViewDidChange(_ textView:UITextView){guard !updating else{return};parent.text=textView.text;parent.selection=textView.selectedRange}
        func textViewDidChangeSelection(_ textView:UITextView){guard !updating else{return};parent.selection=textView.selectedRange}
    }
}

struct GroupMemberChangesView:View{
    let id:UUID
    @EnvironmentObject private var model:PixelStore
    @Environment(\.dismiss) private var dismiss
    var body:some View{
        VStack(spacing:0){
            AccountHeader(title:"Mudanças de membros",action:{dismiss()}){EmptyView()}.padding(.bottom,20)
            Text("Confira as mudanças de membros registradas nesta versão local, como pessoas removidas ou permissões alteradas.").font(.subheadline).foregroundStyle(pixelMuted).frame(maxWidth:.infinity,alignment:.leading).padding(.horizontal,20)
            let changes=model.chat(id)?.groupPreferences?.memberChanges ?? []
            if changes.isEmpty{Text("Nenhuma mudança de membros").font(.body).foregroundStyle(pixelMuted).frame(maxWidth:.infinity,maxHeight:.infinity)}
            else{ScrollView{AccountCard{ForEach(Array(changes.reversed().enumerated()),id:\.offset){index,change in if index>0{AccountDivider()};AccountRow(title:change,arrow:false)}}.padding(16)}.scrollIndicators(.hidden)}
        }.background(pixelBackground.ignoresSafeArea()).toolbar(.hidden,for:.navigationBar).toolbar(.hidden,for:.tabBar)
    }
}

struct GroupFavoritesView:View{
    let id:UUID
    let onOpen:(UUID)->Void
    @EnvironmentObject private var model:PixelStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.pixelAccent) private var accent
    var body:some View{
        VStack(spacing:0){
            AccountHeader(title:"Favoritas",action:{dismiss()}){EmptyView()}
            let starred=(model.chat(id)?.messages ?? []).filter{$0.starred==true}.reversed()
            if starred.isEmpty{
                VStack(spacing:24){
                    Circle().fill(accent).frame(width:66,height:66).overlay{Circle().strokeBorder(.black,lineWidth:1.4).padding(6);AccountGlyph(icon:.star,color:.black,size:34)}
                    VStack(spacing:10){
                        Text("Nenhuma mensagem favorita").font(.title2.bold())
                        Text("Toque e segure qualquer mensagem para marcá-la como favorita e encontrá-la facilmente mais tarde.").font(.body)
                    }.multilineTextAlignment(.center)
                }.padding(24).frame(maxWidth:.infinity,maxHeight:.infinity)
            }else{
                ScrollView{
                    LazyVStack(spacing:0){ForEach(Array(starred)){message in
                        Button{dismiss();DispatchQueue.main.asyncAfter(deadline:.now()+0.3){onOpen(message.id)}}label:{
                            VStack(alignment:.leading,spacing:6){Text(chatMessageSnippet(message)).font(.body);Text(message.date,style:.date).font(.caption).foregroundStyle(pixelMuted)}.frame(maxWidth:.infinity,alignment:.leading).padding(16)
                        }.buttonStyle(.plain).contextMenu{Button("Remover dos favoritos",systemImage:"star.slash"){model.toggleStar(message.id,in:id)}}
                        Divider().padding(.leading,16)
                    }}
                }.scrollIndicators(.hidden)
            }
        }.background(pixelBackground.ignoresSafeArea()).toolbar(.hidden,for:.navigationBar).toolbar(.hidden,for:.tabBar)
    }
}

struct GroupPermissionsView:View{
    let id:UUID
    @EnvironmentObject private var model:PixelStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.pixelAccent) private var accent
    @State private var option:String?
    @State private var permissionScrollOffset:CGFloat=0
    private let permissionHeaderControlHeight:CGFloat=51
    private let permissionHeaderLowerExtension:CGFloat=7
    private var prefs:DemoGroupPreferences{model.chat(id)?.groupPreferences ?? DemoGroupPreferences()}
    private var admins:[Conversation]{model.conversations.filter{prefs.adminIDs?.contains($0.id)==true && prefs.members.contains($0.id)}}
    var body:some View{
        GeometryReader{geo in
            let top=geo.safeAreaInsets.top
            let fullHeaderHeight=top+permissionHeaderControlHeight+permissionHeaderLowerExtension
            ZStack(alignment:.top){
                pixelBackground.ignoresSafeArea()
                ScrollView{
                    VStack(spacing:0){
                        Color.clear.frame(height:fullHeaderHeight)
                            .background{GeometryReader{g in
                                Color.clear.preference(key:PixelOffsetKey.self,value:-g.frame(in:.named("group-permissions-scroll")).minY)
                            }}
                        VStack(alignment:.leading,spacing:28){
                    VStack(alignment:.leading,spacing:9){AccountSectionLabel(title:"Como entrar no grupo");AccountCard{
                        permissionRow("Adicionar novos membros");AccountDivider()
                        permissionRow("Compartilhar convite para grupo");AccountDivider()
                        Button{option="Exigir aprovação dos admins"}label:{AccountRow(title:"Exigir aprovação dos admins",subtitle:prefs.approval ? "Ativado":"Desativado")}.buttonStyle(.plain)
                    }}
                    VStack(alignment:.leading,spacing:9){AccountSectionLabel(title:"Mensagens");AccountCard{
                        permissionRow("Enviar novas mensagens");AccountDivider();permissionRow("Enviar histórico de mensagens")
                    }}
                    AccountCard{
                        permissionRow("Editar configurações do grupo");AccountDivider()
                        Button{option="Admins do grupo"}label:{AccountRow(title:"Admins do grupo",subtitle:(["Você"]+admins.map(\.title)).joined(separator:", "))}.buttonStyle(.plain)
                    }
                        }.padding(16)
                    }
                }
                .coordinateSpace(name:"group-permissions-scroll")
                .modifier(PixelAccountScrollTracking(offset:$permissionScrollOffset))
                .scrollIndicators(.hidden)
                .scrollBounceBehavior(.always,axes:.vertical)
                VStack(spacing:0){
                    Color.clear.frame(height:top)
                    ZStack{
                        VStack(spacing:2){Text("Permissões do grupo").font(.headline);Text(model.chat(id)?.title ?? "Grupo").font(.caption).lineLimit(1)}.padding(.horizontal,65)
                        HStack{PixelRoundButton(icon:"chevron.left",label:"Voltar"){dismiss()};Spacer()}
                    }.padding(.horizontal,16).frame(height:permissionHeaderControlHeight)
                    Color.clear.frame(height:permissionHeaderLowerExtension)
                }
                .background{PixelScrollHeaderBackdrop(offset:permissionScrollOffset,base:pixelBackground)}
                .zIndex(1)
            }
            .ignoresSafeArea(.container,edges:.top)
        }
        .background(pixelBackground.ignoresSafeArea()).toolbar(.hidden,for:.navigationBar).toolbar(.hidden,for:.tabBar)
        .navigationDestination(isPresented:Binding(get:{option != nil},set:{if !$0{option=nil}})){if let option{detail(option).modifier(PixelGroupTabHidden())}}
    }
    private func permissionRow(_ title:String)->some View{Button{option=title}label:{AccountRow(title:title,value:value(title))}.buttonStyle(.plain)}
    private func value(_ title:String)->String{
        switch title{case "Adicionar novos membros":return prefs.add;case "Compartilhar convite para grupo":return prefs.share;case "Enviar novas mensagens":return prefs.message;case "Enviar histórico de mensagens":return prefs.historyPermission ?? "Todos";default:return prefs.edit}
    }
    private func change(_ change:(inout DemoGroupPreferences)->Void){var updated=prefs;change(&updated);model.setGroupPreferences(id,updated)}
    private func set(_ title:String,_ value:String){change{p in switch title{case "Adicionar novos membros":p.add=value;case "Compartilhar convite para grupo":p.share=value;case "Enviar novas mensagens":p.message=value;case "Enviar histórico de mensagens":p.historyPermission=value;default:p.edit=value}}}
    private func detail(_ title:String)->some View{
        AccountPage(title,headerBottomPadding:7,right:{EmptyView()}){
            VStack(alignment:.leading,spacing:12){
                    if title=="Exigir aprovação dos admins"{
                        AccountCard{AccountToggle(title:title,value:Binding(get:{prefs.approval},set:{value in change{$0.approval=value}}))}
                        AccountNote(text:"Preferência local. Nenhuma solicitação real de entrada será enviada.")
                    }else if title=="Admins do grupo"{
                        AccountCard{AccountRow(title:"Você",value:"Admin",arrow:false);ForEach(admins){member in AccountDivider();AccountRow(title:member.title,value:"Admin",arrow:false)}}
                    }else{
                        AccountSectionLabel(title:"Quem pode realizar esta ação")
                        AccountCard{ForEach(["Todos","Somente admins"],id:\.self){item in
                            Button{set(title,item)}label:{AccountChoiceRow(title:item,selected:value(title)==item)}.buttonStyle(.plain);if item=="Todos"{AccountDivider()}
                        }}
                    }
            }.padding(.vertical,16)
        }
    }
}
