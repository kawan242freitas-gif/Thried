import SwiftUI

struct AccountStorageSettings:View {
    @AppStorage("pixel.storage.lowData") private var lowData=false
    @AppStorage("pixel.storage.photo") private var photo="Wi-Fi e dados celulares"
    @AppStorage("pixel.storage.audio") private var audio="Wi-Fi"
    @AppStorage("pixel.storage.video") private var video="Wi-Fi"
    @AppStorage("pixel.storage.document") private var document="Wi-Fi"
    @AppStorage("pixel.storage.quality") private var quality="Padrão"
    @AppStorage("pixel.storage.downloadQuality") private var downloadQuality="Padrão"
    @AppStorage("pixel.storage.statusArchive") private var archive=true
    let download=["Nunca","Wi-Fi","Wi-Fi e dados celulares"]
    var body:some View{AccountPage("Armazenamento e dados",keepTab:true,right:{EmptyView()}){
        AccountSectionLabel(title:"Armazenamento")
        AccountCard{NavigationLink{AccountStorageView()}label:{AccountRow(title:"Liberar espaço de armazenamento")}.buttonStyle(.plain);AccountDivider();NavigationLink{AccountBackupView()}label:{AccountRow(title:"Backup de conversas")}.buttonStyle(.plain)}
        AccountSectionLabel(title:"Rede").padding(.top,26)
        AccountCard{NavigationLink{AccountNetworkUsage()}label:{AccountRow(title:"Uso de rede")}.buttonStyle(.plain);AccountDivider();AccountToggle(title:"Usar menos dados em ligações",value:$lowData);AccountDivider();NavigationLink{AccountProxyView()}label:{AccountRow(title:"Servidor proxy")}.buttonStyle(.plain)}
        AccountSectionLabel(title:"Qualidade da mídia").padding(.top,26)
        AccountCard{NavigationLink{AccountMediaQuality(title:"Qualidade da mídia",selected:$quality,upload:true)}label:{AccountRow(title:"Qualidade da mídia",value:quality)}.buttonStyle(.plain);AccountDivider();NavigationLink{AccountMediaQuality(title:"Qualidade do download automático",selected:$downloadQuality,upload:false)}label:{AccountRow(title:"Qualidade do download automático",value:downloadQuality)}.buttonStyle(.plain)}
        AccountSectionLabel(title:"Baixar mídia automaticamente").padding(.top,26)
        AccountCard{downloadRow("Fotos",$photo);AccountDivider();downloadRow("Áudio",$audio);AccountDivider();downloadRow("Vídeos",$video);AccountDivider();downloadRow("Documentos",$document);AccountDivider();Button{photo="Wi-Fi e dados celulares";audio="Wi-Fi";video="Wi-Fi";document="Wi-Fi"}label:{AccountRow(title:"Redefinir configurações de download automático",arrow:false,color:pixelMuted)}.buttonStyle(.plain)}
        AccountNote(text:"As mensagens de voz serão baixadas automaticamente quando a transferência estiver disponível.")
        AccountCard{AccountToggle(title:"Arquivo de status",value:$archive)}.padding(.top,24);AccountNote(text:"Preferência para salvar atualizações de status após 24 horas. Downloads e chamadas reais ainda não conectados.")
    }}
    private func downloadRow(_ title:String,_ value:Binding<String>)->some View{NavigationLink{AccountPage(title,keepTab:true,right:{EmptyView()}){AccountCard{ForEach(download,id:\.self){opt in Button{value.wrappedValue=opt}label:{AccountChoiceRow(title:opt,selected:value.wrappedValue==opt)}.buttonStyle(.plain);if opt != download.last{AccountDivider()}}}.padding(.top,35)}}label:{AccountRow(title:title,value:value.wrappedValue)}.buttonStyle(.plain)}
}
struct AccountMediaQuality:View{
    @Environment(\.pixelAccent) private var pixelGreen
    
    let title:String
    @Binding var selected:String
    var upload:Bool
    var body:some View{AccountPage(title,keepTab:true,right:{EmptyView()}){AccountSectionLabel(title:"Qualidade");AccountCard{ForEach(["Padrão","Alta definição"],id:\.self){opt in Button{selected=opt}label:{HStack{VStack(alignment:.leading,spacing:4){Text(opt).font(.system(size:17));if upload{Text(opt=="Padrão" ? "Envio mais rápido, arquivo menor.":"Envio mais lento, arquivo maior.").font(.system(size:14)).foregroundStyle(pixelMuted)}};Spacer();if selected==opt{AccountGlyph(icon:.check,color:pixelGreen,size:21)}}.padding(.horizontal,20).padding(.vertical,12).frame(minHeight:51).contentShape(Rectangle())}.buttonStyle(.plain);if opt=="Padrão"{AccountDivider()}}};AccountNote(text:"Selecione a qualidade das fotos e dos vídeos que \(upload ? "você envia":"são baixados automaticamente") nas conversas.")}}
}
struct AccountNetworkUsage:View{
    @AppStorage("pixel.storage.lastReset") private var lastReset="Nunca"
    @State private var reset=false
    var body:some View{AccountPage("Uso de rede",keepTab:true,right:{EmptyView()}){stats("Mensagens",["Enviadas","Recebidas","Bytes enviados","Bytes recebidos"]);stats("Mídia em conversas",["Bytes enviados","Bytes recebidos"]).padding(.top,26);stats("Mídia no Status",["Bytes enviados","Bytes recebidos"]).padding(.top,26);stats("Ligações do Pixel",["Efetuadas","Recebidas","Bytes enviados","Bytes recebidos","Tempo total"]).padding(.top,26);stats("Total de bytes",["Enviado","Recebido"]).padding(.top,26);Button{reset=true}label:{AccountCard{AccountRow(title:"Redefinir estatísticas",arrow:false,color:.red)}}.buttonStyle(.plain).padding(.top,35);AccountNote(text:"Última redefinição: "+lastReset);AccountNote(text:"Nenhum tráfego real de mensagens ou chamadas do Pixel foi medido.")}.confirmationDialog("Redefinir estatísticas?",isPresented:$reset,titleVisibility:.visible){Button("Redefinir",role:.destructive){lastReset=Date().formatted()};Button("Cancelar",role:.cancel){}}}
    private func stats(_ title:String,_ rows:[String])->some View{VStack(spacing:0){AccountSectionLabel(title:title);AccountCard{ForEach(rows,id:\.self){r in AccountRow(title:r,value:r=="Tempo total" ? "0 minutos":r.contains("Bytes") || title=="Total de bytes" ? "0 KB":"0",arrow:false);if r != rows.last{AccountDivider()}}}}}
}
struct AccountProxyView:View{
    @Environment(\.pixelAccent) private var pixelGreen
    
    @State private var sheet=false
    @State private var host=""
    @State private var port="443"
    var body:some View{AccountPage("Servidor proxy",keepTab:true,right:{EmptyView()}){Button{sheet=true}label:{AccountCard{AccountRow(title:"Configurar proxy",color:pixelGreen)}}.buttonStyle(.plain).padding(.top,35);AccountNote(text:"Use apenas um servidor confiável. Seu endereço IP pode ficar visível para o provedor. O Pixel ainda não realiza conexões por proxy.")}.sheet(isPresented:$sheet){VStack(spacing:15){AccountHeader(title:"Configurar proxy",left:.close,action:{sheet=false}){AccountPill(text:"Salvar"){sheet=false}};AccountCard(sheet:true){TextField("Endereço do servidor (exemplo.invalid)",text:$host).textInputAutocapitalization(.never).padding(20);AccountDivider();TextField("Porta",text:$port).keyboardType(.numberPad).padding(20)};AccountNote(text:"Formulário de demonstração. Nenhum endereço será usado para abrir uma conexão.");Spacer()}.padding(16).background(accountSheetBackground).presentationCornerRadius(38)}}
}
