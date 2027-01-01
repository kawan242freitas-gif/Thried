import SwiftUI
import PhotosUI
import UIKit

struct LocalPixelEvent: Identifiable,Codable,Equatable {
    var id=UUID();var title:String;var detail:String;var start:Date;var end:Date?;var location:String;var reminder:String;var plusOne:Bool;var cover:Int;var recipients:[UUID];var photoData:Data?=nil;var place:PixelEventPlace?=nil;var callLinkEnabled:Bool?=nil;var callKind:PixelCallKind?=nil;var requiresApproval:Bool?=nil
}
struct AccountEventsView:View {
    @Environment(\.pixelAccent) private var pixelGreen
    
    @Environment(\.dismiss) private var dismiss
    @AppStorage("pixel.events.local") private var eventData=Data()
    @State private var category="Todos"
    @State private var create=false
    @AppStorage("pixel.calls.scheduled.demo") private var scheduledData=Data()
    @State private var schedule=false
    private var scheduledCalls:[PixelScheduledCall]{(try? JSONDecoder().decode([PixelScheduledCall].self,from:scheduledData)) ?? []}
    private var events:[LocalPixelEvent]{(try? JSONDecoder().decode([LocalPixelEvent].self,from:eventData)) ?? []}
    private var hasRows:Bool {
        switch category {
        case "Ligações programadas": return !scheduledCalls.isEmpty
        case "Todos": return !events.isEmpty || !scheduledCalls.isEmpty
        default: return false
        }
    }
    private var eventsHeader:some View {
        VStack(spacing:0){
            AccountHeader(title:"Eventos",action:{dismiss()}){
                AccountCircleButton(icon:.plus,label:"Criar evento",tint:pixelGreen,foreground:pixelAccentActionIconInk){create=true}
            }
            ScrollView(.horizontal){
                HStack(spacing:8){
                    ForEach(["Todos","Ligações programadas","Não respondidos"],id:\.self){x in
                        Button{withAnimation(.snappy){category=x}}label:{
                            Text(x).font(.system(size:15,weight:.semibold))
                                .foregroundStyle(category==x ? pixelSelectionInk:pixelMuted)
                                .padding(.horizontal,12).frame(height:32)
                                .background(category==x ? pixelSelectionSurface:pixelCard,in:Capsule())
                                .overlay{Capsule().strokeBorder(pixelInk.opacity(0.1),lineWidth:1)}
                        }.buttonStyle(.plain)
                    }
                }.padding(.horizontal,16).padding(.top,5)
            }.scrollIndicators(.hidden)
        }
    }
    var body:some View {
        Group{
            if hasRows{
                // The same pinned backdrop as the broadcast history: title and
                // filters stay fixed, rows scroll behind them and the status bar.
                PixelPinnedScrollSurface(header:{eventsHeader},content:{eventRows},footer:{EmptyView()},headerGap:0,estimatedHeaderHeight:91)
                    .id(category)
            }else{
                VStack(spacing:0){
                    eventsHeader
                    Spacer()
                    emptyState
                    Spacer()
                }
            }
        }
        .background(pixelBackground.ignoresSafeArea())
        .toolbar(.hidden,for:.navigationBar).toolbar(.hidden,for:.tabBar)
        .modifier(PixelAccountTabHidden())
        .sheet(isPresented:$schedule){
            ScheduleCallDemo{v in
                if let d=try? JSONEncoder().encode(scheduledCalls+[v]){scheduledData=d}
                schedule=false
            }
        }
        .sheet(isPresented:$create){
            AccountEventEditor{event in
                var updated=events;updated.append(event)
                if let data=try? JSONEncoder().encode(updated){eventData=data}
            }
        }
    }
    @ViewBuilder private var emptyState:some View{
        if category=="Ligações programadas"{
            VStack(spacing:16){
                Text("Nenhuma ligação programada")
                    .font(.system(size:17)).multilineTextAlignment(.center)
                AccountPill(text:"Programar ligação",color:pixelGreen){schedule=true}
            }.frame(maxWidth:.infinity).padding(.horizontal,16)
        }else{
            VStack(spacing:16){
                Text(category=="Não respondidos" ? "Nenhum evento para responder":"Nenhum evento").font(.system(size:17))
                Button{create=true}label:{
                    Text("Criar evento").font(.system(size:17,weight:.semibold)).foregroundStyle(.black)
                        .padding(.horizontal,17).frame(height:38).background(pixelGreen,in:Capsule())
                }.buttonStyle(.plain)
                if category != "Todos"{
                    Button("Mostrar todos os eventos"){category="Todos"}.font(.system(size:17,weight:.semibold)).foregroundStyle(pixelGreen)
                }
            }
        }
    }
    private var eventRows:some View{
        VStack(spacing:12){
            if category=="Ligações programadas"{
                ForEach(scheduledCalls){call in
                    AccountCard{AccountRow(title:call.title,icon:.calendar,subtitle:call.start.formatted(date:.abbreviated,time:.shortened),value:call.kind.rawValue,arrow:false)}
                }
                NavigationLink{ScheduledCallsDemo()}label:{Text("Gerenciar ligações programadas").foregroundStyle(pixelGreen)}
            }else{
                ForEach(scheduledCalls){call in
                    NavigationLink{ScheduledCallsDemo()}label:{
                        AccountCard{AccountRow(title:call.title,icon:.calendar,subtitle:call.start.formatted(date:.abbreviated,time:.shortened),value:"Ligação programada")}
                    }.buttonStyle(.plain)
                }
                ForEach(events){e in
                    AccountCard{
                        HStack(spacing:12){
                            EventStoredCover(index:e.cover,photoData:e.photoData).frame(width:80,height:50).clipShape(RoundedRectangle(cornerRadius:8))
                            VStack(alignment:.leading,spacing:4){
                                Text(e.title).font(.headline)
                                Text(e.start.formatted(date:.abbreviated,time:.shortened)).font(.caption).foregroundStyle(pixelMuted)
                                if !e.location.isEmpty{Text(e.location).font(.caption).foregroundStyle(pixelMuted).lineLimit(1)}
                                if e.callLinkEnabled==true,let kind=e.callKind{Text(kind.rawValue+" · Prévia").font(.caption2).foregroundStyle(pixelMuted)}
                                Text("Evento local").font(.caption2).foregroundStyle(pixelMuted)
                            }
                            Spacer()
                        }.padding(14)
                    }
                }
            }
        }.padding(16)
    }
}
struct EventCover:View {
    var index:Int
    var cornerRadius:CGFloat=20
    var body:some View {
        GeometryReader{geo in
            if index<0 {
                pixelSurface(0.09).overlay {
                    Text("Nenhuma").font(.system(size:15)).foregroundStyle(pixelInk)
                }
            }else{
                Image("EventCoverArt\(index%7)").resizable().scaledToFill()
                    .frame(width:geo.size.width,height:geo.size.height).clipped()
            }
        }.clipShape(RoundedRectangle(cornerRadius:cornerRadius,style:.continuous))
    }
}
struct EventStoredCover:View {
    var index:Int
    var photoData:Data?
    var body:some View {
        GeometryReader{geo in
            if let data=photoData,let image=UIImage(data:data){
                Image(uiImage:image).resizable().scaledToFill()
                    .frame(width:geo.size.width,height:geo.size.height).clipped()
            }else{EventCover(index:index)}
        }
    }
}
struct AccountEventEditor:View {
    @Environment(\.pixelAccent) private var pixelGreen
    
    @EnvironmentObject private var model:PixelStore
    @Environment(\.dismiss) private var dismiss
    var onSave:(LocalPixelEvent)->Void
    var chatRecipient:UUID?=nil
    init(chatRecipient:UUID?=nil,onSave:@escaping(LocalPixelEvent)->Void){self.chatRecipient=chatRecipient;self.onSave=onSave}
    @State private var name=""
    @State private var detail=""
    @State private var location=""
    @State private var eventPlace:PixelEventPlace?
    @State private var locationSheet=false
    @State private var callLinkEnabled=false
    @State private var eventCallKind=PixelCallKind.video
    @State private var requiresApproval=false
    @State private var callTypeMenuOpen=false
    @State private var discardConfirmation=false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var start=Date().addingTimeInterval(1800)
    @State private var end=Date().addingTimeInterval(5400)
    @State private var includeEnd=false
    @State private var plusOne=false
    @State private var reminder="1 dia antes"
    @State private var reminderMenuOpen=false
    @State private var eventHeaderHeight:CGFloat=64
    @State private var eventScrollOffset:CGFloat=0
    private let coverGap:CGFloat=14
    private var headerBlur:CGFloat{min(1,max(0,(eventScrollOffset-coverGap)/16))}
    @State private var cover=0
    @State private var coverSheet=false
    @State private var recipients=false
    @State private var calendarExpanded=false
    @State private var timeExpanded=false
    @State private var photoData:Data?
    var body:some View{ZStack(alignment:.top){
        accountSheetBackground.ignoresSafeArea()
        ScrollView{VStack(spacing:16){
            Color.clear.frame(height:max(0,eventHeaderHeight+coverGap-16))
                .background{GeometryReader{g in
                    Color.clear.preference(key:PixelEventScrollOffsetKey.self,
                        value:-g.frame(in:.named("pixel-event-scroll")).minY)
                }}
            ZStack(alignment:.topTrailing){EventStoredCover(index:cover,photoData:photoData).frame(height:204).clipShape(RoundedRectangle(cornerRadius:25));Button{coverSheet=true}label:{HStack(spacing:5){AccountGlyph(icon:.pencil,size:16);Text("Editar").font(.system(size:16,weight:.semibold))}.padding(.horizontal,13).frame(height:32).pixelGlass(Capsule(),interactive:true)}.buttonStyle(.plain).padding(8)}
            AccountCard(sheet:true){TextField("Nome do evento",text:$name).font(.system(size:22,weight:.semibold)).padding(20).frame(minHeight:68);AccountDivider();TextField("Adicionar descrição (opcional)",text:$detail,axis:.vertical).font(.system(size:17)).padding(20).frame(minHeight:55)}
            AccountCard(sheet:true){
                HStack{Text("Início").font(.system(size:17));Spacer(minLength:6);Button{withAnimation(.snappy){calendarExpanded.toggle();timeExpanded=false}}label:{Text(start.formatted(date:.abbreviated,time:.omitted)).foregroundStyle(calendarExpanded ? pixelGreen:.white).padding(6).background(pixelSurface(0.23),in:RoundedRectangle(cornerRadius:6))}.buttonStyle(.plain);Button{withAnimation(.snappy){timeExpanded.toggle();calendarExpanded=false}}label:{Text(start.formatted(date:.omitted,time:.shortened)).foregroundStyle(timeExpanded ? pixelGreen:.white).padding(6).background(pixelSurface(0.23),in:RoundedRectangle(cornerRadius:6))}.buttonStyle(.plain)}.padding(.horizontal,20).frame(minHeight:51)
                if calendarExpanded{AccountDivider();DatePicker("Data",selection:$start,in:Date()...,displayedComponents:.date).datePickerStyle(.graphical).labelsHidden().tint(pixelGreen).padding(10)}
                if timeExpanded{AccountDivider();DatePicker("Horário",selection:$start,displayedComponents:.hourAndMinute).datePickerStyle(.wheel).labelsHidden().padding(10)}
                AccountDivider();Toggle("Incluir horário de término",isOn:$includeEnd).padding(.horizontal,20).frame(minHeight:53)
                if includeEnd{AccountDivider();DatePicker("Término",selection:$end,in:start...,displayedComponents:[.date,.hourAndMinute]).padding(20)}
            }
            locationAndCallCard
            reminderRow;AccountNote(text:"O lembrete é uma preferência local neste protótipo.").padding(.top,-16)
            AccountCard(sheet:true){AccountRow(title:"Organizador",value:model.profile.name,arrow:false)}
            AccountCard(sheet:true){Toggle("Convidados podem levar uma pessoa",isOn:$plusOne).padding(20)}
            AccountNote(text:"O evento será salvo localmente. Os convidados não receberão notificações.")
        }.padding(.horizontal,16).padding(.bottom,30)}
            .coordinateSpace(name:"pixel-event-scroll")
            .modifier(PixelEventScrollTracking(offset:$eventScrollOffset))
            .scrollIndicators(.hidden)
        eventHeader
    }.onPreferenceChange(AccountHeaderHeightKey.self){eventHeaderHeight=$0}
    .overlayPreferenceValue(PixelEventReminderAnchor.self){anchor in
        GeometryReader{geo in
            if let anchor {
                PixelEventReminderOverlay(row:geo[anchor],viewport:geo.size,
                    expanded:$reminderMenuOpen,selection:$reminder)
            }
        }
        .allowsHitTesting(reminderMenuOpen)
        .accessibilityHidden(!reminderMenuOpen)
    }.overlayPreferenceValue(PixelEventCallTypeAnchor.self){anchor in
        GeometryReader{geo in
            if let anchor{
                PixelEventReminderOverlay(row:geo[anchor],viewport:geo.size,expanded:$callTypeMenuOpen,
                    selection:Binding(get:{eventCallKind.rawValue},set:{if let v=PixelCallKind(rawValue:$0){eventCallKind=v}}),
                    options:[PixelCallKind.video.rawValue,PixelCallKind.voice.rawValue],
                    icons:[PixelCallKind.video.rawValue:"video",PixelCallKind.voice.rawValue:"phone"])
            }
        }.allowsHitTesting(callTypeMenuOpen).accessibilityHidden(!callTypeMenuOpen)
    }
    .accessibilityHidden(discardConfirmation)
    .overlay{
        if discardConfirmation{
            PixelEventDiscardConfirmation(onDiscard:{discardConfirmation=false;dismiss()},onContinue:{discardConfirmation=false})
                .transition(.opacity.combined(with:.scale(scale:0.96)))
        }
    }
    .animation(reduceMotion ? nil:.easeInOut(duration:0.20),value:discardConfirmation)
    .tint(pixelGreen).presentationCornerRadius(38).interactiveDismissDisabled(true)
    .sheet(isPresented:$locationSheet){
        PixelEventLocationPicker(initial:eventPlace){place in
            eventPlace=place
            location=place?.label ?? ""
            locationSheet=false
        }
    }
    .sheet(isPresented:$coverSheet){
        PixelEventCoverSheet(selected:cover,hasPhoto:photoData != nil){choice,data in
            cover=choice
            photoData=data
            coverSheet=false
        }
    }
    .sheet(isPresented:$recipients){AccountMemberPicker{ids in onSave(.init(title:name,detail:detail,start:start,end:includeEnd ? max(start,end):nil,location:location,reminder:reminder,plusOne:plusOne,cover:cover,recipients:Array(ids),photoData:photoData,place:eventPlace,callLinkEnabled:callLinkEnabled,callKind:callLinkEnabled ? eventCallKind:nil,requiresApproval:callLinkEnabled ? requiresApproval:nil));dismiss()}}}
}

// The reminder selector is attached to the trailing value rather than the
// middle of the full-width row. Its overlay sits outside the form scroll view.
private struct PixelEventReminderAnchor: PreferenceKey {
    static var defaultValue: Anchor<CGRect>? { nil }
    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        value = nextValue() ?? value
    }
}

private extension AccountEventEditor {
    var eventHeader:some View {
        let empty=name.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty
        return AccountHeader(title:"Criar evento",left:.close,leftLabel:"Cancelar",action:{discardConfirmation=true}){
            AccountPill(text:chatRecipient == nil ? "Avançar":"Criar",color:empty ? pixelMuted:pixelInk){
                if let chatRecipient{
                    onSave(.init(title:name,detail:detail,start:start,end:includeEnd ? max(start,end):nil,location:location,reminder:reminder,plusOne:plusOne,cover:cover,recipients:[chatRecipient],photoData:photoData,place:eventPlace,callLinkEnabled:callLinkEnabled,callKind:callLinkEnabled ? eventCallKind:nil,requiresApproval:callLinkEnabled ? requiresApproval:nil));dismiss()
                }else{recipients=true}
            }
                .disabled(empty)
        }
        .padding(.top,10)
        .background {
            GeometryReader{g in
                Color.clear.preference(key:AccountHeaderHeightKey.self,value:g.size.height)
            }
        }
        .background {
            PixelHeaderBackdropSurface(progress:Double(headerBlur),base:accountSheetBackground)
        }
    }
    var locationAndCallCard:some View {
        VStack(alignment:.leading,spacing:0){
            AccountCard(sheet:true){
                Button{locationSheet=true}label:{
                    HStack(spacing:10){
                        if location.isEmpty{
                            Text("Adicionar localização (opcional)").foregroundStyle(pixelMuted)
                        }else{
                            VStack(alignment:.leading,spacing:3){
                                Text("Localização").foregroundStyle(pixelMuted).font(.caption)
                                Text(location).foregroundStyle(pixelGreen).lineLimit(2)
                            }
                        }
                        Spacer(minLength:0)
                    }.font(.system(size:17)).padding(.horizontal,20)
                        .frame(minHeight:51).contentShape(Rectangle())
                }.buttonStyle(.plain)
                AccountDivider()
                Toggle("Link de ligação do Pixel",isOn:$callLinkEnabled)
                    .padding(.horizontal,20).frame(minHeight:51)
                    .onChange(of:callLinkEnabled){_,on in if !on{callTypeMenuOpen=false}}
                if callLinkEnabled{
                    AccountDivider()
                    Button{callTypeMenuOpen.toggle()}label:{
                        HStack(spacing:10){
                            Text("Tipo de ligação").font(.system(size:17))
                            Spacer(minLength:5)
                            Text(eventCallKind.rawValue).font(.system(size:15)).foregroundStyle(pixelMuted).lineLimit(1)
                            Image(systemName:"chevron.up.chevron.down").font(.system(size:14,weight:.medium)).foregroundStyle(pixelMuted)
                        }.padding(.horizontal,20).frame(minHeight:51).contentShape(Rectangle())
                    }.buttonStyle(.plain)
                        .anchorPreference(key:PixelEventCallTypeAnchor.self,value:.bounds){$0}
                    AccountDivider()
                    Toggle("Exigir aprovação para entrar",isOn:$requiresApproval)
                        .padding(.horizontal,20).frame(minHeight:51)
                }
            }
            if callLinkEnabled{
                AccountNote(text:"Preferência local de ligação. Links e aprovação reais serão habilitados quando as ligações do Pixel forem conectadas.")
            }
        }.animation(reduceMotion ? nil:.snappy(duration:0.27),value:callLinkEnabled)
    }
    var reminderRow: some View {
        AccountCard(sheet:true) {
            Button { reminderMenuOpen.toggle() } label: {
                HStack(spacing:10) {
                    Text("Lembrete").font(.system(size:17))
                    Spacer(minLength:8)
                    Text(reminder).foregroundStyle(pixelMuted).font(.system(size:17))
                    Image(systemName:"chevron.up.chevron.down")
                        .font(.system(size:14,weight:.semibold))
                        .foregroundStyle(pixelMuted)
                }
                .padding(.horizontal,20).frame(minHeight:51)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Lembrete")
            .accessibilityValue(reminder)
        }
        .anchorPreference(key:PixelEventReminderAnchor.self,value:.bounds){$0}
    }
}

// Shared, anchored choice menu for event and scheduled-call forms.
struct PixelEventReminderOverlay: View {
    let row:CGRect
    let viewport:CGSize
    @Binding var expanded:Bool
    @Binding var selection:String
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo:.body) private var itemHeight:CGFloat=42
    var options=["15 minutos antes","30 minutos antes","1 hora antes","1 dia antes","Nunca"]
    var icons:[String:String]=[:]

    init(row:CGRect,viewport:CGSize,expanded:Binding<Bool>,selection:Binding<String>,
         options:[String]=["15 minutos antes","30 minutos antes","1 hora antes","1 dia antes","Nunca"],
         icons:[String:String]=[:]){
        self.row=row;self.viewport=viewport
        self._expanded=expanded;self._selection=selection
        self.options=options;self.icons=icons
    }

    var body:some View {
        let width=min(250,max(1,viewport.width-32))
        let right=max(width+8,min(viewport.width-8,row.maxX-4))
        let top:CGFloat=72
        let bottom=max(top+1,viewport.height-12)
        let height=min(max(42*CGFloat(options.count),itemHeight*CGFloat(options.count)+20),bottom-top)
        // Prefer opening upwards, with the lower edge on the value's centre.
        // On a short viewport or with the keyboard visible, keep it reachable.
        let up=row.midY-height>=top || row.midY-top>=bottom-row.midY
        let desiredY=up ? row.midY-height:row.midY
        let finalY=min(max(top,desiredY),bottom-height)
        let target=CGRect(x:right-width,y:finalY,width:width,height:height)
        let startWidth=min(width,128)
        let origin=CGRect(x:right-startWidth,y:row.midY-18,width:startWidth,height:36)
        ZStack(alignment:.topLeading){
            if expanded {
                Color.black.opacity(0.002).contentShape(Rectangle())
                    .onTapGesture{expanded=false}
                    .accessibilityHidden(true)
            }
            PixelEventReminderSurface(progress:expanded ? 1:0,
                origin:origin,target:target,up:up,expanded:expanded,
                itemHeight:max(42,itemHeight),
                options:options,icons:icons,selection:selection,onSelect:{option in
                    selection=option
                    expanded=false
                })
                .animation(reduceMotion ? nil:.linear(duration:expanded ? 0.43:0.30),value:expanded)
                .allowsHitTesting(expanded)
                .accessibilityHidden(!expanded)
        }.frame(width:viewport.width,height:viewport.height,alignment:.topLeading)
            .accessibilityAction(.escape){expanded=false}
    }
}

private struct PixelEventReminderSurface: View, Animatable {
    var progress:CGFloat
    let origin:CGRect
    let target:CGRect
    let up:Bool
    let expanded:Bool
    let itemHeight:CGFloat
    let options:[String]
    let icons:[String:String]
    let selection:String
    let onSelect:(String)->Void

    var animatableData:CGFloat {
        get { progress }
        set { progress=newValue }
    }
    var body:some View {
        let p=min(1,max(0,progress))
        let t=min(1,max(0,(p-0.10)/0.90))
        let m=1-CGFloat(pow(Double(1-t),2.3))
        let w=origin.width+(target.width-origin.width)*m
        let h=origin.height+(target.height-origin.height)*m
        let x=origin.maxX-w
        let edge=(up ? origin.maxY:origin.minY)+((up ? target.maxY:target.minY)-(up ? origin.maxY:origin.minY))*m
        let y=up ? edge-h:edge
        let alpha=min(1,max(0,(p-0.35)/0.45))
        let shape=RoundedRectangle(cornerRadius:18+12*m,style:.continuous)
        ScrollView {
            VStack(spacing:0){
                ForEach(options,id:\.self){option in
                    Button {onSelect(option)} label:{
                        HStack(spacing:10){
                            Image(systemName:"checkmark")
                                .font(.system(size:15,weight:.semibold))
                                .foregroundStyle(pixelInk)
                                .opacity(option==selection ? 1:0)
                                .frame(width:18)
                                .accessibilityHidden(true)
                            if let icon=icons[option]{
                                Image(systemName:icon).font(.system(size:17))
                                    .foregroundStyle(pixelInk).frame(width:22)
                                    .accessibilityHidden(true)
                            }
                            Text(option).font(.body)
                                .foregroundStyle(pixelInk)
                                .fixedSize(horizontal:false,vertical:true)
                            Spacer(minLength:0)
                        }.padding(.horizontal,18).frame(minHeight:itemHeight)
                            .contentShape(Rectangle())
                    }.buttonStyle(.plain)
                        .accessibilityAddTraits(option==selection ? .isSelected:[])
                }
            }.padding(.vertical,10)
        }.scrollIndicators(.hidden)
            .frame(width:target.width,height:target.height)
            .opacity(alpha)
            .allowsHitTesting(expanded && p>0.92)
            .frame(width:w,height:h,alignment:up ? .bottomTrailing:.topTrailing)
            .clipped()
            .clipShape(shape)
            .pixelGlass(shape)
            .opacity(min(1,p*5))
            .position(x:x+w/2,y:y+h/2)
    }
}

// Track actual scroll displacement, not mere gesture activity. The material
// fades in only once the cover starts to travel behind the pinned header.
private struct PixelEventScrollOffsetKey:PreferenceKey {
    static var defaultValue:CGFloat?{nil}
    static func reduce(value:inout CGFloat?,nextValue:()->CGFloat?){
        if let next=nextValue(){value=next}
    }
}
private struct PixelEventScrollTracking:ViewModifier {
    @Binding var offset:CGFloat
    @ViewBuilder func body(content:Content)->some View{
        if #available(iOS 18.0,*) {
            content.onScrollGeometryChange(for:CGFloat.self){geometry in
                max(0,geometry.contentOffset.y+geometry.contentInsets.top)
            }action:{_,value in offset=value}
        }else{
            content.onPreferenceChange(PixelEventScrollOffsetKey.self){value in
                if let value{offset=max(0,value)}
            }
        }
    }
}

private struct PixelEventCallTypeAnchor:PreferenceKey{
    static var defaultValue:Anchor<CGRect>?{nil}
    static func reduce(value:inout Anchor<CGRect>?,nextValue:()->Anchor<CGRect>?){
        value=nextValue() ?? value
    }
}

private struct PixelEventDiscardConfirmation:View{
    @Environment(\.pixelAccent) private var accent
    let onDiscard:()->Void
    let onContinue:()->Void
    var body:some View{
        ZStack{
            Color.black.opacity(0.48).ignoresSafeArea().accessibilityHidden(true)
            VStack(alignment:.leading,spacing:18){
                VStack(alignment:.leading,spacing:8){
                    Text("Deseja sair sem salvar?").font(.system(size:18,weight:.semibold)).foregroundStyle(pixelInk)
                    Text("Os detalhes do evento serão apagados.").font(.system(size:16)).foregroundStyle(pixelMuted)
                        .fixedSize(horizontal:false,vertical:true)
                }.padding(.horizontal,14)
                VStack(spacing:8){
                    Button(action:onDiscard){
                        Text("Descartar evento").font(.system(size:17,weight:.semibold))
                            .foregroundStyle(Color(red:1,green:0.36,blue:0.38))
                            .frame(maxWidth:.infinity,minHeight:48)
                            .background(pixelInk.opacity(0.12),in:Capsule())
                    }.buttonStyle(.plain)
                    Button(action:onContinue){
                        Text("Continuar editando").font(.system(size:17,weight:.semibold))
                            .foregroundStyle(pixelInk).frame(maxWidth:.infinity,minHeight:48)
                            .background(accent,in:Capsule())
                    }.buttonStyle(.plain)
                }
            }.padding(16).padding(.top,6)
                .frame(maxWidth:320)
                .pixelGlass(RoundedRectangle(cornerRadius:32,style:.continuous))
                .padding(.horizontal,24)
                .accessibilityElement(children:.contain)
        }
    }
}
