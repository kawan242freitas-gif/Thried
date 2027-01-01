import SwiftUI
import UniformTypeIdentifiers
import UIKit

struct AccountStorageView:View {
    @Environment(\.pixelAccent) private var pixelGreen
    
    @EnvironmentObject private var model:PixelStore
    @State private var filter="Tudo"
    @State private var search=""
    @State private var searching=false
    private func size(_ c:Conversation)->Int{((try? JSONEncoder().encode(c).count) ?? 0)+c.messages.reduce(0){$0+($1.videoMedia?.bytes ?? 0)}}
    private var total:Int{
        let eligible=model.conversations.filter{$0.locked != true}
        let files=eligible.flatMap{$0.messages.compactMap(\.videoMedia)}
        let unique=Dictionary(grouping:files,by:\.id).values.compactMap(\.first)
        return eligible.reduce(0){$0+((try? JSONEncoder().encode($1).count) ?? 0)}+unique.reduce(0){$0+$1.bytes}
    }
    private var largeItems:[AccountStoredItem]{
        rows.flatMap{chat in chat.messages.compactMap{(message:Message)->AccountStoredItem? in
            guard let movie=message.videoMedia,movie.bytes>5_000_000 else{return nil}
            return AccountStoredItem(id:message.id,name:"Vídeo",bytes:movie.bytes,date:message.date,kind:"video",videoMedia:movie,chatID:chat.id)
        }}
    }
    private var available:Int64 { 60_920_000_000 }
    private var capacity:Int64 { 128_000_000_000 }
    private func format(_ n:Int64)->String{ByteCountFormatter.string(fromByteCount:n,countStyle:.file)}
    private var rows:[Conversation]{model.conversations.filter{$0.locked != true && (search.isEmpty || $0.title.localizedCaseInsensitiveContains(search))}.sorted{size($0)>size($1)}}
    var body:some View {AccountPage("Liberar espaço de armazenamento",keepTab:true,right:{EmptyView()}){
        AccountSectionLabel(title:"Armazenamento do dispositivo").padding(.top,28)
        AccountCard{VStack(alignment:.leading,spacing:10){Text("Dados locais do Pixel").font(.system(size:15)).foregroundStyle(pixelMuted);HStack(alignment:.firstTextBaseline){Text(format(Int64(total))).font(.system(size:32,weight:.medium));Spacer();Text(format(available)+" disponíveis").font(.system(size:14)).foregroundStyle(pixelMuted).multilineTextAlignment(.trailing)}
            GeometryReader{geo in let used=capacity>0 ? min(1,max(0,Double(capacity-available)/Double(capacity))):0;ZStack(alignment:.leading){Capsule().fill(pixelSurface(0.18));HStack(spacing:0){Rectangle().fill(pixelGreen).frame(width:min(3,geo.size.width));Rectangle().fill(Color(red:1,green:0.83,blue:0.50)).frame(width:max(0,geo.size.width*CGFloat(used)-3));Spacer(minLength:0)}.clipShape(Capsule());Capsule().strokeBorder(.white,lineWidth:1)}}.frame(height:12)
            HStack(spacing:6){Circle().fill(pixelGreen).frame(width:8,height:8);Text("Dados do Pixel");Circle().fill(.yellow).frame(width:8,height:8);Text("Apps e outros itens")}.font(.system(size:11))
        }.padding(16)}
        AccountNote(text:"Dados e espaço de armazenamento fictícios para a demonstração.")
        AccountSectionLabel(title:"Analisar e apagar itens").padding(.top,30)
        NavigationLink{AccountMediaGrid(title:"Maior do que 5 MB",files:largeItems)}label:{
            AccountCard{
                AccountRow(title:"Maior do que 5 MB",value:format(Int64(largeItems.reduce(0){$0+$1.bytes})))
                if !largeItems.isEmpty{
                    HStack(spacing:2){ForEach(Array(largeItems.prefix(4))){file in AccountMediaTile(file:file).aspectRatio(1,contentMode:.fit)}}.padding(.horizontal,16).padding(.bottom,16)
                }
            }
        }.buttonStyle(.plain)
        AccountSectionLabel(title:"Ferramentas para economizar espaço").padding(.top,26)
        NavigationLink{AccountTemporaryView()}label:{AccountCard{AccountRow(title:"Mensagens temporárias",icon:.clock,subtitle:"Configure a duração das mensagens para economizar espaço e aumentar a privacidade.")}}.buttonStyle(.plain)
        HStack{AccountSectionLabel(title:"Informações de armazenamento");Button{withAnimation(.snappy){searching.toggle();search=""}}label:{AccountGlyph(icon:.search,size:18).frame(width:28,height:28).background(pixelCard,in:Circle())}.buttonStyle(.plain).padding(.trailing,16)}.padding(.top,25)
        if searching{PixelSearchField(text:$search,placeholder:"Pesquisar",glass:true).padding(.bottom,10)}
        AccountCard{ScrollView(.horizontal){HStack(spacing:8){ForEach(["Tudo","Conversas","Canais","Status"],id:\.self){x in Button{withAnimation(.snappy){filter=x}}label:{Text(x).font(.system(size:15,weight:.semibold)).foregroundStyle(filter==x ? Color(red:0.82,green:0.98,blue:0.82):pixelMuted).padding(.horizontal,12).frame(height:35).background(filter==x ? Color(red:0.05,green:0.19,blue:0.15):pixelCard,in:Capsule()).overlay{Capsule().strokeBorder(.white.opacity(0.12),lineWidth:1)}}.buttonStyle(.plain)}}.padding(12)}.scrollIndicators(.hidden)
            AccountDivider(leading:60)
            if filter=="Canais"{AccountNote(text:"Nenhum canal",centered:true).padding(.vertical,12)}
            else if filter=="Status"{NavigationLink{AccountMediaGrid(title:"Status arquivados",files:[])}label:{AccountRow(title:"Status arquivados",value:"0 KB")}.buttonStyle(.plain)}
            else{ForEach(rows){chat in NavigationLink{GroupStorageView(id:chat.id)}label:{HStack(spacing:8){Avatar(initials:chat.initials,color:chat.color,size:36);Text(chat.title).font(.system(size:17)).lineLimit(1);Spacer();Text(format(Int64(size(chat)))).font(.system(size:15)).foregroundStyle(pixelMuted);AccountGlyph(icon:.chevron,color:pixelMuted,size:17)}.padding(.horizontal,16).frame(height:58).contentShape(Rectangle())}.buttonStyle(.plain);if chat.id != rows.last?.id{AccountDivider(leading:60)}}}
        }
    }}
}
struct AccountStoredItem:Identifiable{let id:UUID;let name:String;let bytes:Int;let date:Date;let kind:String;var videoMedia:PixelVideoMedia?=nil;var chatID:UUID?=nil
    static let examples:[Self] = (0..<7).map { i in .init(id:UUID(),name:"EXEMPLO_\(i+1).MOV",bytes:[488,315,210,102,64,36,12][i]*1_000_000,date:Date().addingTimeInterval(Double(-i)*86400),kind:"demo") }
}
struct AccountMediaTile:View {
    var file:AccountStoredItem
    var body:some View{GeometryReader{geo in ZStack{
        if let data=file.videoMedia?.thumbnail,let image=UIImage(data:data){
            Image(uiImage:image).resizable().scaledToFill().frame(width:geo.size.width,height:geo.size.height).clipped()
            Image(systemName:"play.circle.fill").font(.title2).foregroundStyle(pixelInk)
        }else{LinearGradient(colors:[.gray,.white,.white,.gray],startPoint:.top,endPoint:.bottom);VStack(spacing:0){AccountGlyph(icon:.document,color:.gray,size:38);Text(file.kind=="video" ? "MP4":"TXT").font(.caption.bold()).foregroundStyle(.gray)}}
        VStack{Text(ByteCountFormatter.string(fromByteCount:Int64(file.bytes),countStyle:.file)).font(.caption2).frame(maxWidth:.infinity,alignment:.trailing);Spacer();Text(file.name).font(.caption2).lineLimit(1)}.padding(4).foregroundStyle(pixelInk)}}.clipped()}
}
struct AccountMediaGrid:View{
    @Environment(\.pixelAccent) private var pixelGreen
    
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var model:PixelStore
    let title:String;let files:[AccountStoredItem]
    @State private var removed=Set<UUID>()
    @State private var preview:AccountStoredItem?
    @State private var deleteConfirm=false
    @State private var selecting=false
    @State private var selection=Set<UUID>()
    @State private var sort="Maior"
    @State private var notice=false
    private var ordered:[AccountStoredItem]{files.filter{!removed.contains($0.id)}.sorted{a,b in switch sort{case "Mais recente":return a.date>b.date;case "Mais antiga":return a.date<b.date;default:return a.bytes>b.bytes}}}
    var body:some View{
        PixelPinnedScrollSurface(header:{
            AccountHeader(title:selecting ? "\(selection.count) selecionado(s)":title,
                left:selecting ? nil:.back,action:{dismiss()}){
                if selecting{
                    AccountCircleButton(icon:.close,label:"Cancelar"){selecting=false;selection=[]}
                }else{
                    AccountPill(text:"Selecionar"){selecting=true}.disabled(ordered.isEmpty)
                }
            }
        },content:{
            if ordered.isEmpty{
                VStack(spacing:9){
                    Text("Nenhum item de mídia armazenado").foregroundStyle(pixelMuted)
                }.frame(maxWidth:.infinity)
            }else{
                mediaGrid
            }
        },footer:{
            gridFooter.padding(.horizontal,25).padding(.bottom,10)
        },centerEmpty:ordered.isEmpty,hasFooter:true,headerGap:5,footerBackdrop:false)
        .modifier(PixelAccountTabHidden())
        .fullScreenCover(item:$preview){file in
            if let movie=file.videoMedia{
                PixelMovieViewer(media:movie,canShare:file.chatID.flatMap{model.chat($0)}?.groupPreferences?.restricted != true)
            }
        }
        .confirmationDialog("Apagar itens selecionados?",isPresented:$deleteConfirm,titleVisibility:.visible){
            Button("Apagar",role:.destructive){
                for file in ordered where selection.contains(file.id){
                    if let chat=file.chatID{model.removeMessage(file.id,from:chat);removed.insert(file.id)}
                }
                selection=[];selecting=false
            }
            Button("Cancelar",role:.cancel){}
        }
        .alert("Prévia de armazenamento",isPresented:$notice){Button("OK",role:.cancel){}}message:{
            Text("As mídias ainda não estão armazenadas no Pixel. Nenhum arquivo será alterado.")
        }
    }
    private var mediaGrid:some View{
        VStack(spacing:0){
            Text(sort=="Maior" ? "Tamanho":sort)
                .font(.system(size:14)).frame(maxWidth:.infinity,alignment:.leading)
                .padding(9).accessibilityAddTraits(.isHeader)
            LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:3),count:3),spacing:3){
                ForEach(ordered){file in
                    Button{
                        if selecting{
                            if selection.contains(file.id){selection.remove(file.id)}else{selection.insert(file.id)}
                        }else{
                            if file.videoMedia != nil{preview=file}else{notice=true}
                        }
                    }label:{
                        ZStack{
                            AccountMediaTile(file:file)
                            if selection.contains(file.id){
                                AccountGlyph(icon:.check,color:.black,size:14)
                                    .frame(width:21,height:21).background(pixelGreen,in:Circle())
                                    .frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.bottomTrailing).padding(5)
                            }
                        }.aspectRatio(1,contentMode:.fit)
                    }.buttonStyle(.plain)
                    .accessibilityLabel(file.name)
                    .accessibilityAddTraits(selection.contains(file.id) ? .isSelected:[])
                }
            }
        }
    }
    private var gridFooter:some View{
        HStack(spacing:12){
            if selecting{
                AccountCircleButton(icon:.star,label:"Favoritar"){
                    for f in ordered where selection.contains(f.id){
                        if let chat=f.chatID{model.toggleStar(f.id,in:chat)}
                    }
                    selecting=false;selection=[]
                }.disabled(selection.isEmpty)
                Spacer(minLength:0)
                AccountPill(text:selection.count==ordered.count ? "Desmarcar todos":"Selecionar todos"){
                    selection=selection.count==ordered.count ? []:Set(ordered.map(\.id))
                }
                Spacer(minLength:0)
                AccountCircleButton(icon:.trash,label:"Apagar"){deleteConfirm=true}.disabled(selection.isEmpty)
            }else{
                Menu{
                    ForEach(["Mais recente","Mais antiga","Maior"],id:\.self){x in
                        Button{sort=x}label:{if x==sort{Label(x,systemImage:"checkmark")}else{Text(x)}}
                    }
                }label:{AccountGlyph(icon:.data).frame(width:44,height:44).pixelGlass(Circle())}
                Spacer()
                Text(ByteCountFormatter.string(fromByteCount:Int64(ordered.reduce(0){$0+$1.bytes}),countStyle:.file))
                    .padding(.horizontal,16).frame(height:44).pixelGlass(Capsule())
                Spacer()
                Color.clear.frame(width:44,height:44).accessibilityHidden(true)
            }
        }
    }
}

struct AccountTemporaryView:View{
    @AppStorage("pixel.temporary.duration") private var duration="Desativada"
    @State private var choose=false
    var body:some View{AccountPage("Mensagens temporárias",keepTab:true,right:{EmptyView()}){
        AccountCard{VStack(spacing:18){SecurityArtwork(icon:.clock);Text("Configure as mensagens para que elas desapareçam automaticamente. Os participantes da conversa saberão que você ativou esse recurso.").font(.system(size:17)).multilineTextAlignment(.center)}.padding(25)}.padding(.top,35)
        AccountSectionLabel(title:"Definir para sua conta").padding(.top,26)
        NavigationLink{AccountChoicePage(title:"Duração padrão",heading:"Duração",options:["Desativada","24 horas","7 dias","90 dias"],selected:$duration,note:"Preferência de demonstração; nenhuma mensagem é apagada automaticamente.")}label:{AccountCard{AccountRow(title:"Duração padrão",value:duration)}}.buttonStyle(.plain)
        AccountNote(text:"Preferência para novas conversas, sem exclusão automática nesta prévia.")
        AccountSectionLabel(title:"Definir para as conversas atuais").padding(.top,15)
        Button{choose=true}label:{AccountCard{AccountRow(title:"Definir duração das conversas")}}.buttonStyle(.plain)
        AccountNote(text:"Escolha as conversas e uma duração. A remoção automática ainda não está implementada.")
    }.sheet(isPresented:$choose){AccountTemporaryPicker()}}
}
struct AccountTemporaryPicker:View{
    @Environment(\.pixelAccent) private var pixelGreen
    
    @EnvironmentObject private var model:PixelStore
    @Environment(\.dismiss) private var dismiss
    @AppStorage("pixel.temporary.conversations") private var data=Data()
    @State private var duration="90 dias"
    @State private var search=""
    @State private var selection=Set<UUID>()
    var body:some View{VStack(spacing:12){AccountHeader(title:"Definir duração das conversas",left:.close,leftLabel:"Fechar",action:{dismiss()}){AccountPill(text:"Definir",color:selection.isEmpty ? pixelMuted:pixelGreen){var saved=(try? JSONDecoder().decode([String:String].self,from:data)) ?? [:];for id in selection{saved[id.uuidString]=duration};if let encoded=try? JSONEncoder().encode(saved){data=encoded};dismiss()}.disabled(selection.isEmpty)}
        PixelSearchField(text:$search,placeholder:"Pesquisar",glass:true).padding(.horizontal,16)
        ScrollView{VStack(spacing:25){AccountCard(sheet:true){Menu{ForEach(["Desativada","24 horas","7 dias","90 dias"],id:\.self){x in Button(x){duration=x}}}label:{AccountRow(title:"Duração das mensagens temporárias",subtitle:duration)}.buttonStyle(.plain)}
        VStack(spacing:0){AccountSectionLabel(title:"Definir duração das mensagens para estas conversas");AccountCard(sheet:true){let rows=model.conversations.filter{$0.locked != true && (search.isEmpty || $0.title.localizedCaseInsensitiveContains(search))};ForEach(rows){chat in Button{if selection.contains(chat.id){selection.remove(chat.id)}else{selection.insert(chat.id)}}label:{HStack(spacing:12){Avatar(initials:chat.initials,color:chat.color,size:40);Text(chat.title).font(.system(size:17));Spacer();Circle().strokeBorder(selection.contains(chat.id) ? pixelGreen:pixelMuted,lineWidth:1.5).frame(width:22,height:22).overlay{if selection.contains(chat.id){Circle().fill(pixelGreen);AccountGlyph(icon:.check,color:.black,size:13)}}}.padding(.horizontal,20).frame(height:51).contentShape(Rectangle())}.buttonStyle(.plain);if chat.id != rows.last?.id{AccountDivider(leading:72)}}}}}.padding(16)}.scrollIndicators(.hidden)
    }.padding(.top,10).background(accountSheetBackground).presentationCornerRadius(38)}
}
// The reference uses a compact filled cloud/warning artwork; keep the
// actual service status honest instead of inventing an iCloud quota error.
private struct BackupUnavailableArtwork:View{
    var body:some View{
        ZStack(alignment:.bottomTrailing){
            Image(systemName:"cloud.fill")
                .resizable().scaledToFit()
                .foregroundStyle(pixelInk)
                .frame(width:76,height:54)
                .padding(.bottom,8)
            ZStack{
                Image(systemName:"exclamationmark.triangle.fill")
                    .resizable().scaledToFit().foregroundStyle(pixelCard)
                    .frame(width:37,height:35)
                Image(systemName:"exclamationmark.triangle.fill")
                    .resizable().scaledToFit().foregroundStyle(Color(red:1,green:0.07,blue:0.31))
                    .frame(width:32,height:30)
            }.offset(x:-5,y:0)
        }.frame(width:78,height:60).accessibilityHidden(true)
    }
}
struct AccountBackupView:View{
    @Environment(\.pixelAccent) private var pixelGreen
    @State private var menu=false
    @State private var preparing=false
    @State private var storage=false
    @State private var notice=false
    @State private var pendingStorage=false
    @State private var storageDetails=false
    @AppStorage("pixel.backup.frequency") private var frequency="Desativado"
    var body:some View{
        AccountPage("Backup de conversas",right:{PixelMorphMenuPlaceholder()}){
            backupCard
            Button{storage=true}label:{
                AccountCard{AccountRow(title:"Gerenciar armazenamento",arrow:false,color:pixelGreen)}
            }.buttonStyle(.plain).padding(.top,24)
            NavigationLink{AccountBackupSettings()}label:{
                AccountCard{AccountRow(title:"Configurações de backup",value:frequency)}
            }.buttonStyle(.plain).padding(.top,24)
        }
        .pixelAccountMorphMenu(expanded:$menu,menuHeight:76){
            PixelMorphMenuRow(title:"Ajuda",icon:"questionmark.circle"){menu=false;notice=true}
        }
        .modifier(PixelAccountTabHidden())
        .alert("Backup do Pixel",isPresented:$notice){Button("OK",role:.cancel){}}message:{
            Text("O Pixel ainda não está conectado ao iCloud. Nenhum backup na nuvem foi criado ou apagado.")
        }
        .fullScreenCover(isPresented:$storage,onDismiss:{
            if pendingStorage{pendingStorage=false;storageDetails=true}
        }){
            AccountBackupManage{pendingStorage=true;storage=false}
        }
        .navigationDestination(isPresented:$storageDetails){AccountStorageView().modifier(PixelAccountTabHidden())}
    }
    private var backupCard:some View{
        AccountCard{
            VStack(spacing:0){
                BackupUnavailableArtwork().padding(.bottom,16)
                Text(preparing ? "Preparando backup (prévia)":"Backup indisponível")
                    .font(.system(size:23,weight:.semibold))
                    .multilineTextAlignment(.center)
                    .padding(.bottom,10)
                Text(preparing ? "Esta é apenas uma demonstração, sem envio ao iCloud.":"O backup na nuvem ainda não está integrado ao Pixel.\nSuas conversas permanecem armazenadas neste dispositivo.")
                    .font(.system(size:15.5)).foregroundStyle(pixelMuted)
                    .multilineTextAlignment(.center).lineSpacing(3)
                    .fixedSize(horizontal:false,vertical:true)
                    .frame(minHeight:76,alignment:.top)
                    .padding(.bottom,24)
                if preparing{ProgressView().tint(pixelGreen).frame(height:45)}
                else{AccountPrimaryButton(title:"Fazer backup agora"){
                    preparing=true
                    Task{try? await Task.sleep(for:.seconds(1.4));preparing=false;notice=true}
                }}
                Button("Saiba mais"){notice=true}
                    .foregroundStyle(pixelGreen).font(.system(size:17,weight:.semibold))
                    .frame(maxWidth:.infinity,minHeight:44).buttonStyle(.plain)
                    .padding(.top,11)
            }.padding(.horizontal,20).padding(.top,29).padding(.bottom,24)
                .frame(maxWidth:.infinity)
        }
    }
}
struct AccountBackupManage:View{
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var notice=false
    let onManage:()->Void
    var body:some View{
        GeometryReader{geo in
            let bottom=geo.safeAreaInsets.bottom
            ZStack(alignment:.bottom){
                Color.black.opacity(0.40).ignoresSafeArea()
                    .contentShape(Rectangle()).onTapGesture{dismiss()}.accessibilityHidden(true)
                VStack(spacing:0){
                    AccountHeader(title:"Gerenciar armazenamento",left:nil,action:{}){AccountCircleButton(icon:.close,label:"Fechar"){dismiss()}}
                        .padding(.top,16).padding(.bottom,3)
                    ViewThatFits(in:.vertical){
                        options
                        ScrollView{options}.scrollIndicators(.hidden)
                    }.padding(.horizontal,16)
                    Spacer(minLength:12)
                }.frame(height:min(225,max(150,geo.size.height-12)),alignment:.top)
                    .padding(.bottom,bottom)
                    .frame(maxWidth:.infinity)
                    .background(accountSheetBackground,in:UnevenRoundedRectangle(topLeadingRadius:30,topTrailingRadius:30))
                    .accessibilityElement(children:.contain)
                    .accessibilityAction(.escape){dismiss()}
            }.frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.bottom)
                .ignoresSafeArea(.container,edges:[.top,.bottom])
        }
        .presentationBackground(.clear)
        .alert("Nenhum backup na nuvem",isPresented:$notice){Button("OK",role:.cancel){}}message:{Text("O Pixel ainda não possui um backup no iCloud. Nenhum dado será apagado.")}
    }
    private var options:some View{
        AccountCard(sheet:true){
            Button(action:onManage){
                HStack(spacing:12){
                    Image(systemName:"photo.on.rectangle").font(.system(size:23,weight:.regular))
                        .frame(width:26).accessibilityHidden(true)
                    VStack(alignment:.leading,spacing:4){
                        Text("Liberar espaço de armazenamento").font(.system(size:17))
                        Text("Apague itens locais para reduzir o tamanho do backup.").font(.system(size:15))
                            .foregroundStyle(pixelMuted)
                    }.fixedSize(horizontal:false,vertical:true)
                    Spacer(minLength:0)
                }.padding(.horizontal,17).padding(.vertical,10)
                    .frame(minHeight:86).contentShape(Rectangle())
            }.buttonStyle(.plain)
            AccountDivider(leading:16)
            Button{notice=true}label:{
                HStack(spacing:12){
                    AccountGlyph(icon:.trash,size:24).frame(width:26)
                    Text("Apagar backup do iCloud").font(.system(size:17))
                        .fixedSize(horizontal:false,vertical:true)
                    Spacer(minLength:0)
                }.padding(.horizontal,17).padding(.vertical,9).frame(minHeight:50).contentShape(Rectangle())
            }.buttonStyle(.plain)
        }
    }
}
struct AccountBackupSettings:View{
    @AppStorage("pixel.backup.frequency") private var frequency="Desativado"
    @AppStorage("pixel.backup.videos") private var videos=false
    var body:some View{AccountPage("Configurações de backup",right:{EmptyView()}){
        AccountCard{NavigationLink{AccountChoicePage(title:"Backup automático",options:["Diariamente","Semanalmente","Mensalmente","Desativado"],selected:$frequency,note:"Preferência local. O backup automático ainda não está disponível.",keepTab:false)}label:{AccountRow(title:"Backup automático",value:frequency)}.buttonStyle(.plain);AccountDivider();AccountToggle(title:"Incluir vídeos nas conversas",value:$videos)}.padding(.top,35)
        NavigationLink{AccountBackupEncryption()}label:{AccountCard{AccountRow(title:"Criptografado de ponta a ponta",value:"Desativado")}}.buttonStyle(.plain).padding(.top,24)
        AccountNote(text:"A proteção do backup por criptografia de ponta a ponta ainda está planejada.")
        Button{frequency="Desativado";videos=false}label:{AccountCard{Text("Desativar backups").foregroundStyle(.red).font(.system(size:17)).frame(maxWidth:.infinity,minHeight:51)}}.buttonStyle(.plain).padding(.top,24)
    }}
}
struct AccountBackupEncryption:View{
    @Environment(\.pixelAccent) private var pixelGreen
    
    @Environment(\.dismiss) private var dismiss
    @State private var more=false
    var body:some View{VStack(spacing:15){AccountHeader(title:"Criptografia de ponta a ponta",action:{dismiss()}){EmptyView()};HStack{AccountGlyph(icon:.folder,color:pixelGreen,size:95);AccountGlyph(icon:.lock,color:pixelInk,size:46);AccountGlyph(icon:.cloud,size:45)}.padding(.top,16);Text("Adicionar uma camada extra de segurança").font(.system(size:28,weight:.semibold)).multilineTextAlignment(.center).padding(16);ForEach([("Proteção do backup em caso de perda do dispositivo.",AccountIcon.lock),("Senha ou chave de criptografia para proteger o backup.",.key),("Prévia; nenhuma criptografia de backup está ativa.",.cloud)],id:\.0){label,icon in HStack(spacing:18){AccountGlyph(icon:icon,size:23);Text(label).font(.system(size:17));Spacer(minLength:0)}.padding(.horizontal,35)};Spacer();AccountPrimaryButton(title:"Usar chave de acesso"){more=true}.disabled(true).opacity(0.5).padding(.horizontal,16);AccountPill(text:"Mais opções"){more=true}.padding(.bottom,18)}.background(pixelBackground.ignoresSafeArea()).toolbar(.hidden,for:.navigationBar).toolbar(.hidden,for:.tabBar).alert("Criptografia indisponível",isPresented:$more){Button("OK",role:.cancel){}}}
}
