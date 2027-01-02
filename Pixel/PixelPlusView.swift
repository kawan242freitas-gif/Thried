import SwiftUI

// Pixel Plus is the local mod area, not a plan, store or payment flow.
// Stable isolated keys keep mods reversible and preserve existing preferences.
enum PixelModKeys {
    static let hidePreviews="pixel.mods.hidePreviews"
    static let hideTimes="pixel.mods.hideTimes"
    static let compactChats="pixel.mods.compactChats"
    static let chatBadge="pixel.mods.chatBadge"
    static let backBadge="pixel.mods.backBadge"
    static let statusBadge="pixel.mods.statusBadge"
}
struct PixelPlusView:View {
    @Environment(\.pixelAccent) private var accent
    @EnvironmentObject private var model:PixelStore
    @AppStorage(PixelModKeys.hidePreviews) private var hidePreviews=false
    @AppStorage(PixelModKeys.hideTimes) private var hideTimes=false
    @AppStorage(PixelModKeys.compactChats) private var compactChats=false
    @AppStorage(PixelModKeys.chatBadge) private var chatBadge=true
    @AppStorage(PixelModKeys.backBadge) private var backBadge=true
    @AppStorage(PixelModKeys.statusBadge) private var statusBadge=true
    @State private var resetConfirm=false
    @State private var simulationNotice=""
    @State private var showNotice=false
    var body:some View{
        AccountPage("Pixel Plus",right:{EmptyView()}){
            VStack(spacing:12){
                Image(systemName:"slider.horizontal.3").font(.system(size:46,weight:.medium))
                    .foregroundStyle(accent)
                    .frame(width:100,height:100)
                    .background(accent.opacity(0.12),in:RoundedRectangle(cornerRadius:26))
                Text("Pixel Plus").font(.title.bold())
                Text("Central de mods do Pixel").font(.subheadline).foregroundStyle(pixelMuted)
            }.frame(maxWidth:.infinity).padding(.top,24).padding(.bottom,28)
            privacyMods
            conversationMods
            indicatorMods
            testTools
            information
        }.modifier(PixelAccountTabHidden())
            .confirmationDialog("Restaurar os mods?",isPresented:$resetConfirm,titleVisibility:.visible){
                Button("Restaurar",role:.destructive){hidePreviews=false;hideTimes=false;compactChats=false;chatBadge=true;backBadge=true;statusBadge=true}
                Button("Cancelar",role:.cancel){}
            }message:{Text("Somente as preferências desta tela serão redefinidas. Suas conversas e temas não serão apagados.")}
            .alert("Teste local",isPresented:$showNotice){Button("OK",role:.cancel){}}message:{Text(simulationNotice)}
    }
    private var privacyMods:some View{
        VStack(spacing:0){
            AccountSectionLabel(title:"Privacidade")
            AccountCard{
                AccountToggle(title:"Ocultar prévia das mensagens",value:$hidePreviews)
                AccountDivider()
                AccountToggle(title:"Ocultar horário das conversas",value:$hideTimes)
            }
            AccountNote(text:"Oculta o conteúdo e o horário da última mensagem nas listas de conversas. Não altera mensagens, notificações ou permissões.")
        }
    }
    private var conversationMods:some View{
        VStack(spacing:0){
            AccountSectionLabel(title:"Conversas")
            AccountCard{
                AccountToggle(title:"Modo compacto",value:$compactChats)
                AccountDivider()
                NavigationLink{AccountChatThemeView()}label:{AccountRow(title:"Tema da conversa",icon:.palette)}.buttonStyle(.plain)
                AccountDivider(leading:64)
                NavigationLink{AccountReactionsView()}label:{AccountRow(title:"Reações padrão",icon:.heart)}.buttonStyle(.plain)
            }
            AccountNote(text:"O modo compacto reduz o espaço das conversas mantendo os nomes e os controles acessíveis.")
        }.padding(.top,24)
    }
    private var indicatorMods:some View{
        VStack(spacing:0){
            AccountSectionLabel(title:"Indicadores")
            AccountCard{
                AccountToggle(title:"Contador na navbar",value:$chatBadge)
                AccountDivider()
                AccountToggle(title:"Contador no botão voltar",value:$backBadge)
                AccountDivider()
                AccountToggle(title:"Indicadores de novos status",value:$statusBadge)
            }
            AccountNote(text:"Personalize os indicadores visuais sem alterar as mensagens ou os status não lidos.")
        }.padding(.top,24)
    }
    private var testTools:some View{
        VStack(spacing:0){
            AccountSectionLabel(title:"Ferramentas de teste")
            AccountCard{
                Button{
                    model.scheduleIncomingDemoMessage()
                    simulationNotice="Uma mensagem fictícia chegará em 5 segundos. Volte à lista para ver a digitação, o banner e os contadores."
                    showNotice=true
                }label:{
                    AccountRow(title:model.demoMessagePending ? "Teste agendado":"Simular mensagem recebida",icon:.chat,subtitle:"Receber mensagem de demonstração",arrow:false)
                }.buttonStyle(.plain).disabled(model.demoMessagePending)
                AccountDivider(leading:64)
                Button{
                    model.simulateIncomingStatus()
                    simulationNotice="Novo status fictício criado. Abra Atualizações para visualizá-lo."
                    showNotice=true
                }label:{
                    AccountRow(title:"Simular novo status",icon:.clock,subtitle:"Testar indicadores de atualizações",arrow:false)
                }.buttonStyle(.plain)
            }
            AccountNote(text:"Os testes funcionam apenas neste dispositivo e não enviam mensagens nem publicam status reais.")
        }.padding(.top,24)
    }
    private var information:some View{
        VStack(spacing:0){
            AccountSectionLabel(title:"Informações")
            AccountCard{
                NavigationLink{PixelChangelogView()}label:{
                    AccountRow(title:"Changelog",icon:.document,subtitle:"Histórico de atualizações e correções")
                }.buttonStyle(.plain)
                AccountDivider(leading:64)
                Button{resetConfirm=true}label:{AccountRow(title:"Restaurar mods",icon:.reorder,arrow:false)}.buttonStyle(.plain)
            }
        }.padding(.top,24)
    }
}

struct PixelChangelogView:View {
    @Environment(\.pixelAccent) private var accent
    private var installedVersion:String {Bundle.main.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String ?? "—"}
    private var installedBuild:String {Bundle.main.object(forInfoDictionaryKey:"CFBundleVersion") as? String ?? "—"}
    var body:some View{
        AccountPage("Changelog",right:{EmptyView()}){
            AccountCard{
                HStack(spacing:12){
                    AccountGlyph(icon:.document,color:accent,size:28)
                        .frame(width:46,height:46).background(accent.opacity(0.14),in:RoundedRectangle(cornerRadius:14))
                    VStack(alignment:.leading,spacing:4){
                        Text("Versão \(installedVersion)").font(.headline)
                        Text("Build \(installedBuild) · instalada").font(.subheadline).foregroundStyle(pixelMuted)
                    }
                    Spacer(minLength:0)
                }.padding(20)
            }.padding(.top,24)
            AccountSectionLabel(title:"Alterações desta versão").padding(.top,28)
            releaseCard(title:"Animações, anexos e localização",entries:[
                "Relógio de mensagens temporárias sem recorte no avatar da lista.",
                "Gestos de gravação mais fluidos, com cápsula de bloqueio animada e medidor de voz preservado.",
                "Menu de anexos com três alturas contínuas; cancelar documentos restaura o menu principal.",
                "Localização com mapa estável e cartões independentes; altura recolhida ampliada para mostrar as opções.",
                "Ícone PNG de Atualizações redesenhado, mantendo o indicador de novos status."
            ]).padding(.bottom,16)
            AccountSectionLabel(title:"Versões anteriores").padding(.top,28)
            releaseCard(title:"0.1.11 · build 12",entries:[
                "Medidor de voz atualizado por quadro, com deslocamento contínuo e preferência de 60 Hz.",
                "Navbar restrita às cinco telas principais; correções nos dados do contato compartilhado, ligações, arquivadas e configurações.",
                "Novo ícone PNG de trancar conversa também nos dados do contato e menus."
            ]).padding(.bottom,16)
            releaseCard(title:"0.1.10 · build 11",entries:[
                "Ícones PNG da navbar, conversas, grupos, anexos e relógios temporários; novas capas de eventos e ilustração Pix.",
                "Câmera e galeria nativas, edição local de mídia, respostas e reações no visualizador de fotos.",
                "Correções de enquetes, teclado, arraste lateral, status de 24 horas e blur dos grupos."
            ]).padding(.bottom,16)
            releaseCard(title:"0.1.9 · build 10",entries:[
                "Busca com expansão e recolhimento automáticos; zoom de status no avatar.",
                "Ajustes de seleção, ondas de áudio e visualizadores de localização."
            ]).padding(.bottom,16)
            releaseCard(title:"0.1.8 · build 9",entries:[
                "Animação de envio de texto e zoom de fotos; GIFs e prévias proporcionais.",
                "Status com capa, anéis de avatares e gesto de feedback.",
                "Captura direta de mídia e localização em tempo real simulada."
            ]).padding(.bottom,16)
            releaseCard(title:"0.1.7 · build 8",entries:[
                "Prévia de arquivos e fotos, legendas, ajustes de teclado e histórico.",
                "Enquetes com até 10 opções e mapa da localização autorizada."
            ]).padding(.bottom,16)
            releaseCard(title:"0.1.6 · build 7",entries:[
                "Álbuns de fotos e vídeos, visualizador completo e Live Photos.",
                "Cabeçalhos com blur progressivo, navbar oculta em grupos, gesto nativo de voltar e gravação de voz inline."
            ]).padding(.bottom,16)
            releaseCard(title:"0.1.5 · build 6",entries:[
                "Modos Claro, Escuro e Sistema; ajustes de navegação e listas.",
                "Painel de segurança compacto, bolhas e respostas alinhadas.",
                "Status com transição em cubo e preferência para ocultar canais."
            ]).padding(.bottom,16)
            releaseCard(title:"0.1.4 · build 5",entries:[
                "Pixel Plus como central de mods, histórico de versões e simuladores locais.",
                "Indicadores de mensagens e status, bloqueio do aplicativo, menu Liquid Glass e melhorias em configurações.",
                "Câmera, galeria, gravação e edição local de mídia, transcrição e tradução quando disponíveis."
            ]).padding(.bottom,16)
            releaseCard(title:"0.1.3 · build 4",entries:[
                "Interface nativa para iPhone.",
                "Ajustes em conversas, contatos e configurações.",
                "Galeria e permissões locais do sistema."
            ])
            AccountNote(text:"Histórico incluído nesta versão do aplicativo.",centered:true).padding(.top,16)
        }.modifier(PixelAccountTabHidden())
    }
    private func releaseCard(title:String,entries:[String])->some View{
        AccountCard{
            VStack(alignment:.leading,spacing:12){
                Text(title).font(.headline)
                ForEach(entries,id:\.self){entry in
                    HStack(alignment:.top,spacing:10){
                        Circle().fill(accent).frame(width:6,height:6).padding(.top,7)
                        Text(entry).font(.subheadline).fixedSize(horizontal:false,vertical:true)
                    }
                }
            }.padding(20).frame(maxWidth:.infinity,alignment:.leading)
        }
    }
}
