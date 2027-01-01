import SwiftUI
struct AccountParentalView:View{
    var body:some View{AccountPage("",right:{EmptyView()}){PrivacyArtwork(icon:.family,large:true).padding(.top,25);Text("Controle parental\nno Pixel").font(.system(size:28,weight:.bold)).multilineTextAlignment(.center).frame(maxWidth:.infinity).padding(.vertical,20);Text("Conecte a conta da criança à sua para definir configurações adequadas.").font(.system(size:17)).multilineTextAlignment(.center).padding(.bottom,26);ForEach([("Abra o controle parental no dispositivo da criança.",AccountIcon.laptop),("Siga as instruções para conectar suas contas.",.family)],id:\.0){title,icon in HStack(spacing:26){AccountGlyph(icon:icon,size:24);Text(title).font(.system(size:17));Spacer(minLength:0)}.padding(.horizontal,30).padding(.bottom,22)};AccountNote(text:"Prévia; nenhuma conta de criança está conectada.",centered:true)}}
}
struct AccountInviteView:View{
    @Environment(\.pixelAccent) private var pixelGreen
    
    @State private var search=""
    @State private var notice=false
    var body:some View{AccountPage("Convidar amigos",keepTab:true,right:{EmptyView()}){PixelSearchField(text:$search,placeholder:"Pesquisar",glass:true).padding(.bottom,12);AccountCard{Button{notice=true}label:{AccountRow(title:"Convite do Instagram",icon:.people,subtitle:"Convide pessoas a conhecer o Pixel.",arrow:false)}.buttonStyle(.plain);AccountDivider(leading:75);Button{notice=true}label:{AccountRow(title:"Compartilhar link de convite",icon:.send,arrow:false)}.buttonStyle(.plain)};VStack(alignment:.trailing,spacing:0){ForEach(Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ#"),id:\.self){c in Text(String(c)).foregroundStyle(pixelGreen).font(.system(size:11)).frame(height:14)}}.frame(maxWidth:.infinity,alignment:.trailing).padding(.trailing,-5)}.alert("Convites indisponíveis",isPresented:$notice){Button("OK",role:.cancel){}}message:{Text("O serviço de convites ainda não está conectado.")}}
}
struct AccountHelpView:View{
    @Environment(\.pixelAccent) private var pixelGreen
    @Environment(\.dismiss) private var dismiss
    var body:some View{
        GeometryReader{geo in
            let compact=geo.size.height<710
            VStack(spacing:0){
                AccountHeader(title:"Pixel",action:{dismiss()}){EmptyView()}
                Text("Versão "+(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.1"))
                    .font(.system(size:12)).frame(maxWidth:.infinity).padding(.top,-12)
                    .layoutPriority(2)
                // The artwork absorbs available height instead of making the
                // information screen bounce or scroll. The rows stay reachable.
                GeometryReader{artGeo in
                    let side=max(1,min(260,artGeo.size.width,artGeo.size.height))
                    artwork.scaleEffect(side/260)
                        .frame(width:side,height:side)
                        .frame(maxWidth:.infinity,maxHeight:.infinity)
                }.frame(minHeight:64,maxHeight:compact ? 280:340)
                helpCards
                    .layoutPriority(2)
                Spacer(minLength:compact ? 4:15)
            }.padding(.bottom,8)
        }
        .background(pixelBackground.ignoresSafeArea())
        .toolbar(.hidden,for:.navigationBar).toolbar(.hidden,for:.tabBar)
        .modifier(PixelAccountTabHidden())
    }
    private var artwork:some View{
        ZStack{
            Canvas{ctx,size in
                for y in 0..<7{for x in 0..<7{
                    let cx=CGFloat(x)*39+18,cy=CGFloat(y)*39+18
                    let rect=CGRect(x:cx-11,y:cy-11,width:22,height:22)
                    ctx.stroke(Path(roundedRect:rect,cornerRadius:CGFloat((x+y)%3+3)),with:.color(pixelGreen.opacity(0.8)),lineWidth:1.5)
                    ctx.stroke(Path(ellipseIn:CGRect(x:cx-3,y:cy-3,width:6,height:6)),with:.color(pixelGreen),lineWidth:1)
                }}
            }.clipShape(Circle())
            RoundedRectangle(cornerRadius:15).fill(pixelBackground).frame(width:85,height:124)
                .overlay{
                    RoundedRectangle(cornerRadius:15).strokeBorder(pixelGreen,lineWidth:2)
                    Text("P").font(.system(size:58,weight:.black)).foregroundStyle(pixelGreen)
                }.rotationEffect(.degrees(-12))
        }.frame(width:260,height:260).accessibilityHidden(true)
    }
    private var helpCards:some View{
        VStack(spacing:0){
            AccountCard{
                NavigationLink{AccountHelpDetail(title:"Central de ajuda")}label:{
                    AccountRow(title:"Central de ajuda",subtitle:"Obtenha ajuda, fale conosco")
                }.buttonStyle(.plain)
                AccountDivider()
                NavigationLink{AccountHelpDetail(title:"Enviar feedback")}label:{
                    AccountRow(title:"Enviar feedback",subtitle:"Relate problemas técnicos")
                }.buttonStyle(.plain)
            }
            AccountCard{
                ForEach(["Termos e Política de Privacidade","Denúncias de canais","Licenças"],id:\.self){title in
                    NavigationLink{AccountHelpDetail(title:title)}label:{AccountRow(title:title)}.buttonStyle(.plain)
                    if title != "Licenças"{AccountDivider()}
                }
            }.padding(.top,35)
            AccountNote(text:"© 2026 Pixel Messenger")
        }.padding(.horizontal,16).fixedSize(horizontal:false,vertical:true)
    }
}
struct AccountHelpDetail:View{
    var title:String
    var body:some View{
        if title=="Enviar feedback"{
            PixelFeedbackView()
        }else{
            AccountPage(title,right:{EmptyView()}){
                AccountCard{AccountNote(text:"Esta seção é uma prévia. O suporte, as denúncias e os documentos legais finais ainda não estão disponíveis.",centered:true)}
            }
        }
    }
}
