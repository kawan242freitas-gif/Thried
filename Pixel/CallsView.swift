import SwiftUI
import Combine

// All records, appointments and dialing controls are local demonstrations.
enum PixelCallKind:String,Codable,CaseIterable,Hashable {case voice="Ligação de voz",video="Ligação de vídeo";var icon:String{self == .voice ? "phone":"video"}}
private enum CallDirection:String,Codable,Hashable {case outgoing="Efetuada",incoming="Recebida",missed="Perdida"}
private struct DemoCall:Identifiable,Codable,Hashable {
    var id=UUID();var contactID:UUID?;var display:String;var initials:String;var color:Int;var direction:CallDirection;var kind:PixelCallKind = .voice;var day:String;var time:String;var detail:String
    var symbol:String {direction == .outgoing ? "phone.arrow.up.right":"phone.arrow.down.left"}
    var summary:String {direction.rawValue + " · " + (kind == .voice ? "Voz":"Vídeo")}
    // Old records did not keep the participants of multi-person calls.
    // Keep the primary contact ID and the complete list for new local history.
    var participantIDs:[UUID]?=nil
    private var legacyExtraCount:Int? {
        guard let r=display.range(of:" e mais ",options:.backwards),
              let count=Int(display[r.upperBound...]),count>0 else{return nil}
        return count
    }
    @MainActor func primaryContact(in model:PixelStore)->Conversation? {
        if let id=contactID ?? participantIDs?.first,
           let c=model.chat(id),c.isPerson,!c.title.hasPrefix("Minhas notas"){return c}
        // Recover only a unique exact identity from older local history; never
        // create a chat or choose an ambiguous contact just by a partial name.
        let name:String
        if let n=legacyExtraCount {name=String(display.dropLast(" e mais \(n)".count))}
        else{name=display}
        let candidates=model.conversations.filter{
            $0.isPerson && !$0.title.hasPrefix("Minhas notas") &&
            $0.title==name && $0.initials==initials && $0.color==color
        }
        return candidates.count==1 ? candidates.first:nil
    }
    @MainActor func resolved(in model:PixelStore)->DemoCall {
        guard let contact=primaryContact(in:model) else{return self}
        var result=self
        let extra=participantIDs.map{max(0,$0.count-1)} ?? legacyExtraCount ?? 0
        result.contactID=contact.id
        result.display=extra>0 ? "\(contact.title) e mais \(extra)" : contact.title
        result.initials=contact.initials;result.color=contact.color
        return result
    }
}
struct PixelScheduledCall:Identifiable,Codable,Equatable {
    var id=UUID();var title:String;var detail:String;var start:Date;var end:Date;var kind:PixelCallKind;var approval:Bool;var reminder:String;var organizer:String;var cover:Int?;var coverPhoto:Data?=nil
}
private enum CallRoute:Hashable {case detail(DemoCall),scheduled,favorites}
private enum CallSheet:String,Identifiable {case newCall,directCall,schedule,keypad,favorites;var id:String{rawValue}}
private struct CallControlGlyph:View {
    let icon:String
    var color:Color = pixelInk
    var size:CGFloat = 24
    var body:some View{
        if icon=="dialpad"{Canvas{g,b in let unit=b.width/24;for row in 0..<3{for col in 0..<3{let x=(4.5+CGFloat(col)*7.5)*unit,y=(4.5+CGFloat(row)*7.5)*unit;g.stroke(Path(ellipseIn:CGRect(x:x-2.3*unit,y:y-2.3*unit,width:4.6*unit,height:4.6*unit)),with:.color(color),lineWidth:1.55*unit)}}}.frame(width:size,height:size)}
        else if icon=="calendar"{Canvas{g,b in let u=b.width/24;g.stroke(Path(roundedRect:CGRect(x:2*u,y:3*u,width:20*u,height:18*u),cornerRadius:2.4*u),with:.color(color),lineWidth:1.65*u);g.fill(Path(CGRect(x:2.8*u,y:4*u,width:18.4*u,height:3.2*u)),with:.color(color));for r in 0..<3{for c in 0..<4{g.fill(Path(ellipseIn:CGRect(x:(5.8+CGFloat(c)*4)*u,y:(10+CGFloat(r)*3.5)*u,width:1.55*u,height:1.55*u)),with:.color(color))}}}.frame(width:size,height:size)}
        else if icon=="heart"{Image(systemName:"heart").font(.system(size:size,weight:.regular)).foregroundStyle(color)}
        else{Image(systemName:icon).font(.system(size:size,weight:.regular)).foregroundStyle(color)}
    }
}
private struct CallsScrollOffsetKey:PreferenceKey {
    static var defaultValue:CGFloat?=nil
    static func reduce(value:inout CGFloat?,nextValue:()->CGFloat?){
        if let next=nextValue(){value=next}
    }
}
private struct CallsScrollTracking:ViewModifier {
    @Binding var offset:CGFloat
    @ViewBuilder func body(content:Content)->some View {
        if #available(iOS 18.0,*) {
            content.onScrollGeometryChange(for:CGFloat.self){geometry in
                max(0,geometry.contentOffset.y+geometry.contentInsets.top)
            }action:{_,value in offset=value}
        }else{
            content.onPreferenceChange(CallsScrollOffsetKey.self){value in
                if let value{offset=max(0,value)}
            }
        }
    }
}
struct CallsView:View {
    @Environment(\.pixelAccent) private var pixelGreen
    
    @EnvironmentObject private var model:PixelStore
    @AppStorage("pixel.calls.history.demo") private var historyData=Data()
    @AppStorage("pixel.calls.scheduled.demo") private var scheduledData=Data()
    @State private var history:[DemoCall]=[]
    @State private var offset:CGFloat=0
    @FocusState private var rootSearchFocused:Bool
    @State private var search=""
    @State private var menu=false
    @State private var selecting=false
    @State private var selection=Set<UUID>()
    @State private var sheet:CallSheet?
    @State private var route:CallRoute?
    @StateObject private var tabBarIntent=PixelTabBarIntent()
    @State private var rootReturning=false
    private var rootBarBlocked:Bool{selecting || rootSearchFocused || !search.isEmpty || sheet != nil || activeCall != nil}
    @State private var activeCall:DemoCall?
    @State private var deleteConfirm=false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    // The reference has about 8 pt more breathing room between the large
    // title and the search field. Include that space in the search's scroll
    // travel so the compact title still begins after search has receded.
    private let titleSearchGap:CGFloat=8
    private var compact:CGFloat{min(1,max(0,(offset-PixelSearchCollapseGeometry.travel-titleSearchGap)/54))}
    private var matches:[DemoCall]{history.map{$0.resolved(in:model)}.filter{call in
        let contact=call.contactID.flatMap{model.chat($0)}
        return search.isEmpty || call.display.localizedCaseInsensitiveContains(search) || (contact?.phone ?? "").localizedCaseInsensitiveContains(search) || (contact?.username ?? "").localizedCaseInsensitiveContains(search)
    }}
    private var allVisibleSelected:Bool {!matches.isEmpty && Set(matches.map(\.id)).isSubset(of:selection)}
    private var favorites:[Conversation]{model.conversations.filter{$0.favorite && !$0.isBroadcast && !$0.title.hasPrefix("Minhas notas")}}
    var body:some View{
        GeometryReader{geo in let top=geo.safeAreaInsets.top
            ZStack(alignment:.top){
                pixelBackground.ignoresSafeArea()
                ScrollView{
                    VStack(alignment:.leading,spacing:0){
                        // At offset 0 search is fully visible beneath the large title.
                        // Preserve native scroll; snap only within the search capsule travel.
                        Color.clear.frame(height:top+106+titleSearchGap).background{
                            GeometryReader{g in Color.clear.preference(key:CallsScrollOffsetKey.self,value:-g.frame(in:.named("calls-scroll")).minY)}
                        }
                        PixelSearchField(text:$search,placeholder:"Nome, telefone ou @nomedeusuario",scrollOffset:offset).focused($rootSearchFocused).padding(.horizontal,16)
                        if !selecting {
                            shortcuts.padding(.top,12).padding(.bottom,32)
                            if !favorites.isEmpty{favoriteBar.padding(.bottom,24)}
                        }
                        Text("Ligações recentes").font(.system(size:22,weight:.bold)).padding(.horizontal,16).padding(.bottom,10)
                        if matches.isEmpty{ContentUnavailableView("Nenhuma ligação",systemImage:"phone").padding(.vertical,40)}
                        ForEach(matches){call in callRow(call);Rectangle().fill(pixelDivider).frame(height:0.5).padding(.leading,72).padding(.trailing,16)}
                        Spacer(minLength:!selecting && (rootSearchFocused || !search.isEmpty) ? 32 : 105)
                    }.frame(minHeight:geo.size.height+top+155,alignment:.top)
                }.coordinateSpace(name:"calls-scroll")
                    .scrollIndicators(.hidden).scrollBounceBehavior(.always,axes:.vertical)
                    .modifier(CallsScrollTracking(offset:$offset))
                    .modifier(PixelSearchSnapScroll(enabled:!selecting))
                header(top:top)
                if selecting{VStack{Spacer();HStack{Button(allVisibleSelected ? "Desmarcar tudo":"Selecionar tudo"){if allVisibleSelected{selection.subtract(matches.map(\.id))}else{selection.formUnion(matches.map(\.id))}}.foregroundStyle(pixelGreen).padding(.horizontal,14).frame(minHeight:44).pixelGlass(Capsule()).disabled(matches.isEmpty);Spacer();PixelRoundButton(icon:"trash",color:selection.isEmpty ? pixelMuted:.red,label:"Apagar ligações selecionadas"){if !selection.isEmpty{deleteConfirm=true}}.disabled(selection.isEmpty)}.padding(16)}}
                if menu { Color.black.opacity(0.002).ignoresSafeArea().onTapGesture{menu=false}.zIndex(9) }
                if !selecting {
                    PixelGlassMorphMenu(expanded:$menu,menuWidth:252,menuHeight:136) {
                        VStack(spacing:0){menuRow("Selecionar ligações","checkmark.circle"){selecting=true;menu=false};menuRow("Ligações programadas","calendar"){route = .scheduled;menu=false}}.padding(.vertical,6)
                    }.padding(.top,top+1).padding(.leading,16).frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.topLeading).zIndex(10)
                }
            }.ignoresSafeArea(edges:.top)
        }.toolbar(.hidden,for:.navigationBar).toolbarBackground(.hidden,for:.tabBar).background(PixelAccountTabBarAnchor(intent:tabBarIntent,rootVisible:!rootBarBlocked && route==nil,allowReturn:!rootBarBlocked,returning:$rootReturning).frame(width:0,height:0))
        .toolbar(rootBarBlocked || (route != nil && !rootReturning) ? .hidden:.visible,for:.tabBar).onAppear{loadHistory()}
        .navigationDestination(item:$route){r in
            switch r{
            case .detail(let call):CallDetailsDemo(call:call,onCall:{kind in startCall(contact:call,kind:kind)})
            case .scheduled:ScheduledCallsDemo()
            case .favorites:CallFavoritesDemo(onCall:{c,k in startCall(contact:record(c),kind:k)})
            }
        }.sheet(item:$sheet){s in
            switch s{
            case .newCall,.directCall:CallContactPickerDemo(fullOptions:s == .newCall,mode:.call,initial:[]){people,kind in
                if let p=people.first{
                    var c=record(p)
                    c.participantIDs=people.map(\.id)
                    if people.count>1{c.display="\(p.title) e mais \(people.count-1)"}
                    sheet=nil
                    DispatchQueue.main.asyncAfter(deadline:.now()+0.35){startCall(contact:c,kind:kind)}
                }
            }
            case .schedule:ScheduleCallDemo{appendScheduled($0)}
            case .keypad:CallKeypadDemo{number in var c=DemoCall(contactID:nil,display:number,initials:"#",color:2,direction:.outgoing,day:"Hoje",time:Date().formatted(date:.omitted,time:.shortened),detail:"Ligação de voz simulada");c.kind = .voice;sheet=nil;DispatchQueue.main.asyncAfter(deadline:.now()+0.35){startCall(contact:c,kind:.voice)}}
            case .favorites:CallContactPickerDemo(fullOptions:false,mode:.favorite,initial:Set(favorites.map(\.id))){people,_ in
                let ids=Set(people.map(\.id));for c in model.conversations where !c.title.hasPrefix("Minhas notas"){if c.favorite != ids.contains(c.id){model.toggleFavorite(c.id)}};sheet=nil
            }
            }
        }.fullScreenCover(item:$activeCall){c in CallInProgressDemo(call:c)}
        .confirmationDialog("Apagar ligações selecionadas?",isPresented:$deleteConfirm,titleVisibility:.visible){Button("Apagar",role:.destructive){history.removeAll{selection.contains($0.id)};saveHistory();selection.removeAll();selecting=false};Button("Cancelar",role:.cancel){}}
    }
    private func header(top:CGFloat)->some View{
        VStack(spacing:0){
            HStack{
                if selecting{PixelRoundButton(icon:"checkmark",color:pixelAccentActionIconInk,tint:pixelGreen,label:"Concluir seleção"){selecting=false;selection.removeAll()}}
                else{Color.clear.frame(width:44,height:44).accessibilityHidden(true)}
                Spacer();if !selecting{PixelRoundButton(icon:"plus",glyph:28,color:pixelAccentActionIconInk,tint:pixelGreen,label:"Nova ligação"){sheet = .newCall}}
            }.overlay{Text(selecting ? "\(selection.count) selecionadas":"Ligações").font(.system(size:17,weight:.semibold)).opacity(compact).allowsHitTesting(false)}.padding(.horizontal,16).frame(height:44)
            Text(selecting ? "\(selection.count) selecionadas":"Ligações").font(.system(size:34,weight:.bold)).lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth:.infinity,alignment:.leading).padding(.horizontal,16).padding(.top,18).opacity(1-compact).offset(y:-compact*42)
        }.padding(.top,top+1).frame(height:top+106-compact*54,alignment:.top).clipped().background{PixelHeaderBackdropSurface(progress:Double(compact),base:pixelBackground)}
    }
    private var shortcuts:some View{HStack(spacing:0){
        shortcut("Ligar","phone"){sheet = .directCall}
        shortcut("Programar","calendar"){sheet = .schedule}
        shortcut("Teclado","dialpad"){sheet = .keypad}
        shortcut("Favoritos","heart"){if favorites.isEmpty{sheet = .favorites}else{route = .favorites}}
    }.padding(.horizontal,10)}
    private func shortcut(_ title:String,_ icon:String,action:@escaping()->Void)->some View{Button(action:action){VStack(spacing:8){CallControlGlyph(icon:icon,size:24).frame(width:56,height:56).background(pixelSurface(0.13),in:Circle());Text(title).font(.system(size:13)).foregroundStyle(pixelMuted)}.frame(maxWidth:.infinity)}.buttonStyle(.plain)}
    private var favoriteBar:some View{VStack(alignment:.leading,spacing:10){HStack{Text("Favoritos").font(.system(size:22,weight:.bold));Spacer();Button("Editar"){sheet = .favorites}.foregroundStyle(pixelGreen)}.padding(.horizontal,16);ForEach(favorites){c in HStack(spacing:12){Avatar(initials:c.initials,color:c.color,size:40);Text(c.title).font(.system(size:17));Spacer();Button{startCall(contact:record(c),kind:.voice)}label:{CallControlGlyph(icon:"phone").frame(width:44,height:44).contentShape(Rectangle())}.accessibilityLabel("Ligação de voz");Button{startCall(contact:record(c),kind:.video)}label:{CallControlGlyph(icon:"video").frame(width:44,height:44).contentShape(Rectangle())}.accessibilityLabel("Ligação de vídeo")}.buttonStyle(.plain).padding(.horizontal,16).frame(height:50)}}}
    private func callRow(_ call:DemoCall)->some View{
        HStack(spacing:8){
            Button{
                if selecting {
                    if selection.contains(call.id){selection.remove(call.id)}else{selection.insert(call.id)}
                }else{startCall(contact:call,kind:call.kind)}
            }label:{
                HStack(spacing:12){
                    if selecting{
                        Image(systemName:selection.contains(call.id) ? "checkmark.circle.fill":"circle")
                            .font(.system(size:22))
                            .foregroundStyle(selection.contains(call.id) ? pixelGreen:pixelMuted)
                            .frame(width:30,height:44).accessibilityHidden(true)
                    }
                    Avatar(initials:call.initials,color:call.color,size:40)
                    VStack(alignment:.leading,spacing:3){
                        Text(call.display).font(.system(size:17)).foregroundStyle(call.direction == .missed ? Color(red:1,green:0.28,blue:0.37):.primary).lineLimit(2)
                        HStack(spacing:5){
                            Image(systemName:call.symbol).font(.system(size:14,weight:.medium)).accessibilityHidden(true)
                            Text(call.summary).font(.system(size:15)).lineLimit(2)
                        }.foregroundStyle(pixelMuted)
                    }
                    Spacer(minLength:4)
                    Text(call.day=="Hoje" ? call.time:call.day).font(.system(size:15)).foregroundStyle(pixelMuted).lineLimit(1).minimumScaleFactor(0.8)
                }.frame(minHeight:57).contentShape(Rectangle())
            }.buttonStyle(.plain)
            .accessibilityLabel(call.display+", "+call.summary)
            .accessibilityValue(selecting ? (selection.contains(call.id) ? "Selecionada":"Não selecionada"):(call.day=="Hoje" ? call.time:call.day))
            if !selecting{
                Button{route = .detail(call)}label:{
                    Image(systemName:"info.circle").font(.system(size:24,weight:.regular)).frame(width:44,height:44).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityLabel("Dados da ligação de "+call.display)
            }
        }
        .padding(.horizontal,16)
        .padding(.vertical,2)
        .background(selecting && selection.contains(call.id) ? Color.primary.opacity(0.08):Color.clear)
    }
    private func menuRow(_ name:String,_ icon:String,action:@escaping()->Void)->some View{Button(action:action){HStack(spacing:12){CallControlGlyph(icon:icon,size:21).frame(width:34);Text(name).font(.system(size:17));Spacer()}.padding(.horizontal,20).frame(minHeight:52)}.buttonStyle(.plain)}
    private func record(_ c:Conversation)->DemoCall{DemoCall(contactID:model.chat(c.id) == nil ? nil:c.id,display:c.title,initials:c.initials,color:c.color,direction:.outgoing,day:"Hoje",time:Date().formatted(date:.omitted,time:.shortened),detail:"Ligação de voz simulada")}
    private func startCall(contact:DemoCall,kind:PixelCallKind){var c=contact.resolved(in:model);c.id=UUID();c.kind=kind;c.direction = .outgoing;c.day="Hoje";c.time=Date().formatted(date:.omitted,time:.shortened);c.detail=kind.rawValue+" simulada";history.insert(c,at:0);saveHistory();activeCall=c}
    private func saveHistory(){if let d=try? JSONEncoder().encode(history){historyData=d}}
    private func loadHistory(){
        if let d=try? JSONDecoder().decode([DemoCall].self,from:historyData){
            history=d.map{$0.resolved(in:model)}
            if history != d{saveHistory()};return
        }
        let contacts=model.conversations.filter{$0.isPerson && !$0.title.hasPrefix("Minhas notas")}
        guard !contacts.isEmpty else{return}
        let days=["Hoje","Ontem","sexta-feira","sexta-feira","sexta-feira","quarta-feira","quarta-feira","terça-feira","segunda-feira"]
        history=days.enumerated().map{i,day in var c=record(contacts[[0,1,2,2,1,0,1,3,4][i]%contacts.count]);c.day=day;c.time=i==0 ? "12:51":"14:30";c.direction=i==3 || i==6 ? .missed:i==7 ? .incoming:.outgoing;c.kind=(i==2 || i==5) ? .video:.voice;c.detail=i==0 ? "Ligação de voz recusada":c.kind.rawValue+" "+c.direction.rawValue.lowercased();return c};saveHistory()
    }
    private func appendScheduled(_ value:PixelScheduledCall){var list=(try? JSONDecoder().decode([PixelScheduledCall].self,from:scheduledData)) ?? [];list.append(value);if let d=try? JSONEncoder().encode(list){scheduledData=d};sheet=nil;DispatchQueue.main.asyncAfter(deadline:.now()+0.35){route = .scheduled}}
}

private enum CallPickerMode {case call,favorite}
private enum CallPickerSub:String,Identifiable{case link,keypad,schedule,contact;var id:String{rawValue}}
private struct CallContactPickerDemo:View {
    @Environment(\.pixelAccent) private var pixelGreen
    
    @EnvironmentObject private var model:PixelStore
    @Environment(\.dismiss) private var dismiss
    @AppStorage("pixel.calls.scheduled.demo") private var scheduleData=Data()
    var fullOptions:Bool
    var mode:CallPickerMode
    var initial:Set<UUID>
    var onChoose:([Conversation],PixelCallKind)->Void
    @State private var search=""
    @State private var picked=Set<UUID>()
    @State private var sub:CallPickerSub?
    @State private var info=false
    @State private var active:DemoCall?
    private var contacts:[Conversation]{model.conversations.filter{!$0.isBroadcast && !$0.isUnknownSender && !$0.title.hasPrefix("Minhas notas") && (mode == .favorite || !$0.group) && (search.isEmpty || $0.title.localizedCaseInsensitiveContains(search) || ($0.phone ?? "").localizedCaseInsensitiveContains(search) || ($0.username ?? "").localizedCaseInsensitiveContains(search))}}
    private var letters:[String]{Array(Set(contacts.map{String($0.title.prefix(1)).uppercased()})).sorted()}
    private var frequent:[Conversation]{Array(contacts.prefix(mode == .favorite ? 4:7))}
    private var selectedPeople:[Conversation]{model.conversations.filter{picked.contains($0.id)}}
    var body:some View{
        VStack(spacing:0){
            ZStack{VStack(spacing:2){Text(mode == .favorite ? "Adicionar favoritos":"Nova ligação").font(.system(size:17,weight:.semibold));if mode == .call{Text("\(picked.count)/31").font(.system(size:11))}};HStack{PixelRoundButton(icon:"xmark",glyph:25,label:"Fechar"){dismiss()};Spacer();if mode == .favorite{PixelRoundButton(icon:"checkmark",color:.black,tint:picked.isEmpty ? .gray:pixelGreen,useAccentIconInk:!picked.isEmpty,label:"Concluir"){onChoose(selectedPeople,.voice);dismiss()}}else if !picked.isEmpty{PixelRoundButton(icon:"phone",glyph:20,color:pixelAccentActionIconInk,tint:pixelGreen,label:"Ligação de voz"){onChoose(selectedPeople,.voice);dismiss()};PixelRoundButton(icon:"video",glyph:20,color:pixelAccentActionIconInk,tint:pixelGreen,label:"Ligação de vídeo"){onChoose(selectedPeople,.video);dismiss()}}}}.padding(.horizontal,16).padding(.vertical,14)
            PixelSearchField(text:$search,placeholder:"Nome, telefone ou @nomedeusuario",glass:true).padding(.horizontal,16).padding(.bottom,12)
            if !picked.isEmpty && mode == .call{ScrollView(.horizontal){HStack(spacing:12){ForEach(selectedPeople){c in Button{picked.remove(c.id)}label:{VStack{Avatar(initials:c.initials,color:c.color,size:43).overlay(alignment:.topTrailing){Image(systemName:"xmark.circle.fill").foregroundStyle(.white).background(.black,in:Circle())};Text(c.title).font(.caption).lineLimit(1).frame(width:58)}}.buttonStyle(.plain)}}.padding(.horizontal,16)}.scrollIndicators(.hidden).padding(.bottom,12)}
            ScrollViewReader{reader in ZStack(alignment:.trailing){
                ScrollView{VStack(alignment:.leading,spacing:24){
                    if search.isEmpty{
                        if mode == .favorite{Text("Adicione quantas pessoas ou grupos quiser. Só você pode ver quem está incluído nas suas listas.").font(.system(size:14)).foregroundStyle(pixelMuted).multilineTextAlignment(.center).padding(18).frame(maxWidth:.infinity).background(pixelSurface(0.14),in:RoundedRectangle(cornerRadius:25))}
                        else{
                            AccountCard(sheet:true){option("Novo link de ligação","link"){sub = .link};AccountDivider(leading:76);if fullOptions{option("Ligar para um telefone","dialpad"){sub = .keypad};AccountDivider(leading:76)};option("Novo contato","person.badge.plus"){sub = .contact};if fullOptions{AccountDivider(leading:76);option("Programar ligação","calendar"){sub = .schedule}}}
                            Button{info=true}label:{HStack(alignment:.top,spacing:22){Image(systemName:"exclamationmark.triangle").font(.system(size:29)).foregroundStyle(.yellow);VStack(alignment:.leading,spacing:3){Text("Para maior segurança, os contatos desta prévia são fictícios.").font(.system(size:15));Text("Saiba mais").font(.system(size:15,weight:.semibold)).foregroundStyle(pixelGreen)};Spacer(minLength:0)}.padding(18).background(pixelSurface(0.14),in:RoundedRectangle(cornerRadius:25))}.buttonStyle(.plain)
                        }
                        if !frequent.isEmpty{section("Contatos frequentes",people:frequent)}
                    }
                    ForEach(letters,id:\.self){letter in section(letter,people:contacts.filter{String($0.title.prefix(1)).uppercased()==letter}).id(letter)}
                    if contacts.isEmpty{ContentUnavailableView("Nenhum contato",systemImage:"person.crop.circle")}
                }.padding(.horizontal,16).padding(.bottom,30)}.scrollIndicators(.hidden)
                VStack(spacing:0){ForEach(Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ#"),id:\.self){char in Button{withAnimation(.easeOut(duration:0.2)){reader.scrollTo(String(char),anchor:.top)}}label:{Text(String(char)).font(.system(size:10,weight:.semibold)).foregroundStyle(pixelGreen).frame(width:14,height:13)}.buttonStyle(.plain)}}
            }}
        }.background(accountSheetBackground).presentationCornerRadius(38).presentationDetents([.large]).presentationDragIndicator(.hidden).onAppear{picked=initial}
        .sheet(item:$sub){s in switch s{
            case .link:CallLinkDemo()
            case .keypad:CallKeypadDemo{number in onChoose([Conversation(title:number,initials:"#",color:2,messages:[])],.voice);sub=nil;dismiss()}
            case .schedule:ScheduleCallDemo{v in var list=(try? JSONDecoder().decode([PixelScheduledCall].self,from:scheduleData)) ?? [];list.append(v);if let d=try? JSONEncoder().encode(list){scheduleData=d};sub=nil;dismiss()}
            case .contact:NewCallContactDemo{title in if let id=model.createConversation(title){picked.insert(id)};sub=nil}
        }}.fullScreenCover(item:$active){c in CallInProgressDemo(call:c)}
        .alert("Contatos fictícios",isPresented:$info){Button("OK") {}}message:{Text("Nenhum contato do iPhone é acessado ou restaurado.")}
    }
    private func option(_ title:String,_ icon:String,action:@escaping()->Void)->some View{Button(action:action){HStack(spacing:20){CallControlGlyph(icon:icon,color:pixelGreen,size:23).frame(width:36);Text(title).font(.system(size:17));Spacer()}.padding(.horizontal,20).frame(minHeight:51)}.buttonStyle(.plain)}
    private func section(_ name:String,people:[Conversation])->some View{VStack(alignment:.leading,spacing:9){Text(name).font(.system(size:17,weight:.semibold)).foregroundStyle(pixelMuted).padding(.leading,20);AccountCard(sheet:true){ForEach(people){c in Button{if picked.contains(c.id){picked.remove(c.id)}else if mode == .favorite || picked.count<31{picked.insert(c.id)}}label:{HStack(spacing:16){Avatar(initials:c.initials,color:c.color,size:40);VStack(alignment:.leading,spacing:2){Text(c.title).font(.system(size:17,weight:.semibold));if c.group{Text("Grupo").font(.system(size:14)).foregroundStyle(pixelMuted)}};Spacer();Image(systemName:picked.contains(c.id) ? "checkmark.circle.fill":"circle").font(.system(size:23)).foregroundStyle(picked.contains(c.id) ? pixelGreen:pixelMuted)}.padding(.horizontal,20).frame(minHeight:51).contentShape(Rectangle())}.buttonStyle(.plain);if c.id != people.last?.id{AccountDivider(leading:76)}}}}}
}

private struct NewCallContactDemo:View{
    @Environment(\.pixelAccent) private var pixelGreen
    
    @Environment(\.dismiss) private var dismiss
    var onCreate:(String)->Void
    @State private var name=""
    @State private var number=""
    var body:some View{VStack(spacing:18){AccountHeader(title:"Novo contato",left:.close,action:{dismiss()}){AccountPill(text:"Salvar",color:pixelGreen){onCreate(name);dismiss()}.disabled(name.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)};AccountCard(sheet:true){TextField("Nome",text:$name).padding(20);AccountDivider();TextField("Telefone (opcional)",text:$number).keyboardType(.phonePad).padding(20)};AccountNote(text:"Contato local de demonstração, sem acesso à agenda do iPhone.");Spacer()}.padding(16).background(accountSheetBackground).presentationCornerRadius(38)}
}
private struct CallKeypadDemo:View{
    @Environment(\.pixelAccent) private var pixelGreen
    
    @Environment(\.dismiss) private var dismiss
    var onCall:(String)->Void
    @State private var number=""
    private let keys=[("1",""),("2","ABC"),("3","DEF"),("4","GHI"),("5","JKL"),("6","MNO"),("7","PQRS"),("8","TUV"),("9","WXYZ"),("*",""),("0","+"),("#","")]
    var body:some View{
        GeometryReader{g in let diameter=min(80,(g.size.width-84)/3,max(52,(g.size.height-205)/5.9))
            VStack(spacing:0){HStack{PixelRoundButton(icon:"xmark",glyph:25,label:"Fechar"){dismiss()};Spacer()}.padding(16)
                Spacer(minLength:8)
                Text(number).font(.system(size:33)).lineLimit(1).minimumScaleFactor(0.6).frame(height:70).padding(.horizontal,20)
                Spacer(minLength:8)
                LazyVGrid(columns:Array(repeating:GridItem(.fixed(diameter),spacing:22),count:3),spacing:20){ForEach(keys,id:\.0){key in Button{if number.count<30{number+=key.0}}label:{VStack(spacing:0){Text(key.0).font(.system(size:33,weight:.regular));if !key.1.isEmpty{Text(key.1).font(.system(size:10,weight:.semibold)).tracking(2).foregroundStyle(pixelInk.opacity(0.7))}}.frame(width:diameter,height:diameter).background(pixelSurface(0.21),in:Circle())}.buttonStyle(.plain).simultaneousGesture(LongPressGesture(minimumDuration:0.45).onEnded{_ in if key.0=="0",number.count<30{if number.last=="0"{number.removeLast()};number+="+"}})}}
                HStack(spacing:22){Color.clear.frame(width:diameter,height:diameter);Button{onCall(number);dismiss()}label:{Image(systemName:"phone.fill").font(.system(size:31)).foregroundStyle(pixelAccentActionIconInk).frame(width:diameter,height:diameter).background(number.isEmpty ? Color.green.opacity(0.65):pixelGreen,in:Circle())}.buttonStyle(.plain).disabled(number.isEmpty);Button{if !number.isEmpty{number.removeLast()}}label:{Image(systemName:"delete.left").font(.system(size:23)).frame(width:diameter,height:diameter)}.buttonStyle(.plain).opacity(number.isEmpty ? 0:1).accessibilityLabel("Apagar dígito")}.padding(.top,20)
                Spacer(minLength:20)
            }.frame(maxWidth:.infinity)
        }.background(accountSheetBackground).presentationCornerRadius(38).presentationDetents([.large]).presentationDragIndicator(.hidden)
    }
}
private struct CallInProgressDemo:View{
    let call:DemoCall
    @EnvironmentObject private var model:PixelStore
    @Environment(\.dismiss) private var dismiss
    @State private var mute=false
    @State private var speaker=false
    @State private var video:Bool
    @State private var elapsed=0
    init(call:DemoCall){self.call=call;_video=State(initialValue:call.kind == .video)}
    private let ticker=Timer.publish(every:1,on:.main,in:.common).autoconnect()
    private var contact:DemoCall{call.resolved(in:model)}
    // Video preview uses the actual camera locally. No remote participants.
    var body:some View{
        GeometryReader{geo in
            ZStack{
                LinearGradient(colors:[Color(white:0.15),Color(white:0.04)],startPoint:.top,endPoint:.bottom).ignoresSafeArea()
                VStack(spacing:16){
                    HStack{
                        Spacer()
                        PixelRoundButton(icon:"chevron.down",label:"Fechar chamada"){dismiss()}
                    }.padding(.horizontal,16).padding(.top,12)
                    ViewThatFits(in:.vertical){
                        VStack(spacing:16){
                            callHeading
                            Spacer(minLength:8)
                            callStage
                            Spacer(minLength:8)
                            callControls
                        }
                        ScrollView{
                            VStack(spacing:22){callHeading;callStage;callControls}.padding(.vertical,8)
                        }.scrollIndicators(.hidden)
                    }
                    .padding(.horizontal,16)
                    .padding(.bottom,min(28,geo.size.height*0.05))
                }
            }
        }
        .onReceive(ticker){_ in elapsed+=1}
        .environment(\.colorScheme,.dark)
    }
    private var callHeading:some View{
        VStack(spacing:6){
            Text(video ? "Ligação de vídeo":"Ligação de voz").font(.headline)
            Text("Demonstração local").font(.subheadline).foregroundStyle(.white.opacity(0.66))
            Text(String(format:"%02d:%02d",elapsed/60,elapsed%60)).font(.callout.monospacedDigit()).foregroundStyle(.white.opacity(0.75))
                .accessibilityLabel("Tempo da simulação")
        }.multilineTextAlignment(.center)
    }
    @ViewBuilder private var callStage:some View{
        if video {
            ZStack(alignment:.bottomTrailing) {
                RoundedRectangle(cornerRadius:26,style:.continuous).fill(.white.opacity(0.05))
                VStack(spacing:12){
                    Avatar(initials:contact.initials,color:contact.color,size:96)
                    Text(contact.display).font(.title2.bold()).multilineTextAlignment(.center)
                    Text("Sem transmissão de vídeo").font(.subheadline).foregroundStyle(.white.opacity(0.68)).multilineTextAlignment(.center)
                }.padding(16).frame(maxWidth:.infinity,maxHeight:.infinity)
                PixelSelfCamera().frame(width:80,height:104).clipShape(RoundedRectangle(cornerRadius:14)).padding(12)
                    .accessibilityLabel("Prévia da sua câmera local")
            }.frame(minHeight:240,maxHeight:420)
        }else{
            VStack(spacing:14){
                Avatar(initials:contact.initials,color:contact.color,size:120)
                Text(contact.display).font(.title.bold()).multilineTextAlignment(.center)
                Text("Sem transmissão de áudio").font(.subheadline).foregroundStyle(.white.opacity(0.68))
            }.frame(maxWidth:.infinity)
        }
    }
    private var callControls:some View{
        HStack(spacing:8){
            control("Microfone",mute ? "mic.slash.fill":"mic.fill",active:mute){mute.toggle()}
            control("Vídeo",video ? "video.fill":"video.slash",active:video){video.toggle()}
            control("Áudio",speaker ? "speaker.wave.2.fill":"speaker.wave.2",active:speaker){speaker.toggle()}
            VStack(spacing:7){
                Button{dismiss()}label:{
                    Image(systemName:"phone.down.fill").font(.system(size:23)).foregroundStyle(.white).frame(width:54,height:54).background(.red,in:Circle())
                }.buttonStyle(.plain).accessibilityLabel("Encerrar ligação")
                Text("Encerrar").font(.caption).foregroundStyle(.white)
            }.frame(maxWidth:.infinity)
        }
    }
    private func control(_ label:String,_ icon:String,active:Bool,action:@escaping()->Void)->some View{
        VStack(spacing:7){
            Button(action:action){
                Image(systemName:icon).font(.system(size:22)).foregroundStyle(active ? .black:.white).frame(width:54,height:54).background(active ? .white:Color(white:0.19),in:Circle())
            }.buttonStyle(.plain).accessibilityLabel(label).accessibilityValue(active ? "Ativado":"Desativado")
            Text(label).font(.caption).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.7)
        }.frame(maxWidth:.infinity)
    }
}
private struct CallLinkDemo:View{
    @Environment(\.pixelAccent) private var pixelGreen
    
    @Environment(\.dismiss) private var dismiss
    @State private var kind=PixelCallKind.video
    @State private var copied=false
    private let localLink="pixel.example/ligacao/demo"
    var body:some View{VStack(spacing:20){AccountHeader(title:"Novo link de ligação",left:.close,action:{dismiss()}){EmptyView()};Image(systemName:"link.circle.fill").font(.system(size:64)).foregroundStyle(pixelGreen).padding(.top,24);Text("Link de ligação").font(.title2.bold());Text("Convidar pessoas para uma ligação de demonstração.").foregroundStyle(pixelMuted).multilineTextAlignment(.center);AccountCard(sheet:true){Text(localLink).font(.system(size:16)).foregroundStyle(pixelGreen).padding(20).frame(maxWidth:.infinity);AccountDivider();Menu{ForEach(PixelCallKind.allCases,id:\.self){k in Button{kind=k}label:{Label(k.rawValue,systemImage:kind==k ? "checkmark":k.icon)}}}label:{AccountRow(title:"Tipo de ligação",value:kind.rawValue)}};AccountCard(sheet:true){Button{copied=true}label:{AccountRow(title:"Copiar link",icon:.document,arrow:false,color:pixelGreen)}.buttonStyle(.plain);AccountDivider();ShareLink(item:"Pixel — link de demonstração, não funciona: "+localLink){AccountRow(title:"Compartilhar link",icon:.send,arrow:false,color:pixelGreen)}};AccountNote(text:"Link ilustrativo, não pode iniciar uma ligação real.");Spacer()}.padding(16).background(accountSheetBackground).presentationCornerRadius(38).alert("Link fictício",isPresented:$copied){Button("OK"){}}message:{Text("Prévia de cópia; nenhum link real foi criado.")}}
}
private struct ScheduleIllustration:View{
    @Environment(\.pixelAccent) private var pixelGreen
    
    var body:some View{ZStack{
        RoundedRectangle(cornerRadius:18).fill(Color(red:0.85,green:1,blue:0.80)).frame(width:104,height:116).overlay(alignment:.top){UnevenRoundedRectangle(topLeadingRadius:18,topTrailingRadius:18).fill(pixelGreen).frame(height:24)}.overlay{Image(systemName:"heart.fill").font(.system(size:47)).foregroundStyle(Color(red:0.04,green:0.77,blue:0.58)).padding(.top,16)}.overlay{RoundedRectangle(cornerRadius:18).stroke(Color(white:0.12),lineWidth:2)}.rotationEffect(.degrees(-9))
        Image(systemName:"phone.fill").font(.system(size:54)).foregroundStyle(Color(red:0.68,green:0.91,blue:0.34)).rotationEffect(.degrees(-12)).offset(x:-52,y:39)
        Image(systemName:"arrowshape.turn.up.right.fill").font(.system(size:62)).foregroundStyle(pixelGreen).offset(x:55,y:42)
    }.frame(width:185,height:150)}
}
// Distinct anchors prevent the two form selectors from sharing a rectangle.
private struct ScheduleCallTypeAnchor:PreferenceKey{
    static var defaultValue:Anchor<CGRect>?{nil}
    static func reduce(value:inout Anchor<CGRect>?,nextValue:()->Anchor<CGRect>?){value=nextValue() ?? value}
}
private struct ScheduleCallReminderAnchor:PreferenceKey{
    static var defaultValue:Anchor<CGRect>?{nil}
    static func reduce(value:inout Anchor<CGRect>?,nextValue:()->Anchor<CGRect>?){value=nextValue() ?? value}
}
struct ScheduleCallDemo:View{
    @Environment(\.pixelAccent) private var pixelGreen
    
    @EnvironmentObject private var model:PixelStore
    @Environment(\.dismiss) private var dismiss
    @AppStorage("pixel.calls.scheduleIntro") private var seenIntro=false
    var onSchedule:(PixelScheduledCall)->Void
    @State private var title=""
    @State private var detail=""
    @State private var start=Date().addingTimeInterval(1800)
    @State private var end=Date().addingTimeInterval(3600)
    @State private var kind=PixelCallKind.video
    @State private var callTypeMenuOpen=false
    @State private var reminderMenuOpen=false
    @State private var approval=false
    @State private var reminder="1 hora antes"
    @State private var cover:Int?
    @State private var coverPhoto:Data?
    @State private var gallery=false
    @State private var intro=false
    @State private var info=false
    @State private var scheduleScrollOffset:CGFloat=0
    @State private var scheduleHeaderHeight:CGFloat=68
    private var scheduleHeaderBlur:Double{Double(min(1,max(0,scheduleScrollOffset/24)))}
    @FocusState private var focused:Bool
    private var valid:Bool{!title.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty && start<=end}
    var body:some View{
        ZStack(alignment:.top){accountSheetBackground.ignoresSafeArea()
            trackedScheduleScroll(ScrollView{VStack(spacing:16){Color.clear.frame(height:max(0,scheduleHeaderHeight-3))
                .background{GeometryReader{g in Color.clear.preference(key:PixelOffsetKey.self,value:-g.frame(in:.named("schedule-call-scroll")).minY)}}
                Button{gallery=true}label:{Group{if coverPhoto != nil || cover != nil{EventStoredCover(index:cover ?? 0,photoData:coverPhoto).frame(width:62,height:62).clipShape(Circle())}else{Image(systemName:"camera").font(.system(size:30)).frame(width:62,height:62).background(accountSheetCard,in:Circle())}}}.buttonStyle(.plain).padding(.vertical,10)
                AccountCard(sheet:true){HStack{TextField("Nome da ligação",text:$title).font(.system(size:22,weight:.semibold)).focused($focused);if focused && !title.isEmpty{Button{title=""}label:{Image(systemName:"xmark.circle.fill").foregroundStyle(pixelMuted)}}}.padding(20).frame(minHeight:68);AccountDivider();TextField("Adicionar descrição (opcional)",text:$detail,axis:.vertical).font(.system(size:17)).padding(20).frame(minHeight:54)}
                AccountCard(sheet:true){dateRow("Início",$start);AccountDivider();dateRow("Término",$end)}
                AccountCard(sheet:true){
                    Button{focused=false;reminderMenuOpen=false;callTypeMenuOpen.toggle()}label:{
                        choiceLabel("Tipo de ligação",kind.rawValue)
                    }.buttonStyle(.plain)
                        .accessibilityLabel("Tipo de ligação").accessibilityValue(kind.rawValue)
                        .anchorPreference(key:ScheduleCallTypeAnchor.self,value:.bounds){$0}
                    AccountDivider()
                    AccountToggle(title:"Exigir aprovação para entrar",value:$approval)
                }
                AccountCard(sheet:true){
                    Button{focused=false;callTypeMenuOpen=false;reminderMenuOpen.toggle()}label:{
                        choiceLabel("Lembrete",reminder)
                    }.buttonStyle(.plain)
                        .accessibilityLabel("Lembrete").accessibilityValue(reminder)
                        .anchorPreference(key:ScheduleCallReminderAnchor.self,value:.bounds){$0}
                }
                AccountNote(text:"Os convidados não receberão notificações nesta demonstração.").padding(.top,-14)
                AccountCard(sheet:true){AccountRow(title:"Organizador",value:model.profile.name,arrow:false)}
                AccountNote(text:"Seu nome no Pixel. Edite nas Configurações.").padding(.top,-14)
                Button{info=true}label:{AccountNote(text:"As informações do evento são apenas uma prévia local. Saiba mais")}.buttonStyle(.plain)
            }.padding(.horizontal,16).padding(.bottom,30)}
                .coordinateSpace(name:"schedule-call-scroll").scrollIndicators(.hidden).scrollDismissesKeyboard(.interactively))

            HStack(spacing:12){PixelRoundButton(icon:"xmark",glyph:24,label:"Fechar"){dismiss()};Text("Programar ligação").font(.system(size:17,weight:.semibold)).lineLimit(1).minimumScaleFactor(0.8);Spacer(minLength:0);Button{onSchedule(PixelScheduledCall(title:title,detail:detail,start:start,end:end,kind:kind,approval:approval,reminder:reminder,organizer:model.profile.name,cover:cover,coverPhoto:coverPhoto));dismiss()}label:{Text("Programar").font(.system(size:17,weight:.semibold)).foregroundStyle(pixelAccentButtonInk).padding(.horizontal,15).frame(height:44).background(pixelGreen,in:Capsule())}.buttonStyle(.plain).disabled(!valid).opacity(valid ? 1:0.5)}.padding(.horizontal,16).padding(.vertical,12)
                .background{GeometryReader{g in Color.clear.preference(key:AccountHeaderHeightKey.self,value:g.size.height)}}
                .background{
                    // Match the Account header: one continuous native blur
                    // with the real form behind it, no fading bottom mask.
                    PixelHeaderBackdropSurface(progress:scheduleHeaderBlur,base:accountSheetBackground)
                }
            if focused{VStack{Spacer();HStack{Spacer();PixelRoundButton(icon:"checkmark",label:"Concluir edição"){focused=false}}.padding(.trailing,16).padding(.bottom,6)}}
        }.onPreferenceChange(AccountHeaderHeightKey.self){scheduleHeaderHeight=$0}
        .overlayPreferenceValue(ScheduleCallTypeAnchor.self){anchor in
            GeometryReader{geo in
                if let anchor{
                    PixelEventReminderOverlay(row:geo[anchor],viewport:geo.size,expanded:$callTypeMenuOpen,
                        selection:Binding(get:{kind.rawValue},set:{if let choice=PixelCallKind(rawValue:$0){kind=choice}}),
                        options:[PixelCallKind.video.rawValue,PixelCallKind.voice.rawValue],
                        icons:[PixelCallKind.video.rawValue:"video",PixelCallKind.voice.rawValue:"phone"])
                }
            }.allowsHitTesting(callTypeMenuOpen).accessibilityHidden(!callTypeMenuOpen)
        }
        .overlayPreferenceValue(ScheduleCallReminderAnchor.self){anchor in
            GeometryReader{geo in
                if let anchor{
                    PixelEventReminderOverlay(row:geo[anchor],viewport:geo.size,expanded:$reminderMenuOpen,selection:$reminder)
                }
            }.allowsHitTesting(reminderMenuOpen).accessibilityHidden(!reminderMenuOpen)
        }
        .presentationDetents([.large]).presentationCornerRadius(38).presentationDragIndicator(.hidden).onAppear{if title.isEmpty{title="Ligação de "+model.profile.name};if !seenIntro{intro=true}}
        .onChange(of:start){_,v in if end<v{end=v.addingTimeInterval(1800)}}
        .sheet(isPresented:$gallery){PixelEventCoverSheet(selected:cover ?? -1,hasPhoto:coverPhoto != nil){choice,data in cover=choice<0 ? nil:choice;coverPhoto=data;gallery=false}}
        .sheet(isPresented:$intro,onDismiss:{seenIntro=true}){VStack(spacing:20){HStack{Spacer();PixelRoundButton(icon:"xmark",label:"Fechar"){seenIntro=true;intro=false}};ScheduleIllustration();Text("Agende ligações com quem você quiser").font(.system(size:27,weight:.bold)).multilineTextAlignment(.center).padding(.horizontal,18);introRow("link","Obtenha um link para compartilhar","Envie convites de demonstração.");introRow("calendar","Faça tudo em um só lugar","Encontre as ligações programadas na aba Eventos.");AccountNote(text:"Os detalhes da programação ficam neste dispositivo. Nenhuma notificação ou ligação real é criada.",centered:true);Spacer(minLength:0);AccountPrimaryButton(title:"Continuar"){seenIntro=true;intro=false}}.padding(16).background(accountSheetBackground).presentationCornerRadius(38).presentationDetents([.large])}
        .alert("Demonstração",isPresented:$info){Button("OK"){}}message:{Text("Programações locais, sem calendário, notificações nem servidor real.")}
    }
    @ViewBuilder private func trackedScheduleScroll<V:View>(_ scroll:V)->some View{
        if #available(iOS 18.0,*) {
            scroll.onScrollGeometryChange(for:CGFloat.self){g in max(0,g.contentOffset.y+g.contentInsets.top)}action:{_,value in scheduleScrollOffset=value}
        }else{scroll.onPreferenceChange(PixelOffsetKey.self){scheduleScrollOffset=max(0,$0)}}
    }
    private func dateRow(_ label:String,_ value:Binding<Date>)->some View{HStack(spacing:5){Text(label).font(.system(size:17));Spacer(minLength:4);DatePicker(label+" data",selection:value,displayedComponents:.date).labelsHidden().tint(pixelGreen);DatePicker(label+" horário",selection:value,displayedComponents:.hourAndMinute).labelsHidden().tint(pixelGreen)}.padding(.horizontal,16).frame(minHeight:52)}
    private func choiceLabel(_ label:String,_ value:String)->some View{HStack{Text(label).font(.system(size:17));Spacer();Text(value).font(.system(size:14)).foregroundStyle(pixelMuted);Image(systemName:"chevron.up.chevron.down").font(.system(size:15)).foregroundStyle(pixelMuted)}.padding(.horizontal,20).frame(minHeight:51).contentShape(Rectangle())}
    private func introRow(_ icon:String,_ title:String,_ detail:String)->some View{HStack(spacing:22){CallControlGlyph(icon:icon,size:21).frame(width:30);VStack(alignment:.leading,spacing:4){Text(title).font(.system(size:17,weight:.semibold));Text(detail).font(.system(size:17)).foregroundStyle(pixelMuted)};Spacer(minLength:0)}.padding(.horizontal,16)}
}
struct ScheduledCallsDemo:View{
    @Environment(\.pixelAccent) private var pixelGreen
    
    @Environment(\.dismiss) private var dismiss
    @AppStorage("pixel.calls.scheduled.demo") private var data=Data()
    @State private var create=false
    @State private var detail:PixelScheduledCall?
    @State private var cancel:PixelScheduledCall?
    @State private var active:DemoCall?
    private var calls:[PixelScheduledCall]{(try? JSONDecoder().decode([PixelScheduledCall].self,from:data)) ?? []}
    var body:some View{AccountPage("Ligações programadas",keepTab:true,right:{PixelRoundButton(icon:"plus",glyph:26,color:pixelAccentActionIconInk,tint:pixelGreen,label:"Programar ligação"){create=true}}){
        if calls.isEmpty{VStack(spacing:15){Image(systemName:"calendar").font(.system(size:45,weight:.light)).foregroundStyle(pixelMuted);Text("Nenhuma ligação programada").font(.headline);AccountPill(text:"Programar ligação",color:pixelGreen){create=true}}.frame(maxWidth:.infinity).padding(.top,150)}
        else{ForEach(calls.sorted{$0.start<$1.start}){c in Button{detail=c}label:{AccountCard{HStack(spacing:14){if let cover=c.cover{EventCover(index:cover).frame(width:56,height:56).clipShape(RoundedRectangle(cornerRadius:12))}else{CallControlGlyph(icon:"calendar",color:pixelGreen,size:26).frame(width:56,height:56).background(pixelSurface(0.15),in:RoundedRectangle(cornerRadius:12))};VStack(alignment:.leading,spacing:5){Text(c.title).font(.headline);Text(c.start.formatted(date:.abbreviated,time:.shortened)).font(.caption).foregroundStyle(pixelMuted);Text(c.kind.rawValue).font(.caption).foregroundStyle(pixelMuted)};Spacer();Image(systemName:"chevron.right").foregroundStyle(pixelMuted)}.padding(14)}}.buttonStyle(.plain).padding(.bottom,12)}}
    }.sheet(isPresented:$create){ScheduleCallDemo{c in save(calls+[c])}}.sheet(item:$detail){c in VStack(spacing:16){AccountHeader(title:"Dados da ligação",left:.close,action:{detail=nil}){EmptyView()};ScheduleIllustration();Text(c.title).font(.title.bold());Text(c.detail).foregroundStyle(pixelMuted);AccountCard(sheet:true){AccountRow(title:"Início",value:c.start.formatted(date:.abbreviated,time:.shortened),arrow:false);AccountDivider();AccountRow(title:"Tipo",value:c.kind.rawValue,arrow:false);AccountDivider();AccountRow(title:"Lembrete",value:c.reminder,arrow:false)};AccountPrimaryButton(title:"Entrar na ligação"){detail=nil;active=DemoCall(contactID:nil,display:c.title,initials:"P",color:2,direction:.outgoing,kind:c.kind,day:"Hoje",time:"Agora",detail:"Ligação fictícia")};ShareLink(item:"Pixel — convite de demonstração (não inicia uma ligação): "+c.title+" · "+c.start.formatted(date:.abbreviated,time:.shortened)){Text("Compartilhar convite").foregroundStyle(pixelGreen)};Button("Cancelar ligação",role:.destructive){cancel=c;detail=nil};Spacer()}.padding(16).background(accountSheetBackground).presentationCornerRadius(38)}.fullScreenCover(item:$active){c in CallInProgressDemo(call:c)}.confirmationDialog("Cancelar ligação programada?",isPresented:Binding(get:{cancel != nil},set:{if !$0{cancel=nil}}),titleVisibility:.visible){Button("Cancelar ligação",role:.destructive){if let cancel{save(calls.filter{$0.id != cancel.id})};cancel=nil};Button("Voltar",role:.cancel){cancel=nil}}}
    private func save(_ list:[PixelScheduledCall]){if let d=try? JSONEncoder().encode(list){data=d}}
}
private struct CallFavoritesDemo:View{
    @Environment(\.pixelAccent) private var pixelGreen
    
    @EnvironmentObject private var model:PixelStore
    var onCall:(Conversation,PixelCallKind)->Void
    @State private var edit=false
    private var favorites:[Conversation]{model.conversations.filter{$0.favorite && !$0.isBroadcast && !$0.title.hasPrefix("Minhas notas")}}
    var body:some View{AccountPage("Favoritos",keepTab:true,right:{AccountPill(text:"Editar"){edit=true}}){
        if favorites.isEmpty{ContentUnavailableView("Nenhum favorito",systemImage:"heart").padding(.top,120)}
        AccountCard{ForEach(favorites){c in HStack(spacing:12){Avatar(initials:c.initials,color:c.color,size:40);Text(c.title).font(.system(size:17));Spacer();Button{onCall(c,.voice)}label:{CallControlGlyph(icon:"phone",size:23).frame(width:44,height:44).contentShape(Rectangle())}.accessibilityLabel("Ligação de voz");Button{onCall(c,.video)}label:{CallControlGlyph(icon:"video",size:23).frame(width:44,height:44).contentShape(Rectangle())}.accessibilityLabel("Ligação de vídeo")}.buttonStyle(.plain).padding(12);if c.id != favorites.last?.id{AccountDivider(leading:72)}}}
        Button{edit=true}label:{Label("Adicionar favoritos",systemImage:"plus.circle").font(.system(size:17)).foregroundStyle(pixelGreen).padding(20)}.buttonStyle(.plain)
    }.sheet(isPresented:$edit){CallContactPickerDemo(fullOptions:false,mode:.favorite,initial:Set(favorites.map(\.id))){people,_ in let ids=Set(people.map(\.id));for c in model.conversations where !c.title.hasPrefix("Minhas notas"){if c.favorite != ids.contains(c.id){model.toggleFavorite(c.id)}};edit=false}}}
}
private struct CallDetailsDemo:View{
    @EnvironmentObject private var model:PixelStore
    var call:DemoCall
    private var current:DemoCall{call.resolved(in:model)}
    private var contact:Conversation?{call.primaryContact(in:model)}
    var onCall:(PixelCallKind)->Void
    @State private var notice=false
    var body:some View{AccountPage("Dados da ligação",keepTab:true,right:{EmptyView()}){
        VStack(spacing:10){Avatar(initials:current.initials,color:current.color,size:120);Text(current.display).font(.system(size:28,weight:.bold)).multilineTextAlignment(.center);Text("Contato fictício").font(.system(size:17)).foregroundStyle(pixelMuted)}.frame(maxWidth:.infinity).padding(.top,20).padding(.bottom,28)
        HStack(spacing:8){
            if let contact{NavigationLink{ChatView(id:contact.id)}label:{actionLabel("Conversar","bubble.left")}.buttonStyle(.plain).accessibilityLabel("Conversar com "+contact.title)}else{Button{notice=true}label:{actionLabel("Conversar","bubble.left")}.buttonStyle(.plain)}
            Button{onCall(.voice)}label:{actionLabel("Ligar","phone")}.buttonStyle(.plain)
            Button{onCall(.video)}label:{actionLabel("Vídeo","video")}.buttonStyle(.plain)
            if let contact{NavigationLink{ContactDetailView(id:contact.id,fromCalls:true,onCallDemo:onCall)}label:{actionLabel("Dados","info.circle")}.buttonStyle(.plain)}else{Button{notice=true}label:{actionLabel("Dados","info.circle")}.buttonStyle(.plain)}
        }.padding(.bottom,30)
        AccountSectionLabel(title:call.day)
        AccountCard{HStack(spacing:20){Image(systemName:call.kind.icon).font(.system(size:22));VStack(alignment:.leading,spacing:2){Text(call.detail).font(.system(size:17));Text(call.time).font(.system(size:14)).foregroundStyle(pixelMuted)};Spacer()}.padding(.horizontal,20).padding(.vertical,13)}
    }.background(PixelDestinationTabBarAnchor(hidden:true).frame(width:0,height:0))
        .alert("Conversa não disponível",isPresented:$notice){Button("OK"){}}message:{Text("Não foi possível encontrar um contato individual associado a esta ligação.")}}
    private func actionLabel(_ title:String,_ icon:String)->some View{VStack(spacing:8){CallControlGlyph(icon:icon,size:24).frame(width:60,height:48).pixelGlass(Capsule(),interactive:true);Text(title).font(.system(size:13))}.frame(maxWidth:.infinity)}
}
