import SwiftUI

private enum TransactionFilter:String,CaseIterable {case all="Tudo", sent="Você pediu", received="Solicitações recebidas"}
struct AccountTransaction:Identifiable {
    var id:String;var company:String;var initials:String;var amount:String;var shortDate:String;var longDate:String;var received:Bool
    static let example=Self(id:"example",company:"Loja Exemplo",initials:"LE",amount:"R$ 125,00",shortDate:"dez. 5",longDate:"5 de dez., 12:00",received:true)
}
struct AccountTransactionRow:View {
    let transaction:AccountTransaction
    var showChevron=false
    var body:some View {HStack(spacing:12){
        Circle().fill(Color(red:0.04,green:0.46,blue:0.98)).frame(width:40,height:40).overlay{Text(transaction.initials).font(.system(size:15,weight:.semibold))}
        VStack(alignment:.leading,spacing:3){Text(transaction.company).font(.system(size:17)).lineLimit(1);Text(transaction.shortDate).font(.system(size:15)).foregroundStyle(pixelMuted)}
        Spacer(minLength:4)
        VStack(alignment:.trailing,spacing:3){Text((transaction.received ? "- ":"")+transaction.amount).font(.system(size:17));Text(transaction.received ? "Enviou um pedido":"Pedido enviado").font(.system(size:11.5,weight:.semibold)).foregroundStyle(pixelMuted)}
        if showChevron{AccountGlyph(icon:.chevron,color:pixelMuted,size:17)}
    }.padding(.horizontal,16).frame(minHeight:57).background(pixelSurface(0.11),in:Capsule()).contentShape(Capsule())}
}
struct AccountTransactionsView:View {
    @State private var filter=TransactionFilter.all
    @State private var search=""
    @ScaledMetric(relativeTo:.subheadline) private var filterFont:CGFloat=15
    private var visible:Bool {filter != .sent && (search.isEmpty || AccountTransaction.example.company.localizedCaseInsensitiveContains(search) || AccountTransaction.example.amount.localizedCaseInsensitiveContains(search))}

    var body:some View {
        AccountPage("Todas as transações",keepTab:false,right:{EmptyView()}) {
            PixelSearchField(text:$search,placeholder:"Buscar",glass:true)
            // These three filters are a finite set, so keep them all on-screen
            // rather than hiding the trailing edge inside a horizontal scroller.
            ViewThatFits(in:.horizontal) {
                filterRow(fontSize:filterFont,padding:8,spacing:6)
                filterRow(fontSize:max(13,filterFont-1),padding:6,spacing:4)
                VStack(alignment:.leading,spacing:4) {
                    ForEach(TransactionFilter.allCases,id:\.self) { item in
                        filterButton(item,fontSize:filterFont,padding:10,wrap:true)
                    }
                }.frame(maxWidth:.infinity,alignment:.leading)
            }
            .frame(maxWidth:.infinity,alignment:.leading)
            .padding(.top,22)
            .padding(.bottom,12)
            if visible {
                NavigationLink{AccountPaymentDetail(transaction:.example)}label:{AccountTransactionRow(transaction:.example)}
                    .buttonStyle(.plain)
                AccountNote(text:"Dados fictícios para demonstração.",centered:true)
            }
        }.modifier(PixelAccountTabHidden())
    }

    private func filterRow(fontSize:CGFloat,padding:CGFloat,spacing:CGFloat)->some View {
        HStack(spacing:spacing) {
            ForEach(TransactionFilter.allCases,id:\.self) { item in
                filterButton(item,fontSize:fontSize,padding:padding)
            }
        }.fixedSize(horizontal:true,vertical:false)
    }

    private func filterButton(_ item:TransactionFilter,fontSize:CGFloat,padding:CGFloat,wrap:Bool=false)->some View {
        Button {
            withAnimation(.snappy(duration:0.24)) { filter=item }
        } label: {
            Text(item.rawValue)
                .font(.system(size:fontSize,weight:.semibold))
                .foregroundStyle(filter==item ? Color(red:0.82,green:0.98,blue:0.82):pixelMuted)
                .lineLimit(wrap ? nil:1)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal:!wrap,vertical:true)
                .padding(.horizontal,padding)
                .padding(.vertical,5)
                .frame(minHeight:32)
                .background(filter==item ? pixelSelectionSurface:pixelCard,in:Capsule())
                .overlay { Capsule().strokeBorder(pixelInk.opacity(0.1),lineWidth:1) }
                .frame(minHeight:44)
                .contentShape(Rectangle())
        }.buttonStyle(.plain)
            .accessibilityAddTraits(filter==item ? .isSelected:[])
    }
}
struct AccountPaymentDetail:View {
    @EnvironmentObject private var model:PixelStore
    let transaction:AccountTransaction
    @State private var showContact=false
    @State private var openConversation=false
    @State private var contactRoute:UUID?
    @State private var pendingCall:PixelCallKind?
    @State private var cameraPreview=false
    @State private var callNotice=false
    private var merchantID:UUID { PixelStore.paymentMerchantDemoID }
    private var merchantPreview:Conversation {
        Conversation(id:merchantID,title:transaction.company,initials:transaction.initials,color:0,messages:[])
    }
    var body:some View{AccountPage("Dados do pagamento",right:{EmptyView()}){
        VStack(spacing:0){
            Text(transaction.amount).font(.system(size:42,weight:.medium)).foregroundStyle(Color(white:0.82)).frame(maxWidth:.infinity,minHeight:105)
            Rectangle().fill(pixelDivider).frame(height:1/UIScreen.main.scale)
            HStack(alignment:.top,spacing:12){
                Circle().fill(pixelMuted).frame(width:40,height:40).overlay{AccountGlyph(icon:.money,color:pixelAdaptiveColor(dark:0xFFFFFF,light:0xFFFFFF),size:23)}
                VStack(alignment:.leading,spacing:4){Text("Pedido feito").font(.system(size:13,weight:.semibold)).foregroundStyle(pixelMuted);Text("Pagamento pedido").font(.system(size:16));Text(transaction.longDate).font(.system(size:13)).foregroundStyle(pixelMuted)}
                Spacer()
            }.padding(20).frame(minHeight:99)
            AccountDivider()
            Button { showContact=true } label: {
                HStack(spacing:12){
                    Circle().fill(Color(red:0.04,green:0.46,blue:0.98)).frame(width:40,height:40).overlay{Text(transaction.initials).font(.system(size:15,weight:.semibold))}
                    VStack(alignment:.leading,spacing:3){Text("Empresa").font(.system(size:13)).foregroundStyle(pixelMuted);Text(transaction.company).font(.system(size:17)).foregroundStyle(pixelInk)}
                    Spacer()
                    AccountGlyph(icon:.chevron,color:pixelMuted,size:17)
                }.padding(20).frame(minHeight:85).contentShape(Rectangle())
            }.buttonStyle(.plain)
                .accessibilityLabel("Dados do contato: "+transaction.company)
        }.background(pixelSurface(0.11),in:RoundedRectangle(cornerRadius:25))
        AccountNote(text:"Pedido de exemplo. Nenhum pagamento foi enviado nem recebido.",centered:true)
    }
    .modifier(PixelAccountTabHidden())
    .sheet(isPresented:$showContact,onDismiss: {
        if openConversation {
            openConversation=false
            contactRoute=model.openPaymentMerchantDemo()
        } else if let kind=pendingCall {
            pendingCall=nil
            if kind == .video { cameraPreview=true } else { callNotice=true }
        }
    }) {
        PixelLockGate(required:model.chat(merchantID)?.locked==true) {
            ContactIdentitySheet(id:merchantID,onConversation:{
                openConversation=true
                showContact=false
            },onCall:{ kind in
                pendingCall=kind
                showContact=false
            },preview:merchantPreview,previewNote:"Empresa fictícia para demonstração. Nenhum telefone, pagamento ou serviço externo está conectado.")
        }
    }
    .navigationDestination(item:$contactRoute) { id in ChatView(id:id).modifier(PixelAccountTabHidden()) }
    .fullScreenCover(isPresented:$cameraPreview) {
        PixelCallCameraPreview(title:transaction.company)
    }
    .alert("Ligação de demonstração",isPresented:$callNotice) {
        Button("OK",role:.cancel){}
    } message: {
        Text("Nenhuma ligação real será realizada.")
    }
    }
}
