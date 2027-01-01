import SwiftUI
import UIKit
import MapKit
import CoreLocation

/// Decorative vector map illustration (not a real geographic location).
struct PixelLiveLocationIllustration:View{
    var body:some View{
        ZStack{
            Canvas{ctx,size in
                let w=size.width,h=size.height
                func p(_ x:CGFloat,_ y:CGFloat)->CGPoint{CGPoint(x:x*w,y:y*h)}
                ctx.fill(Path(CGRect(origin:.zero,size:size)),with:.color(Color(red:0.77,green:0.94,blue:0.73)))
                var beige=Path();beige.move(to:p(0.54,0.57));beige.addLine(to:p(1,0.24));beige.addLine(to:p(1,1));beige.addLine(to:p(0.56,1));beige.closeSubpath()
                ctx.fill(beige,with:.color(Color(red:0.91,green:0.85,blue:0.78)))
                var water=Path();water.move(to:p(0.16,1));water.addLine(to:p(0.60,0.64));water.addLine(to:p(0.88,1));water.closeSubpath()
                ctx.fill(water,with:.color(Color(red:0.75,green:0.89,blue:0.97)))
                var road=Path();road.move(to:p(-0.05,0.99));road.addLine(to:p(1.1,0.22))
                ctx.stroke(road,with:.color(Color(red:1,green:0.95,blue:0.75)),style:StrokeStyle(lineWidth:w*0.13,lineCap:.round))
                var secondary=Path();secondary.move(to:p(0.55,0.65));secondary.addLine(to:p(0.97,1.08))
                ctx.stroke(secondary,with:.color(Color(red:1,green:0.95,blue:0.75)),style:StrokeStyle(lineWidth:w*0.07,lineCap:.round))
            }
            PixelLocationRequestGlyph(ink:Color(red:0.02,green:0.48,blue:1)).frame(width:36,height:36)
        }.frame(width:72,height:72).clipShape(Circle()).accessibilityHidden(true)
    }
}

struct PixelLiveLocationNotice:View{
    @Environment(\.pixelAccent) private var accent
    let onCancel:()->Void
    let onContinue:()->Void
    let onLearnMore:()->Void
    private var detail:AttributedString{
        var text=AttributedString("Quando disponível, essa função permite compartilhar sua localização durante o tempo escolhido e encerrar o compartilhamento a qualquer momento. Nesta versão do Pixel, o recurso é apenas uma simulação local. Nenhuma pessoa recebe sua posição e não há rastreamento em segundo plano.")
        var link=AttributedString(" Saiba mais")
        link.link=URL(string:"pixel-live-location://info")
        link.foregroundColor=accent
        link.font = .system(size:13.5,weight:.semibold)
        text.append(link)
        return text
    }
    var body:some View{
        GeometryReader{geo in
            ZStack{
                Color.black.opacity(0.68).ignoresSafeArea().accessibilityHidden(true)
                ViewThatFits(in:.vertical){
                    VStack(spacing:0){content;actions}.fixedSize(horizontal:false,vertical:true)
                    VStack(spacing:0){
                        ScrollView{content}.scrollIndicators(.hidden)
                            .frame(maxHeight:max(80,geo.size.height-116))
                        actions
                    }
                }.frame(width:min(270,max(180,geo.size.width-36)))
                    .background(pixelAdaptiveColor(dark:0x212121,light:0xF2F2F7),in:RoundedRectangle(cornerRadius:21,style:.continuous))
                    .clipShape(RoundedRectangle(cornerRadius:21,style:.continuous))
                    .accessibilityElement(children:.contain)
            }.frame(maxWidth:.infinity,maxHeight:.infinity)
        }
    }
    private var content:some View{
        VStack(spacing:11){
            PixelLiveLocationIllustration()
            Text("Compartilhar localização em tempo real")
                .font(.system(size:17,weight:.semibold)).foregroundStyle(pixelInk)
                .multilineTextAlignment(.center).fixedSize(horizontal:false,vertical:true)
            Text(detail).font(.system(size:13.5)).foregroundStyle(pixelInk)
                .multilineTextAlignment(.center).lineSpacing(2.5)
                .environment(\.openURL,OpenURLAction{_ in onLearnMore();return .handled})
                .fixedSize(horizontal:false,vertical:true)
        }.padding(.horizontal,19).padding(.top,16).padding(.bottom,16)
    }
    private var actions:some View{
        VStack(spacing:0){
            Rectangle().fill(pixelInk.opacity(0.08)).frame(height:0.5)
            Button(action:onCancel){Text("Cancelar").font(.system(size:17)).foregroundStyle(accent).frame(maxWidth:.infinity,minHeight:44).contentShape(Rectangle())}.buttonStyle(.plain)
            Rectangle().fill(pixelInk.opacity(0.08)).frame(height:0.5)
            Button(action:onContinue){Text("OK").font(.system(size:17,weight:.semibold)).foregroundStyle(accent).frame(maxWidth:.infinity,minHeight:44).contentShape(Rectangle())}.buttonStyle(.plain)
        }
    }
}

/// The profile marker is ornamental and reflects the fixed local coordinate.
/// A halo animates only while the local simulated sharing interval is active.
struct PixelLiveLocationAvatar:View{
    let initials:String
    let photo:Data?
    let size:CGFloat
    var active=true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    var body:some View{
        TimelineView(.animation(minimumInterval:1.0/24,paused:reduceMotion || !active || scenePhase != .active)){context in
            let phase=CGFloat(reduceMotion ? 0:context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy:2)/2)
            ZStack{
                if active{
                    Circle().fill(Color(red:0.12,green:0.80,blue:0.36).opacity(Double(0.16*(1-phase)))).frame(width:size*(1.2+phase*0.55),height:size*(1.2+phase*0.55))
                }
                Avatar(initials:initials,color:0,size:size,photoJPEG:photo)
                    .overlay{Circle().strokeBorder(.white,lineWidth:1.0)}
            }.frame(width:size,height:size)
        }.accessibilityHidden(true)
    }
}

struct PixelLiveLocationBubble<Stamp:View>:View{
    let message:Message
    let live:PixelLiveLocationMetadata
    let width:CGFloat
    var scale:CGFloat=1
    let ink:Color
    let secondary:Color
    let initials:String
    let photo:Data?
    var onStop:(()->Void)?
    var onOpen:(()->Void)?=nil
    @ViewBuilder let stamp:(Bool)->Stamp
    private let mapBase=Color(red:0.22,green:0.29,blue:0.36)
    private let detailsBase=Color(red:0.20,green:0.22,blue:0.24)
    var body:some View{
        PixelDeadlineView(deadline:live.stoppedAt == nil ? live.endsAt:nil){now in
            let active=live.isActive(at:now)
            let image=message.locationPreviewJPEG.flatMap { PixelImageCache.image($0) }
            let mapWidth=max(1,width-8*scale)
            // Match the entire cached snapshot to the inner card width, rather
            // than constraining its height independently (which letterboxes
            // the map after sharing ends). Keep the native map attribution.
            let mapRatio=image.map { $0.size.width>0 && $0.size.height>0 ? $0.size.height/$0.size.width : 82.0/288.0 } ?? 82.0/288.0
            let mapHeight=max(1,mapWidth*mapRatio)
            VStack(spacing:0){
                openableCard{
                VStack(spacing:0){
                    ZStack{
                        mapBase
                        if let image{
                            Image(uiImage:image).resizable().scaledToFit().frame(width:mapWidth,height:mapHeight)
                        }else{
                            Text("Mapa indisponível").font(.system(size:10*scale)).foregroundStyle(.white.opacity(0.7)).frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.bottomLeading).padding(5*scale)
                        }
                        if !active{Color.black.opacity(0.27)}
                        PixelLiveLocationAvatar(initials:initials,photo:photo,size:48*scale,active:active)
                    }.frame(width:mapWidth,height:mapHeight).clipped()
                    VStack(alignment:.leading,spacing:4*scale){
                        if !message.text.isEmpty{
                            Text(message.text).font(.system(size:15*scale)).foregroundStyle(.white).lineLimit(4)
                        }
                        HStack(alignment:.top,spacing:10*scale){
                            PixelLocationRequestGlyph(ink:active ? Color(red:0.12,green:0.80,blue:0.36):.white.opacity(0.75)).frame(width:19*scale,height:19*scale)
                            if active{
                                ChatPeekTextLayout(text:"Compartilhada por "+live.duration.title,font:15*scale,maxContent:max(1,width-55*scale),gap:5*scale,fillsProposal:true){
                                    Text("Compartilhada por "+live.duration.title).font(.system(size:15*scale)).foregroundStyle(.white.opacity(0.78)).fixedSize(horizontal:false,vertical:true)
                                    stamp(true).foregroundStyle(.white.opacity(0.62))
                                }
                            }else{
                                Text("Localização em tempo real terminou").font(.system(size:15*scale)).foregroundStyle(.white.opacity(0.78)).fixedSize(horizontal:false,vertical:true)
                                    .frame(maxWidth:.infinity,alignment:.leading)
                            }
                        }
                    }.padding(.horizontal,11*scale).padding(.vertical,12*scale)
                        .frame(maxWidth:.infinity,minHeight:62*scale,alignment:.leading)
                        .background(detailsBase.opacity(active ? 1:0.95))
                }.clipShape(RoundedRectangle(cornerRadius:16*scale,style:.continuous)).padding(4*scale)
                }
                if active{
                    if let onStop{
                        Button(action:onStop){Text("Parar de compartilhar").font(.system(size:16*scale)).foregroundStyle(ink).frame(maxWidth:.infinity,minHeight:44*scale).contentShape(Rectangle())}.buttonStyle(.plain)
                    }else{
                        Text("Parar de compartilhar").font(.system(size:16*scale)).foregroundStyle(ink).frame(maxWidth:.infinity,minHeight:43*scale)
                    }
                }else{
                    HStack{Spacer(minLength:0);stamp(false)}.padding(.horizontal,10*scale).padding(.bottom,6*scale).padding(.top,2*scale)
                }
            }.frame(width:max(1,width))
                .accessibilityHint("Simulação local de compartilhamento. Nenhuma posição é enviada em tempo real.")
        }
    }

    @ViewBuilder private func openableCard<Content:View>(@ViewBuilder content:()->Content)->some View{
        if let onOpen{
            Button(action:onOpen){content()}
                .buttonStyle(.plain)
                .accessibilityHint("Abre o mapa da localização registrada")
        }else{content()}
    }
}

/// Full-screen, interactive view of the already-recorded local position.
/// Opening this screen does not start a location session or transmit updates.
private enum PixelLiveMapMode:String,CaseIterable,Identifiable{
    case map="Mapa",hybrid="Híbrido",satellite="Satélite"
    var id:Self{self}
}
private struct PixelLiveMapFooterHeight:PreferenceKey{
    static var defaultValue:CGFloat=74
    static func reduce(value:inout CGFloat,nextValue:()->CGFloat){value=nextValue()}
}
struct PixelLiveLocationDetails:View{
    @Environment(\.dismiss) private var dismiss
    @Environment(\.pixelAccent) private var accent
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @EnvironmentObject private var model:PixelStore
    let chatID:UUID
    let initialMessage:Message
    let senderName:String
    let initials:String
    let photo:Data?
    @State private var position:MapCameraPosition
    @State private var showName=true
    @State private var mapMode:PixelLiveMapMode = .map
    @State private var traffic=false
    @State private var showSettings=false
    @State private var footerHeight:CGFloat=74
    @State private var info=false
    @State private var confirmStop=false

    init(chatID:UUID,message:Message,senderName:String,initials:String,photo:Data?){
        self.chatID=chatID;initialMessage=message
        self.senderName=senderName;self.initials=initials;self.photo=photo
        _position=State(initialValue:Self.initialPosition(message))
    }

    private var message:Message{
        model.chat(chatID)?.messages.first(where:{$0.id==initialMessage.id}) ?? initialMessage
    }
    private static func coordinate(_ message:Message)->CLLocationCoordinate2D?{
        guard let lat=message.locationLatitude,let lon=message.locationLongitude,
              lat.isFinite,lon.isFinite else{return nil}
        let value=CLLocationCoordinate2D(latitude:lat,longitude:lon)
        return CLLocationCoordinate2DIsValid(value) ? value:nil
    }
    private static func initialPosition(_ message:Message)->MapCameraPosition{
        guard let point=coordinate(message) else{return .automatic}
        let accuracy=message.locationAccuracy ?? 100
        let span=max(350,min(40_000,(accuracy.isFinite && accuracy>=0 ? accuracy:100)*4))
        return .region(MKCoordinateRegion(center:point,latitudinalMeters:span,longitudinalMeters:span))
    }
    private func recenter(){
        withAnimation(reduceMotion ? nil:.easeInOut(duration:0.32)){
            position=Self.initialPosition(message)
            showName=true
        }
    }
    var body:some View{
        PixelDeadlineView(deadline:message.liveLocationMetadata.flatMap{$0.stoppedAt == nil ? $0.endsAt:nil}){now in
            let live=message.liveLocationMetadata
            let active=live?.isActive(at:now)==true
            VStack(spacing:0){
                AccountHeader(title:"Localização em tempo real",left:.back,action:{dismiss()}){EmptyView()}
                    .padding(.top,2)
                    .background(pixelAdaptiveColor(dark:mapMode == .map ? 0x1B2028:0x1D2119,light:0xF2F2F7).ignoresSafeArea(edges:.top))
                GeometryReader{geo in
                    // Do not resize the MapKit renderer while opening or
                    // closing options. Keep attribution above the footer.
                    ZStack(alignment:.bottom){
                        if let point=Self.coordinate(message){
                            Map(position:$position,interactionModes:.all){
                                Annotation("",coordinate:point,anchor:.bottom){
                                    marker(active:active).offset(y:11)
                                }
                            }
                            .mapStyle(selectedMapStyle)
                            .safeAreaInset(edge:.bottom,spacing:0){
                                Color.clear.frame(height:footerHeight).allowsHitTesting(false).accessibilityHidden(true)
                            }
                            .frame(width:geo.size.width,height:geo.size.height)
                            .overlay(alignment:.topTrailing){controls.padding(10)}
                            .accessibilityLabel("Mapa da localização registrada")
                        }else{
                            ZStack{
                                Color(red:0.22,green:0.29,blue:0.36)
                                Text("Localização indisponível").foregroundStyle(.white).font(.subheadline)
                            }.frame(width:geo.size.width,height:geo.size.height)
                        }
                        Group{
                            if showSettings{settingsPanel}
                            else{statusFooter(active:active,live:live)}
                        }
                        .frame(maxWidth:.infinity)
                        .background{
                            GeometryReader{proxy in
                                Color.clear.preference(key:PixelLiveMapFooterHeight.self,value:proxy.size.height)
                            }
                        }
                        .background{
                            UnevenRoundedRectangle(topLeadingRadius:12,topTrailingRadius:12)
                                .fill(accountSheetBackground)
                                .ignoresSafeArea(edges:.bottom)
                        }
                    }.frame(width:geo.size.width,height:geo.size.height)
                        .onPreferenceChange(PixelLiveMapFooterHeight.self){height in
                            if height.isFinite,height>0,abs(height-footerHeight)>0.5{footerHeight=height}
                        }
                }
            }.background(accountSheetBackground.ignoresSafeArea())
        }
        .toolbar(.hidden,for:.navigationBar)
        .modifier(PixelGroupTabHidden())
        .alert("Sobre a localização",isPresented:$info){
            Button("OK",role:.cancel){}
        }message:{Text("Este mapa mostra apenas a posição registrada e confirmada anteriormente neste dispositivo. Não há atualização da posição, rastreamento em segundo plano ou compartilhamento com outras pessoas. O mapa da Apple pode precisar de internet.")}
        .confirmationDialog("Parar de compartilhar localização em tempo real?",isPresented:$confirmStop,titleVisibility:.visible){
            Button("Parar de compartilhar",role:.destructive){model.stopLiveLocationSimulation(initialMessage.id,in:chatID)}
            Button("Cancelar",role:.cancel){}
        }message:{Text("O compartilhamento local terminará nesta conversa.")}
    }

    private var selectedMapStyle:MapStyle{
        switch mapMode{
        case .map:return .standard(showsTraffic:traffic)
        case .hybrid:return .hybrid(showsTraffic:traffic)
        case .satellite:return .imagery
        }
    }

    private func setSettings(_ shown:Bool){
        withAnimation(reduceMotion ? nil:.snappy(duration:0.24)){showSettings=shown}
    }
    private var controls:some View{
        VStack(spacing:0){
            if !showSettings{
                Button{setSettings(true)}label:{
                    Image(systemName:"info.circle").font(.system(size:24)).frame(width:44,height:44)
                        .contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityLabel("Configurações do mapa")
                Rectangle().fill(pixelInk.opacity(0.1)).frame(width:36,height:0.5)
            }
            Button(action:recenter){
                Image(systemName:showSettings ? "location.fill":"location")
                    .font(.system(size:24)).frame(width:44,height:44)
                    .contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityLabel("Centralizar localização registrada")
        }.foregroundStyle(accent).pixelGlass(Capsule(),interactive:true)
    }

    private var settingsPanel:some View{
        VStack(spacing:0){
            HStack{
                Color.clear.frame(width:44,height:44).accessibilityHidden(true)
                Text("Configurações do mapa").font(.system(size:18,weight:.semibold))
                    .multilineTextAlignment(.center).frame(maxWidth:.infinity)
                    .accessibilityAddTraits(.isHeader)
                Button{setSettings(false)}label:{
                    Image(systemName:"xmark").font(.system(size:14,weight:.semibold))
                        .frame(width:22,height:22).background(pixelInk.opacity(0.15),in:Circle())
                        .frame(width:44,height:44).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityLabel("Fechar configurações do mapa")
            }.padding(.horizontal,16).padding(.top,6)
            Picker("Tipo de mapa",selection:$mapMode){
                ForEach(PixelLiveMapMode.allCases){mode in Text(mode.rawValue).tag(mode)}
            }.pickerStyle(.segmented).padding(.horizontal,16).padding(.top,12).padding(.bottom,16)
            Rectangle().fill(accountSheetCard).frame(height:6)
            Toggle("Trânsito",isOn:Binding(get:{mapMode != .satellite && traffic},set:{if mapMode != .satellite{traffic=$0}}))
                .tint(accent).disabled(mapMode == .satellite)
                .accessibilityHint(mapMode == .satellite ? "Disponível nos modos Mapa e Híbrido":"Mostra trânsito disponível no mapa")
                .padding(.horizontal,16).frame(minHeight:52)
            Rectangle().fill(pixelInk.opacity(0.15)).frame(height:1/UIScreen.main.scale).padding(.leading,16)
            Spacer(minLength:0)
        }.frame(height:218,alignment:.top)
            .accessibilityAction(.escape){setSettings(false)}
    }

    private func statusFooter(active:Bool,live:PixelLiveLocationMetadata?)->some View{
        VStack(spacing:4){
            Text(active ? "Localização em tempo real ativa":"Localização em tempo real terminou")
                .font(.system(size:17)).foregroundStyle(active ? accent:Color(red:1,green:0.31,blue:0.37))
                .multilineTextAlignment(.center)
            if let started=live?.startedAt{
                Text(lastUpdate(started)).font(.system(size:15)).foregroundStyle(pixelMuted)
                    .multilineTextAlignment(.center)
            }
            if active{
                Text("Simulação local").font(.caption).foregroundStyle(pixelMuted)
                if message.mine{
                    Button("Parar de compartilhar"){confirmStop=true}
                        .foregroundStyle(Color(red:1,green:0.31,blue:0.37))
                        .font(.system(size:16,weight:.medium))
                        .frame(minHeight:44)
                }
            }
        }
        .padding(.horizontal,16).padding(.vertical,16)
        .accessibilityAction(named:Text("Sobre a localização")){info=true}
    }

    private func marker(active:Bool)->some View{
        VStack(spacing:0){
            if showName{
                VStack(spacing:-2){
                    Text(senderName).font(.system(size:16)).lineLimit(2)
                        .foregroundStyle(pixelInk).multilineTextAlignment(.center)
                        .padding(.horizontal,12).padding(.vertical,14)
                        .background(accountSheetCard,in:RoundedRectangle(cornerRadius:10))
                    Image(systemName:"triangle.fill").font(.system(size:17))
                        .rotationEffect(.degrees(180)).foregroundStyle(accountSheetCard)
                }.shadow(color:.black.opacity(0.24),radius:7,x:0,y:4)
                    .padding(.bottom,4)
            }
            Button{
                withAnimation(reduceMotion ? nil:.easeInOut(duration:0.18)){showName.toggle()}
            }label:{
                VStack(spacing:-2){
                    PixelLiveLocationAvatar(initials:initials,photo:photo,size:48,active:active)
                    ZStack{
                        Circle().fill(.white.opacity(0.90))
                        Circle().fill(accent).frame(width:14,height:14)
                        Circle().fill(.white).frame(width:4,height:4)
                    }.frame(width:22,height:22)
                }
            }.buttonStyle(.plain).accessibilityLabel(senderName)
                .accessibilityHint("Mostra ou oculta o nome no mapa")
        }
    }

    private func lastUpdate(_ date:Date)->String{
        let formatter=DateFormatter()
        formatter.locale=Locale(identifier:"pt_BR")
        formatter.dateFormat="HH:mm"
        let time=formatter.string(from:date)
        if Calendar.current.isDateInToday(date){return "Última atualização hoje às "+time}
        if Calendar.current.isDateInYesterday(date){return "Última atualização ontem às "+time}
        formatter.dateFormat="dd/MM/yyyy"
        return "Última atualização "+formatter.string(from:date)+" às "+time
    }
}
