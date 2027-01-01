import SwiftUI

struct NewConversationView:View {
    @Environment(\.pixelAccent) private var pixelGreen
    
    @EnvironmentObject private var model:PixelStore
    @Environment(\.dismiss) private var dismiss
    var onChoose:(UUID)->Void = {_ in}
    @State private var search=""
    @State private var scrollOffset:CGFloat=0
    @State private var headerHeight:CGFloat=114
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var creating=false
    @State private var groupCreation=false
    @State private var eventCreation=false
    @State private var transmissionCreation=false
    @State private var pendingBroadcast:UUID?
    @AppStorage("pixel.events.local") private var eventData=Data()
    @State private var notice:String?=nil
    @State private var openedNotice=false
    private var contacts:[Conversation]{model.conversations.filter{!$0.isUnknownSender && !$0.isBroadcast && (search.isEmpty || $0.title.localizedCaseInsensitiveContains(search) || ($0.phone?.localizedCaseInsensitiveContains(search) ?? false) || ($0.username?.localizedCaseInsensitiveContains(search.replacingOccurrences(of:"@",with:"")) ?? false))}.sorted{$0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending}}
    var body:some View{
        GeometryReader{geo in
            ScrollViewReader{reader in
                ZStack(alignment:.top){
                    ScrollView{
                        VStack(alignment:.leading,spacing:0){
                            Color.clear.frame(height:headerHeight)
                                .background{GeometryReader{g in
                                    Color.clear.preference(key:PixelOffsetKey.self,
                                        value:-g.frame(in:.named("new-conversation-scroll")).minY)
                                }}
                            contactContent
                        }
                    }
                    .coordinateSpace(name:"new-conversation-scroll")
                    .scrollIndicators(.hidden)
                    .scrollDismissesKeyboard(.interactively)
                    .modifier(PixelAccountScrollTracking(offset:$scrollOffset))
                    alphabetIndex(reader:reader,viewportHeight:geo.size.height)
                        .frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.trailing)
                        .padding(.top,headerHeight)
                        .padding(.trailing,1)
                    fixedHeader
                        .background{PixelScrollHeaderBackdrop(offset:scrollOffset,base:pixelSurface(0.09))}
                        .background{GeometryReader{g in
                            Color.clear.preference(key:PixelNewConversationHeaderHeightKey.self,value:g.size.height)
                        }}
                        .zIndex(1)
                }
                .onPreferenceChange(PixelNewConversationHeaderHeightKey.self){height in
                    if height>0,abs(headerHeight-height)>0.5{headerHeight=height}
                }
            }
        }
        .background(pixelSurface(0.09)).presentationDragIndicator(.hidden).presentationDetents([.large])
            .sheet(isPresented:$groupCreation){GroupCreationDemo{ id in groupCreation=false;onChoose(id);dismiss() }}
            .sheet(isPresented:$eventCreation){AccountEventEditor{event in var events=(try? JSONDecoder().decode([LocalPixelEvent].self,from:eventData)) ?? [];events.append(event);if let d=try? JSONEncoder().encode(events){eventData=d};eventCreation=false}}
            .sheet(isPresented:$transmissionCreation,onDismiss:{if let id=pendingBroadcast{pendingBroadcast=nil;onChoose(id);dismiss()}}){BroadcastRecipientPicker{ids in pendingBroadcast=model.createBroadcast(ids)}}
            .sheet(isPresented:$creating){NewContactForm(initialName:search){id in creating=false;onChoose(id);dismiss()}}
            .alert(notice ?? "Recurso",isPresented:$openedNotice){Button("OK",role:.cancel){}}message:{Text("Este recurso ainda não está conectado ao servidor.")}}
    private var fixedHeader:some View{
        VStack(spacing:0){
            ZStack{
                Text("Nova conversa").font(.system(size:17,weight:.semibold))
                HStack{Spacer();PixelRoundButton(icon:"xmark",glyph:25,label:"Fechar"){dismiss()}}
            }
            .padding(.horizontal,16).padding(.vertical,14)
            PixelSearchField(text:$search,placeholder:"Nome, telefone ou @nomedeusuario",glass:true)
                .padding(.horizontal,16).padding(.bottom,12)
        }
        .frame(maxWidth:.infinity)
    }
    private var contactContent:some View{
        VStack(alignment:.leading,spacing:16){
            if search.isEmpty{
                VStack(spacing:0){
                    option("Novo grupo",icon:"person.2",action:{startCreate(true)})
                    line
                    option("Novo contato",icon:"person.badge.plus",action:{startCreate(false)})
                    line
                    option("Nova transmissão",icon:"bubble.left.and.exclamationmark.bubble.right",action:{transmissionCreation=true})
                    line
                    option("Novo evento",icon:"calendar",action:{eventCreation=true})
                }
                .background(accountSheetCard,in:RoundedRectangle(cornerRadius:25))
                Text("Contatos frequentes").font(.system(size:17,weight:.semibold))
                    .foregroundStyle(pixelMuted).padding(.horizontal,20).padding(.top,10)
            }
            if contacts.isEmpty{
                ContentUnavailableView("Nenhum contato",systemImage:"person.crop.circle.badge.questionmark")
            }else{
                VStack(spacing:0){
                    ForEach(contacts){c in
                        Button{onChoose(c.id);dismiss()}label:{
                            HStack(spacing:16){
                                Avatar(initials:c.initials,color:c.color,size:40,photoJPEG:c.groupPreferences?.photoJPEG)
                                VStack(alignment:.leading,spacing:3){
                                    Text(c.title).font(.system(size:17)).foregroundStyle(pixelInk)
                                    if let phone=c.phone{Text(phone).font(.system(size:13)).foregroundStyle(pixelMuted)}
                                }
                                Spacer()
                            }
                            .padding(.horizontal,20).frame(height:52).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain).id(c.id)
                        if c.id != contacts.last?.id{line}
                    }
                }
                .background(accountSheetCard,in:RoundedRectangle(cornerRadius:25))
            }
        }
        .padding(.horizontal,16).padding(.bottom,25)
    }
    private func alphabetIndex(reader:ScrollViewProxy,viewportHeight:CGFloat)->some View{
        VStack(spacing:1){
            ForEach(Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ#"),id:\.self){letter in
                Button{
                    if let c=contacts.first(where:{$0.title.uppercased().hasPrefix(String(letter))}){
                        // Account for the pinned overlay so the row is not
                        // scrolled behind the translucent search/header.
                        let y=min(1,max(0,headerHeight/max(1,viewportHeight-52)))
                        withAnimation(reduceMotion ? nil:.easeOut(duration:0.2)){
                            reader.scrollTo(c.id,anchor:UnitPoint(x:0.5,y:y))
                        }
                    }
                }label:{
                    Text(String(letter)).font(.system(size:10,weight:.semibold))
                        .foregroundStyle(pixelGreen).frame(width:14,height:12)
                }.buttonStyle(.plain)
            }
        }
    }
    private var line:some View{Rectangle().fill(pixelInk.opacity(0.10)).frame(height:0.5).padding(.leading,76).padding(.trailing,16)}
    private func option(_ name:String,icon:String,subtitle:String?=nil,action:@escaping()->Void)->some View{Button(action:action){HStack(spacing:20){Group{if name=="Nova transmissão"{AccountGlyph(icon:.broadcast,color:pixelGreen,size:25)}else{Image(systemName:icon).font(.system(size:23,weight:.light)).foregroundStyle(pixelGreen)}}.frame(width:36);VStack(alignment:.leading,spacing:3){Text(name).font(.system(size:17)).foregroundStyle(pixelInk);if let subtitle{Text(subtitle).font(.system(size:13)).foregroundStyle(pixelMuted).lineLimit(2)}};Spacer()}.padding(.horizontal,20).frame(minHeight:51).contentShape(Rectangle())}.buttonStyle(.plain)}
    private func startCreate(_ isGroup:Bool){if isGroup{groupCreation=true}else{creating=true}}
    private func showNotice(_ label:String){notice=label;openedNotice=true}
}


private struct PixelNewConversationHeaderHeightKey:PreferenceKey{
    static var defaultValue:CGFloat=114
    static func reduce(value:inout CGFloat,nextValue:()->CGFloat){value=nextValue()}
}
