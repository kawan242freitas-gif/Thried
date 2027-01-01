import SwiftUI

private struct GroupSheetHeader:View{
    let title:String
    let close:()->Void
    var body:some View{
        ZStack{
            Text(title).font(.headline).multilineTextAlignment(.center).padding(.horizontal,52)
            HStack{Spacer();PixelRoundButton(icon:"xmark",glyph:26,label:"Fechar",action:close)}
        }.frame(minHeight:48).padding(.horizontal,16).padding(.top,16)
    }
}

struct GroupEncryptionInfoSheet:View{
    @Environment(\.dismiss) private var dismiss
    @Environment(\.pixelAccent) private var accent
    @State private var help=false
    var body:some View{
        VStack(spacing:0){
            GroupSheetHeader(title:"",close:{dismiss()})
            ScrollView{
                VStack(spacing:20){
                    ZStack{
                        RoundedRectangle(cornerRadius:18).fill(accent).frame(width:113,height:105).rotationEffect(.degrees(-5))
                        RoundedRectangle(cornerRadius:12).fill(Color(red:0.9,green:1,blue:0.85)).frame(width:78,height:94).offset(x:-24,y:-12)
                        RoundedRectangle(cornerRadius:11).fill(accent).overlay{RoundedRectangle(cornerRadius:11).strokeBorder(.black,lineWidth:1.8);AccountGlyph(icon:.lock,color:.black,size:38)}.frame(width:68,height:92).offset(x:15)
                        Circle().fill(Color(red:0.9,green:1,blue:0.85)).overlay{Circle().strokeBorder(.black,lineWidth:1.8);Image(systemName:"photo").font(.system(size:29)).foregroundStyle(.black)}.frame(width:68,height:68).offset(x:-42,y:25)
                    }.frame(height:130).accessibilityHidden(true)
                    Text("Privacidade das suas conversas").font(.system(size:28,weight:.bold)).multilineTextAlignment(.center)
                    Text("A criptografia de ponta a ponta ainda não está configurada nesta versão local do Pixel. Não há troca de mensagens ou ligações com outros dispositivos. Quando implementada, deverá proteger:").font(.body).multilineTextAlignment(.center)
                    VStack(alignment:.leading,spacing:20){
                        info("bubble.left.and.bubble.right","Mensagens de texto e de voz")
                        info("phone","Ligações de voz e de vídeo")
                        info("paperclip","Fotos, vídeos e documentos")
                        info("location","Compartilhamento de localização")
                        info("circle.dotted.circle","Atualizações de status")
                    }
                    Button("Saiba mais"){help=true}.foregroundStyle(accent).font(.body.weight(.semibold))
                }.padding(.horizontal,22).padding(.bottom,28)
            }.scrollIndicators(.hidden)
        }.background(accountSheetBackground).presentationDetents([.large]).presentationCornerRadius(38).presentationDragIndicator(.hidden)
        .alert("Privacidade",isPresented:$help){Button("OK",role:.cancel){}}message:{Text("A autenticação para conversas trancadas protege o acesso local à interface. Não é criptografia de ponta a ponta.")}
    }
    private func info(_ icon:String,_ title:String)->some View{HStack(spacing:20){Image(systemName:icon).font(.system(size:24)).frame(width:26);Text(title).font(.body);Spacer(minLength:0)}}
}
struct GroupExportSheet:View{
    let id:UUID
    @EnvironmentObject private var model:PixelStore
    @Environment(\.dismiss) private var dismiss
    @State private var selectedMedia=false
    @State private var selection=Set<UUID>()
    private var chat:Conversation?{model.chat(id)}
    private var media:[Message]{(chat?.messages ?? []).filter{["photo","image","video","gif","sticker","document","file","voice","audio"].contains($0.kind ?? "")}}
    private func exportText(include:Set<UUID>)->String{
        let lines=(chat?.messages ?? []).compactMap{m->String? in
            if media.contains(where:{$0.id==m.id}) && !include.contains(m.id){return nil}
            return "\(m.date.formatted(date:.numeric,time:.shortened)) - \(m.mine ? "Você":"Grupo"): \(chatMessageSnippet(m))"
        }
        return "Pixel — exportação local de texto e metadados. Não inclui arquivos de mídia.\n"+lines.joined(separator:"\n")
    }
    var body:some View{
        VStack(spacing:12){
            GroupSheetHeader(title:"Exportar conversa",close:{dismiss()})
            AccountCard(sheet:true){Text("Anexar mídia criará um arquivo maior. Nesta prévia, somente texto e metadados locais estão disponíveis.").font(.footnote).foregroundStyle(pixelMuted).multilineTextAlignment(.center).padding(16)}
                .padding(.horizontal,16)
            if chat?.groupPreferences?.restricted==true{Text("Exportação desativada para conversas restritas.").foregroundStyle(pixelMuted).padding()}
            else{AccountCard(sheet:true){
                ShareLink(item:exportText(include:Set(media.map(\.id)))){AccountRow(title:"Com todas as mídias",icon:.document,arrow:false)}.buttonStyle(.plain)
                AccountDivider(leading:60)
                Button{selectedMedia=true}label:{AccountRow(title:"Com mídia selecionada…",icon:.document,arrow:false)}.buttonStyle(.plain)
                AccountDivider(leading:60)
                ShareLink(item:exportText(include:[])){AccountRow(title:"Sem mídia",icon:.document,arrow:false)}.buttonStyle(.plain)
            }.padding(.horizontal,16)}
            Spacer(minLength:10)
        }.background(accountSheetBackground).presentationDetents([.height(340),.large]).pixelBottomSheetLayout([.height(340),.large], grabber: false).presentationCornerRadius(38).presentationDragIndicator(.hidden)
        .sheet(isPresented:$selectedMedia){
            VStack(spacing:12){
                GroupSheetHeader(title:"Selecionar mídia",close:{selectedMedia=false})
                ScrollView{AccountCard(sheet:true){ForEach(media){m in Button{if selection.contains(m.id){selection.remove(m.id)}else{selection.insert(m.id)}}label:{AccountChoiceRow(title:chatMessageSnippet(m),selected:selection.contains(m.id))}.buttonStyle(.plain);AccountDivider()}}.padding(16)}.scrollIndicators(.hidden)
                if chat?.groupPreferences?.restricted != true{ShareLink(item:exportText(include:selection)){Text("Exportar texto e metadados").font(.headline).foregroundStyle(pixelInk).frame(maxWidth:.infinity,minHeight:44).pixelGlass(Capsule())}.padding(16)}
            }.background(accountSheetBackground).presentationDetents([.large]).presentationCornerRadius(38)
        }
    }
}
struct GroupClearSheet:View{
    let id:UUID
    let onStorage:()->Void
    let onClear:()->Void
    @EnvironmentObject private var model:PixelStore
    @Environment(\.dismiss) private var dismiss
    var body:some View{
        let bytes=(model.chat(id)?.messages ?? []).reduce(0){$0+((try? JSONEncoder().encode($1).count) ?? 0)}
        let size=ByteCountFormatter.string(fromByteCount:Int64(bytes),countStyle:.file)
        VStack(spacing:18){
            GroupSheetHeader(title:"Limpar conversa",close:{dismiss()})
            AccountCard(sheet:true){
                Button(action:onStorage){AccountRow(title:"Limpar arquivos de mídia",icon:.folder,value:size)}.buttonStyle(.plain)
                AccountDivider(leading:60)
                Button(action:onClear){AccountRow(title:"Limpar todas as mensagens",icon:.trash,value:size,arrow:false,color:.red)}.buttonStyle(.plain)
            }.padding(.horizontal,16)
            Spacer(minLength:10)
        }.background(accountSheetBackground).presentationDetents([.height(220),.medium]).pixelBottomSheetLayout([.height(220),.medium], grabber: false).presentationCornerRadius(38).presentationDragIndicator(.hidden)
    }
}
struct GroupLeaveSheet:View{
    let id:UUID
    @EnvironmentObject private var model:PixelStore
    @Environment(\.dismiss) private var dismiss
    @State private var report=false
    @State private var confirmDelete=false
    private func leave(delete:Bool){
        if report{recordLocalGroupReport(id)}
        if delete{model.deleteConversation(id)}
        else if let chat=model.chat(id){var prefs=chat.groupPreferences ?? DemoGroupPreferences();prefs.leftGroup=true;if report{prefs.groupReportedAt=Date()};model.setGroupPreferences(id,prefs)}
        dismiss()
    }
    var body:some View{
        VStack(spacing:14){
            GroupSheetHeader(title:"Deseja sair do grupo?",close:{dismiss()})
            ScrollView{
                VStack(spacing:12){
                    AccountCard(sheet:true){Text("Você está saindo do grupo “\(model.chat(id)?.title ?? "Grupo")”.\n\nNesta versão, nenhuma notificação será enviada a outros participantes.").frame(maxWidth:.infinity,alignment:.leading).padding(16)}
                    AccountCard(sheet:true){Toggle(isOn:$report){VStack(alignment:.leading,spacing:7){Text("Denunciar grupo");Text("Registra a denúncia apenas neste aparelho. Nenhuma mensagem será encaminhada a terceiros.").font(.footnote).foregroundStyle(pixelMuted)}}.padding(16)}
                    AccountCard(sheet:true){
                        Button{leave(delete:false)}label:{AccountRow(title:"Sair do grupo",icon:.exit,arrow:false)}.buttonStyle(.plain)
                        AccountDivider(leading:60)
                        Button{confirmDelete=true}label:{AccountRow(title:"Sair e apagar para mim",icon:.trash,arrow:false,color:.red)}.buttonStyle(.plain)
                    }
                }.padding(.horizontal,16).padding(.bottom,20)
            }.scrollIndicators(.hidden)
        }.background(accountSheetBackground).presentationDetents([.height(500),.large]).pixelBottomSheetLayout([.height(500),.large], grabber: false).presentationCornerRadius(38).presentationDragIndicator(.hidden)
        .confirmationDialog("Sair e apagar a conversa neste dispositivo?",isPresented:$confirmDelete,titleVisibility:.visible){Button("Sair e apagar",role:.destructive){leave(delete:true)};Button("Cancelar",role:.cancel){}}
    }
}
struct GroupReportSheet:View{
    let id:UUID
    @EnvironmentObject private var model:PixelStore
    @Environment(\.dismiss) private var dismiss
    @State private var confirm=false
    @State private var complete=false
    var body:some View{
        VStack(spacing:14){
            GroupSheetHeader(title:"Deseja denunciar “\(model.chat(id)?.title ?? "Grupo")”?",close:{dismiss()})
            AccountCard(sheet:true){VStack(alignment:.leading,spacing:12){Text("A denúncia será registrada apenas neste aparelho. Nenhuma mensagem será enviada a um servidor ou a outro participante.");Text("Se você denunciar e sair, a conversa será apagada somente deste dispositivo.").foregroundStyle(pixelMuted)}.font(.subheadline).padding(16)}.padding(.horizontal,16)
            AccountCard(sheet:true){
                Button{confirm=true}label:{AccountRow(title:"Denunciar e sair",icon:.exit,arrow:false,color:.red)}.buttonStyle(.plain)
                AccountDivider(leading:60)
                Button{
                    if let chat=model.chat(id){var prefs=chat.groupPreferences ?? DemoGroupPreferences();prefs.groupReportedAt=Date();model.setGroupPreferences(id,prefs)}
                    recordLocalGroupReport(id);complete=true
                }label:{AccountRow(title:"Denunciar",icon:.help,arrow:false,color:.red)}.buttonStyle(.plain)
            }.padding(.horizontal,16)
            Spacer(minLength:10)
        }.background(accountSheetBackground).presentationDetents([.height(380),.large]).pixelBottomSheetLayout([.height(380),.large], grabber: false).presentationCornerRadius(38).presentationDragIndicator(.hidden)
        .confirmationDialog("Denunciar e apagar a conversa local?",isPresented:$confirm,titleVisibility:.visible){Button("Denunciar e sair",role:.destructive){recordLocalGroupReport(id);model.deleteConversation(id);dismiss()};Button("Cancelar",role:.cancel){}}
        .alert("Denúncia registrada localmente",isPresented:$complete){Button("OK"){dismiss()}}message:{Text("Nenhum conteúdo foi compartilhado.")}
    }
}


// Retain only the local group identifier and timestamp, never message bodies.
private func recordLocalGroupReport(_ id:UUID){
    let defaults=UserDefaults.standard
    var reports=defaults.dictionary(forKey:"pixel.local.groupReports") as? [String:Double] ?? [:]
    reports[id.uuidString]=Date().timeIntervalSince1970
    defaults.set(reports,forKey:"pixel.local.groupReports")
}
