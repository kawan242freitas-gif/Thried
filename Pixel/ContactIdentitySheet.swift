import SwiftUI

// The details card is a separate native modal, not the contact editor.
struct ContactIdentitySheet:View{
    @EnvironmentObject private var model:PixelStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.pixelAccent) private var accent
    let id:UUID
    let onConversation:()->Void
    let onCall:(PixelCallKind)->Void
    var preview:Conversation?=nil
    var previewNote:String?=nil
    @State private var edit=false
    @State private var addGroup=false
    private let cardColor=accountSheetCard
    private var contact:Conversation?{model.chat(id) ?? preview}
    private var title:String{contact?.title ?? "Contato"}
    private var canAdd:Bool{model.chat(id)?.isPerson == true && contact?.blocked != true && contact?.isUnknownSender != true}

    var body:some View{
        VStack(spacing:0){
            HStack{
                if model.chat(id) != nil {
                    Button{edit=true}label:{
                        Text("Editar").font(.system(size:17,weight:.semibold)).padding(.horizontal,17)
                            .frame(height:44).pixelGlass(Capsule(),interactive:true)
                    }.buttonStyle(.plain)
                }
                Spacer()
                PixelRoundButton(icon:"xmark",glyph:25,label:"Fechar dados do contato"){dismiss()}
            }.padding(.horizontal,16).padding(.top,16)
            ScrollView{
                VStack(spacing:0){
                    Avatar(initials:contact?.initials ?? "?",color:contact?.color ?? 0,size:120)
                        .padding(.top,42)
                    Text(title).font(.system(size:28,weight:.bold)).multilineTextAlignment(.center)
                        .padding(.horizontal,12).padding(.top,12).padding(.bottom,32)
                    ViewThatFits(in:.horizontal){
                        HStack(spacing:12){numberLabel;Spacer(minLength:0);actions}
                        VStack(alignment:.leading,spacing:12){numberLabel;actions.frame(maxWidth:.infinity,alignment:.trailing)}
                    }.padding(.horizontal,20).padding(.vertical,10)
                        .frame(maxWidth:.infinity,alignment:.leading)
                        .background(cardColor,in:RoundedRectangle(cornerRadius:25))
                    if let previewNote {
                        AccountNote(text:previewNote,centered:true).padding(.top,8)
                    }
                    if canAdd{
                        Button{addGroup=true}label:{
                            Text("Adicionar ao grupo").font(.system(size:17)).foregroundStyle(accent)
                                .frame(maxWidth:.infinity,alignment:.leading).padding(.horizontal,20)
                                .frame(minHeight:44).background(cardColor,in:Capsule())
                        }.buttonStyle(.plain).padding(.top,17)
                    }
                }.padding(.horizontal,16).padding(.bottom,30)
            }.scrollIndicators(.hidden)
        }.frame(maxWidth:.infinity,maxHeight:.infinity)
            .background(accountSheetBackground.ignoresSafeArea())
            .presentationDetents([.large]).presentationDragIndicator(.hidden).presentationCornerRadius(38)
            .sheet(isPresented:$edit){EditContactSheet(id:id)}
            .sheet(isPresented:$addGroup){ContactGroupPicker(contactID:id)}
            .onChange(of:contact == nil){_,missing in if missing{dismiss()}}
    }
    private var numberLabel:some View{
        VStack(alignment:.leading,spacing:4){
            Text("celular").font(.system(size:13)).foregroundStyle(pixelMuted)
            Text(contact?.phone?.isEmpty==false ? (contact?.phone ?? "") : "Não informado")
                .font(.system(size:17)).foregroundStyle(contact?.phone?.isEmpty==false ? accent:pixelMuted)
                .lineLimit(1).minimumScaleFactor(0.72).layoutPriority(1)
        }.fixedSize(horizontal:true,vertical:false)
    }
    private var actions:some View{
        HStack(spacing:5){
            action("message.fill","Conversar",perform:onConversation)
            action("video.fill","Vídeo"){onCall(.video)}
            action("phone.fill","Ligar"){onCall(.voice)}
        }
    }
    private func action(_ symbol:String,_ title:String,perform:@escaping()->Void)->some View{
        Button(action:perform){
            Image(systemName:symbol).font(.system(size:19,weight:.medium)).foregroundStyle(accent)
                .frame(width:36,height:36).background(pixelSurface(0.22),in:Circle())
                .frame(width:44,height:44).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel(title)
    }
}

// Mutations are made only after the owner chooses and confirms a local group.
// The same 1499-other-member cap as the existing group membership picker is used.
struct ContactGroupPicker:View{
    @EnvironmentObject private var model:PixelStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.pixelAccent) private var accent
    let contactID:UUID
    @State private var query=""
    @State private var selected:Conversation?
    @State private var showError=false
    private var contact:Conversation?{model.chat(contactID)}
    private func eligible(_ group:Conversation)->Bool{
        guard let contact,contact.isPerson,!contact.isUnknownSender,contact.blocked != true,
              group.group,!group.isBroadcast,group.groupPreferences?.leftGroup != true,
              group.groupPreferences?.announcement != true else{return false}
        let p=group.groupPreferences ?? DemoGroupPreferences()
        let count=max(Set(p.members).count,max(0,(p.communityMemberCount ?? 1)-1))
        return !p.members.contains(contactID) && count<1499
    }
    private var groups:[Conversation]{
        model.conversations.filter{eligible($0) && (query.isEmpty || $0.title.localizedCaseInsensitiveContains(query))}
    }
    var body:some View{
        VStack(spacing:14){
            AccountHeader(title:"Adicionar ao grupo",left:.close,action:{dismiss()}){EmptyView()}
            PixelSearchField(text:$query,placeholder:"Pesquisar grupo").padding(.horizontal,16)
            if groups.isEmpty{
                ContentUnavailableView("Nenhum grupo disponível",systemImage:"person.2",description:Text("Nenhum grupo local elegível para adicionar este contato."))
            }else{
                ScrollView{
                    AccountCard(sheet:true){
                        ForEach(groups){group in
                            Button{selected=group}label:{
                                HStack(spacing:12){
                                    Avatar(initials:group.initials,color:group.color,size:42,photoJPEG:group.groupPreferences?.photoJPEG)
                                    Text(group.title).font(.system(size:17));Spacer()
                                    Image(systemName:"chevron.right").font(.system(size:14)).foregroundStyle(pixelMuted)
                                }.padding(.horizontal,16).frame(minHeight:60).contentShape(Rectangle())
                            }.buttonStyle(.plain)
                            if groups.last?.id != group.id{AccountDivider(leading:70)}
                        }
                    }.padding(.horizontal,16)
                }.scrollIndicators(.hidden)
            }
            Spacer(minLength:0)
        }.padding(.top,16).background(accountSheetBackground.ignoresSafeArea())
            .presentationDetents([.large]).presentationDragIndicator(.hidden).presentationCornerRadius(38)
            .confirmationDialog("Adicionar "+(contact?.title ?? "contato")+" ao grupo "+(selected?.title ?? "")+"?",isPresented:Binding(get:{selected != nil},set:{if !$0{selected=nil}}),titleVisibility:.visible){
                Button("Adicionar"){if let group=selected{add(group.id)};selected=nil}
                Button("Cancelar",role:.cancel){selected=nil}
            }message:{Text("A alteração será feita apenas no grupo local do Pixel.")}
            .alert("Grupo indisponível",isPresented:$showError){Button("OK"){}}message:{Text("Não foi possível adicionar esse contato ao grupo.")}
    }
    private func add(_ id:UUID){
        guard let group=model.chat(id),eligible(group) else{showError=true;return}
        var p=group.groupPreferences ?? DemoGroupPreferences()
        p.members.append(contactID)
        if let count=p.communityMemberCount{p.communityMemberCount=max(count+1,Set(p.members).count+1)}
        else if p.membersKnown != false{p.membersKnown=true}
        model.setGroupPreferences(id,p)
        dismiss()
    }
}
