import SwiftUI
import UIKit

struct BroadcastAvatar:View{
    var size:CGFloat=56
    var body:some View{
        Circle().fill(Color(red:0.08,green:0.22,blue:0.17))
            .overlay{AccountGlyph(icon:.broadcast,color:Color(red:0.68,green:0.96,blue:0.76),size:size*0.56)}
            .frame(width:size,height:size).accessibilityHidden(true)
    }
}
struct BroadcastRecipientPicker:View{
    @EnvironmentObject private var model:PixelStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.pixelAccent) private var accent
    var initial:Set<UUID>=[]
    var editing=false
    let onSave:(Set<UUID>)->Void
    @State private var chosen=Set<UUID>()
    @State private var search=""
    @State private var initialized=false
    private let alphabet=Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ#").map(String.init)
    private var people:[Conversation]{model.conversations.filter{$0.isPerson && !$0.isUnknownSender && $0.blocked != true && !$0.title.hasPrefix("Minhas notas")}.sorted{$0.title.localizedStandardCompare($1.title) == .orderedAscending}}
    private var valid:Set<UUID>{chosen.intersection(Set(people.map(\.id)))}
    private var shown:[Conversation]{
        let query=search.trimmingCharacters(in:.whitespacesAndNewlines)
        if query.isEmpty{return people}
        return people.filter{c in c.title.localizedStandardContains(query) || (c.username?.localizedStandardContains(query.replacingOccurrences(of:"@",with:"")) ?? false) || (c.phone?.localizedStandardContains(query) ?? false)}
    }
    private func letter(_ c:Conversation)->String{
        let value=c.title.folding(options:[.caseInsensitive,.diacriticInsensitive],locale:Locale(identifier:"pt_BR")).uppercased()
        let first=String(value.prefix(1));return alphabet.contains(first) ? first:"#"
    }
    var body:some View{
        VStack(spacing:10){
            HStack(spacing:8){
                PixelRoundButton(icon:"xmark",glyph:25,label:"Fechar"){dismiss()}
                VStack(spacing:2){Text("Destinatários").font(.headline);Text("\(valid.count)/256").font(.caption)}.frame(maxWidth:.infinity)
                Button{onSave(valid);dismiss()}label:{Text(editing ? "OK":"Criar").font(.headline).foregroundStyle(valid.isEmpty ? pixelMuted:pixelAccentButtonInk).padding(.horizontal,16).frame(height:44).background(valid.isEmpty ? pixelSurface(0.29):accent,in:Capsule())}.buttonStyle(.plain).disabled(valid.isEmpty)
            }.padding(.horizontal,16).padding(.top,16)
            PixelSearchField(text:$search,placeholder:"Pesquisar",glass:true).padding(.horizontal,16)
            ScrollViewReader{reader in
                ZStack(alignment:.trailing){
                    ScrollView{
                        VStack(alignment:.leading,spacing:25){
                            AccountCard(sheet:true){Text("Somente contatos que tiverem seu número salvo poderão receber mensagens de transmissão quando o serviço estiver conectado. Nesta prévia, tudo permanece local.").foregroundStyle(pixelMuted).font(.subheadline).multilineTextAlignment(.center).padding(14).frame(maxWidth:.infinity)}
                            if !valid.isEmpty{
                                ScrollView(.horizontal){
                                    HStack(spacing:12){ForEach(people.filter{valid.contains($0.id)}){c in Button{chosen.remove(c.id)}label:{VStack(spacing:6){Avatar(initials:c.initials,color:c.color,size:54).overlay(alignment:.topTrailing){Image(systemName:"xmark").font(.system(size:11,weight:.bold)).frame(width:22,height:22).background(.gray,in:Circle()).offset(x:3,y:-2)};Text(c.title).font(.caption).lineLimit(1).frame(width:65)}}.buttonStyle(.plain).accessibilityLabel("Remover "+c.title)}}.padding(14)
                                }.scrollIndicators(.hidden).background(accountSheetCard,in:RoundedRectangle(cornerRadius:25))
                            }
                            ForEach(alphabet,id:\.self){key in
                                let rows=shown.filter{letter($0)==key}
                                if !rows.isEmpty{
                                    VStack(alignment:.leading,spacing:9){
                                        AccountSectionLabel(title:key)
                                        AccountCard(sheet:true){ForEach(rows){c in row(c);if c.id != rows.last?.id{AccountDivider(leading:76)}}}
                                    }.id(key)
                                }
                            }
                            if shown.isEmpty{Text("Nenhum contato encontrado").foregroundStyle(pixelMuted).frame(maxWidth:.infinity).padding(18)}
                        }.padding(.horizontal,16).padding(.bottom,22)
                    }.scrollIndicators(.hidden).scrollDismissesKeyboard(.interactively)
                    GeometryReader{geo in
                        VStack(spacing:0){ForEach(alphabet,id:\.self){letter in Button{withAnimation(.easeOut(duration:0.2)){reader.scrollTo(letter,anchor:.top)}}label:{Text(letter).font(.system(size:10,weight:.semibold)).foregroundStyle(accent).frame(width:14,height:min(14,max(7,geo.size.height/CGFloat(alphabet.count))))}.buttonStyle(.plain).accessibilityLabel("Ir para "+letter)}}
                            .frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.trailing)
                    }.frame(width:14).padding(.trailing,1)
                }
            }
        }.background(accountSheetBackground).presentationDetents([.large]).presentationDragIndicator(.hidden).presentationCornerRadius(38)
            .modifier(PixelAccountTabHidden())
            .onAppear{if !initialized{chosen=initial;initialized=true}}
    }
    private func row(_ c:Conversation)->some View{
        Button{if valid.contains(c.id){chosen.remove(c.id)}else if valid.count<256{chosen.insert(c.id)}}label:{
            HStack(spacing:16){
                Avatar(initials:c.initials,color:c.color,size:40)
                VStack(alignment:.leading,spacing:2){Text(c.title).font(.body.weight(.semibold)).lineLimit(1);if let phone=c.phone,!phone.isEmpty{Text(phone).font(.caption).foregroundStyle(pixelMuted).lineLimit(1)}}
                Spacer(minLength:4)
                ZStack{Circle().strokeBorder(valid.contains(c.id) ? accent:pixelMuted,lineWidth:1.5);if valid.contains(c.id){Circle().fill(accent);AccountGlyph(icon:.check,color:.black,size:14)}}.frame(width:22,height:22)
            }.padding(.horizontal,20).frame(minHeight:51).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityAddTraits(valid.contains(c.id) ? .isSelected:[])
    }
}
// A pinned material header must overlay the history rather than occupy
// a separate, opaque VStack row. The actual cards can pass behind the
// status area and controls; a soft lower edge avoids a hard horizontal cut.
private struct BroadcastFooterHeightKey:PreferenceKey{
    static var defaultValue:CGFloat=0
    static func reduce(value:inout CGFloat,nextValue:()->CGFloat){value=max(value,nextValue())}
}
struct PixelPinnedScrollSurface<Header:View,Content:View,Footer:View>:View{
    var header:()->Header
    var content:()->Content
    var footer:()->Footer
    var centerEmpty:Bool
    var hasFooter:Bool
    var headerGap:CGFloat
    var footerBackdrop:Bool
    init(@ViewBuilder header:@escaping ()->Header,@ViewBuilder content:@escaping ()->Content,@ViewBuilder footer:@escaping ()->Footer,centerEmpty:Bool=false,hasFooter:Bool=false,headerGap:CGFloat=12,estimatedHeaderHeight:CGFloat=54,footerBackdrop:Bool=true){
        self.header=header;self.content=content;self.footer=footer;self.centerEmpty=centerEmpty;self.hasFooter=hasFooter;self.headerGap=headerGap;self.footerBackdrop=footerBackdrop
        _headerHeight=State(initialValue:estimatedHeaderHeight)
    }
    @State private var offset:CGFloat=0
    @State private var headerHeight:CGFloat=54
    @State private var footerHeight:CGFloat=0
    var body:some View{
        GeometryReader{geo in
            let top=geo.safeAreaInsets.top
            let bottom=geo.safeAreaInsets.bottom
            let height=geo.size.height
            ZStack(alignment:.top){
                pixelBackground.ignoresSafeArea()
                tracked(ScrollView{
                    VStack(spacing:0){
                        Color.clear.frame(height:top+headerHeight+headerGap)
                            .background{GeometryReader{g in Color.clear.preference(key:PixelOffsetKey.self,value:-g.frame(in:.named("broadcast-scroll")).minY)}}
                        content()
                            .frame(minHeight:centerEmpty ? max(0,height-headerHeight-footerHeight-32):0)
                        // The history draws to the physical lower edge, but the
                        // last row can still scroll completely above the button.
                        Color.clear.frame(height:hasFooter ? max(64,footerHeight)+bottom+16:bottom+16)
                    }
                }.coordinateSpace(name:"broadcast-scroll").scrollIndicators(.hidden)
                    .scrollClipDisabled()
                    .scrollBounceBehavior(.always,axes:.vertical))
                VStack(spacing:0){
                    Color.clear.frame(height:top)
                    header().background{GeometryReader{g in Color.clear.preference(key:AccountHeaderHeightKey.self,value:g.size.height)}}
                }.background{PixelScrollHeaderBackdrop(offset:offset)}
            }
            .overlay(alignment:.bottom){
                if hasFooter {
                    VStack(spacing:0){
                        // Native backdrop material extends to the home indicator.
                        // Only the button intercepts touches; the fade is visual.
                        Color.clear.frame(height:18).allowsHitTesting(false)
                        footer().background{GeometryReader{g in Color.clear.preference(key:BroadcastFooterHeightKey.self,value:g.size.height)}}
                        Color.clear.frame(height:bottom).allowsHitTesting(false)
                    }
                    .background{
                        if footerBackdrop{
                        Rectangle().fill(.ultraThinMaterial)
                            .mask(LinearGradient(stops:[
                                .init(color:.clear,location:0),
                                .init(color:.black,location:0.22),
                                .init(color:.black,location:1)
                            ],startPoint:.top,endPoint:.bottom))
                            .allowsHitTesting(false)
                        }
                    }
                }
            }
            .onPreferenceChange(AccountHeaderHeightKey.self){headerHeight=$0}
            .onPreferenceChange(BroadcastFooterHeightKey.self){footerHeight=$0}
            .ignoresSafeArea(.container,edges:[.top,.bottom])
        }
        .background(pixelBackground.ignoresSafeArea())
        .toolbar(.hidden,for:.navigationBar)
        .toolbar(.hidden,for:.tabBar)
    }
    @ViewBuilder private func tracked<V:View>(_ scroll:V)->some View{
        if #available(iOS 18.0,*) {
            scroll.onScrollGeometryChange(for:CGFloat.self){g in max(0,g.contentOffset.y+g.contentInsets.top)}action:{_,value in offset=value}
        }else{scroll.onPreferenceChange(PixelOffsetKey.self){offset=max(0,$0)}}
    }
}

struct AccountBroadcastView:View{
    @EnvironmentObject private var model:PixelStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.pixelAccent) private var accent
    @State private var new=false
    @State private var route:UUID?
    @State private var pending:UUID?
    @State private var info:UUID?
    @State private var remove:UUID?
    private var items:[Conversation]{model.conversations.filter{$0.isBroadcast && $0.locked != true}}
    var body:some View{
        PixelPinnedScrollSurface(header:{
            AccountHeader(title:"Mensagens de transmissão",action:{dismiss()}){AccountCircleButton(icon:.plus,label:"Nova lista",tint:accent,foreground:pixelAccentActionIconInk){new=true}}
        },content:{
            if items.isEmpty{
                VStack(spacing:12){
                    BroadcastAvatar(size:88);Text("Listas de transmissão").font(.title2.bold())
                    Text("Crie uma lista de destinatários para registrar mensagens de transmissão. Os destinatários não formam um grupo.").font(.body).foregroundStyle(pixelMuted).multilineTextAlignment(.center).padding(.horizontal,26)
                }.frame(maxWidth:.infinity)
            }else{
                    AccountCard{ForEach(items){chat in
                        HStack(spacing:12){
                            Button{route=chat.id}label:{HStack(spacing:12){BroadcastAvatar(size:42);VStack(alignment:.leading,spacing:4){Text(chat.title).font(.body.weight(.semibold)).lineLimit(1);Text("\(model.validBroadcastRecipients(Set(chat.broadcastRecipientIDs ?? [])).count) destinatários").font(.caption).foregroundStyle(pixelMuted)};Spacer(minLength:0)}}.buttonStyle(.plain)
                            Button{info=chat.id}label:{Image(systemName:"info.circle").font(.system(size:22)).foregroundStyle(accent).frame(width:44,height:44)}.buttonStyle(.plain).accessibilityLabel("Dados da lista")
                        }.padding(.horizontal,15).frame(minHeight:58)
                            .contextMenu{Button("Apagar lista",systemImage:"trash",role:.destructive){remove=chat.id}}
                        if chat.id != items.last?.id{AccountDivider(leading:70)}
                    }}.padding(.horizontal,16).padding(.top,4)
            }
        },footer:{
            AccountPrimaryButton(title:"Nova lista"){new=true}.padding(.horizontal,16).padding(.bottom,16)
        },centerEmpty:items.isEmpty,hasFooter:true,footerBackdrop:false)
            .modifier(PixelAccountTabHidden())
            .sheet(isPresented:$new,onDismiss:{if let pending{route=pending;self.pending=nil}}){BroadcastRecipientPicker{ids in pending=model.createBroadcast(ids)}}
            .navigationDestination(item:$route){ChatView(id:$0).modifier(PixelAccountTabHidden())}
            .navigationDestination(item:$info){BroadcastDetailView(id:$0)}
            .confirmationDialog("Apagar lista de transmissão?",isPresented:Binding(get:{remove != nil},set:{if !$0{remove=nil}}),titleVisibility:.visible){
                Button("Apagar",role:.destructive){if let remove{model.deleteConversation(remove)};remove=nil}
                Button("Cancelar",role:.cancel){remove=nil}
            }message:{Text("Somente a lista e seu histórico local serão apagados.")}
    }
}

struct BroadcastDetailView:View{
    let id:UUID
    @EnvironmentObject private var model:PixelStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.pixelAccent) private var accent
    @State private var editing=false
    @State private var rename=false
    @State private var name=""
    @State private var remove=false
    private var chat:Conversation?{model.chat(id)}
    private var people:[Conversation]{model.validBroadcastRecipients(Set(chat?.broadcastRecipientIDs ?? [])).compactMap{model.chat($0)}}
    var body:some View{
        PixelPinnedScrollSurface(header:{
            AccountHeader(title:"Dados da lista de transmissão",action:{dismiss()}){EmptyView()}
        },content:{
                VStack(spacing:20){
                    VStack(spacing:9){
                        BroadcastAvatar(size:88)
                        Button{ name=chat?.title ?? "";rename=true }label:{HStack(spacing:8){Text(chat?.title ?? "Lista").font(.title2.bold());AccountGlyph(icon:.pencil,color:accent,size:18)}}.buttonStyle(.plain)
                        Text("\(people.count) destinatários").font(.subheadline).foregroundStyle(pixelMuted)
                    }.padding(.top,22)
                    AccountCard{Button{name=chat?.title ?? "";rename=true}label:{AccountRow(title:"Nome da lista",value:chat?.title)}.buttonStyle(.plain)}
                    VStack(alignment:.leading,spacing:9){
                        HStack{AccountSectionLabel(title:"Destinatários");Spacer();Button("Editar lista"){editing=true}.foregroundStyle(accent).padding(.trailing,17)}
                        AccountCard{
                            ForEach(people){c in HStack(spacing:14){Avatar(initials:c.initials,color:c.color,size:40);Text(c.title).font(.body);Spacer()}.padding(.horizontal,20).frame(minHeight:51);if c.id != people.last?.id{AccountDivider(leading:72)}}
                            if people.isEmpty{AccountNote(text:"Nenhum destinatário disponível.")}
                            AccountDivider()
                            Button{editing=true}label:{AccountRow(title:"Editar destinatários",icon:.people,color:accent)}.buttonStyle(.plain)
                        }
                    }
                    AccountNote(text:"Mensagens de transmissão são individuais quando conectadas ao serviço. Nenhuma entrega real está disponível nesta versão.",centered:true)
                    AccountCard{Button{remove=true}label:{AccountRow(title:"Apagar lista de transmissão",icon:.trash,arrow:false,color:.red)}.buttonStyle(.plain)}
                }.padding(16)
        },footer:{EmptyView()})
            .modifier(PixelAccountTabHidden())
            .sheet(isPresented:$editing){BroadcastRecipientPicker(initial:Set(chat?.broadcastRecipientIDs ?? []),editing:true){model.updateBroadcast(id,recipients:$0)}}
            .alert("Nome da lista",isPresented:$rename){TextField("Nome",text:$name);Button("Salvar"){model.updateName(id,name:name)}.disabled(name.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty);Button("Cancelar",role:.cancel){}}message:{Text("Somente você verá o nome desta lista.")}
            .confirmationDialog("Apagar lista de transmissão?",isPresented:$remove,titleVisibility:.visible){Button("Apagar",role:.destructive){model.deleteConversation(id);dismiss()};Button("Cancelar",role:.cancel){}}message:{Text("Os contatos e suas conversas individuais permanecerão salvos.")}
            .onChange(of:chat == nil){_,empty in if empty{dismiss()}}
    }
}
