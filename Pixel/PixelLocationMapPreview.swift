import SwiftUI
import UIKit
import CoreLocation
import MapKit

/// A one-shot system map image of a coordinate that the user already
/// confirmed. No location manager is created and no additional GPS reading
/// occurs. The result is cached with the local location message.
@MainActor final class PixelLocationMapSnapshotter:ObservableObject{
    @Published private(set) var working=false
    private var job:MKMapSnapshotter?
    private var token:UUID?
    static let maxBytes=300_000

    func begin(latitude:Double,longitude:Double,accuracy:Double?,dark:Bool,drawPin:Bool=true,size:CGSize=CGSize(width:288,height:162),completion:@escaping(Data?)->Void){
        cancel()
        let coordinate=CLLocationCoordinate2D(latitude:latitude,longitude:longitude)
        guard latitude.isFinite,longitude.isFinite,CLLocationCoordinate2DIsValid(coordinate) else{completion(nil);return}
        let radius=max(350,min(40_000,(accuracy.flatMap{$0.isFinite && $0>=0 ? $0:nil} ?? 100)*4))
        let options=MKMapSnapshotter.Options()
        options.region=MKCoordinateRegion(center:coordinate,latitudinalMeters:radius,longitudinalMeters:radius*Double(size.width/max(1,size.height)))
        options.size=size
        options.scale=2
        options.traitCollection=UITraitCollection(userInterfaceStyle:dark ? .dark:.light)
        options.mapType = .standard
        // Keep the entire native map image, including its attribution.
        let snapshotter=MKMapSnapshotter(options:options)
        let id=UUID();token=id;job=snapshotter;working=true
        snapshotter.start{[weak self] snapshot,error in
            guard let self,self.token==id else{return}
            let image=error==nil ? snapshot.flatMap{Self.render($0,coordinate:coordinate,drawPin:drawPin)}:nil
            self.finish(id,image:image,completion:completion)
        }
        DispatchQueue.main.asyncAfter(deadline:.now()+6){[weak self] in
            guard let self,self.token==id else{return}
            self.job?.cancel()
            self.finish(id,image:nil,completion:completion)
        }
    }
    private func finish(_ id:UUID,image:Data?,completion:(Data?)->Void){
        guard token==id else{return}
        token=nil;job=nil;working=false
        completion(image)
    }
    func cancel(){
        token=nil;job?.cancel();job=nil;working=false
    }
    private static func render(_ snapshot:MKMapSnapshotter.Snapshot,coordinate:CLLocationCoordinate2D,drawPin:Bool)->Data?{
        let size=snapshot.image.size
        let point=snapshot.point(for:coordinate)
        guard size.width>0,size.height>0,point.x.isFinite,point.y.isFinite,
              CGRect(origin:.zero,size:size).contains(point) else{return nil}
        let format=UIGraphicsImageRendererFormat()
        format.scale=2;format.opaque=true
        let image=UIGraphicsImageRenderer(size:size,format:format).image{ctx in
            snapshot.image.draw(in:CGRect(origin:.zero,size:size))
            guard drawPin else{return}
            let g=ctx.cgContext
            // Classic pushpin: the tip, not its head, marks the coordinate.
            let head=CGPoint(x:point.x,y:point.y-29)
            g.saveGState()
            g.setShadow(offset:CGSize(width:3,height:4),blur:4,color:UIColor.black.withAlphaComponent(0.40).cgColor)
            g.setStrokeColor(UIColor(white:0.70,alpha:1).cgColor)
            g.setLineWidth(1.8);g.setLineCap(.round)
            g.move(to:CGPoint(x:head.x,y:head.y+5));g.addLine(to:point);g.strokePath()
            g.setFillColor(UIColor(red:1,green:0.21,blue:0.17,alpha:1).cgColor)
            g.fillEllipse(in:CGRect(x:head.x-7,y:head.y-7,width:14,height:14))
            g.restoreGState()
            g.setFillColor(UIColor.white.withAlphaComponent(0.93).cgColor)
            g.fillEllipse(in:CGRect(x:head.x-3.7,y:head.y-3.8,width:3,height:3))
        }
        for quality:CGFloat in [0.82,0.65,0.50]{
            if let data=image.jpegData(compressionQuality:quality),data.count<=maxBytes{return data}
        }
        return nil
    }
}

struct PixelLocationMapBubble<Stamp:View>:View{
    let message:Message
    let width:CGFloat
    var scale:CGFloat=1
    var loading=false
    var onLoad:(()->Void)?
    var onOpen:(()->Void)?=nil
    @ViewBuilder let stamp:()->Stamp
    static var darkBase:Color{Color(red:0.22,green:0.29,blue:0.36)}
    var body:some View{
        ZStack(alignment:.bottomTrailing){
            if let bytes=message.locationPreviewJPEG,let image=PixelImageCache.image(bytes){
                if let onOpen{
                    Button(action:onOpen){
                        Image(uiImage:image).resizable().scaledToFit()
                            .frame(width:width,height:width*9/16)
                            .contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityLabel("Abrir mapa da localização")
                }else{
                    Image(uiImage:image).resizable().scaledToFit()
                        .frame(width:width,height:width*9/16)
                }
            }else{
                Self.darkBase
                VStack(spacing:5*scale){
                    if loading{ProgressView().tint(.white)}
                    else{Image(systemName:"mappin.circle.fill").font(.system(size:28*scale)).foregroundStyle(.red)}
                    Text(loading ? "Preparando mapa…" : "Mapa indisponível")
                        .font(.system(size:13*scale,weight:.medium)).foregroundStyle(.white)
                    HStack(spacing:10*scale){
                        if let onOpen{
                            Button("Abrir mapa",action:onOpen)
                                .font(.system(size:12*scale,weight:.semibold)).foregroundStyle(.white)
                                .frame(minHeight:30*scale).buttonStyle(.plain)
                        }
                        if !loading,let onLoad{
                            Button("Carregar mapa",action:onLoad)
                                .font(.system(size:12*scale,weight:.semibold)).foregroundStyle(.white)
                                .frame(minHeight:30*scale).buttonStyle(.plain)
                        }
                    }
                }.frame(maxWidth:.infinity,maxHeight:.infinity)
            }
            // A full-width vertical scrim gives the map attribution and timestamp
            // the same contrast, with no visible seam across the card.
            LinearGradient(colors:[.clear,.black.opacity(0.60)],startPoint:.top,endPoint:.bottom)
                .frame(width:width,height:width*0.17).allowsHitTesting(false)
            stamp().foregroundStyle(.white).padding(.trailing,10*scale).padding(.bottom,6*scale)
        }
        .frame(width:max(1,width),height:max(1,width*9/16))
        .clipped()
        .accessibilityElement(children:.combine)
        .accessibilityLabel("Prévia da localização registrada"+(message.locationPreviewJPEG == nil ? ", mapa indisponível":""))
    }
}

/// Detail view of the coordinate saved in a normal location message. Only
/// explicit map navigation/search actions can send a query to map services;
/// there is no fresh GPS access or background location tracking.
struct PixelStaticLocationDetails:View{
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.pixelAccent) private var accent
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let message:Message
    let senderName:String
    @State private var position:MapCameraPosition
    @State private var geocoder=CLGeocoder()
    @State private var title="Localização"
    @State private var subtitle="Posição registrada"
    @State private var showCallout=true
    @State private var showActions=false
    @State private var showSearch=false
    @State private var query=""
    @State private var searchRequest:MKLocalSearch?
    @State private var searchTask:Task<Void,Never>?
    @State private var searchFailed=false
    @FocusState private var searchFocused:Bool

    init(message:Message,senderName:String){
        self.message=message;self.senderName=senderName
        _position=State(initialValue:Self.initialPosition(message))
    }
    private static func coordinate(_ message:Message)->CLLocationCoordinate2D?{
        guard let lat=message.locationLatitude,let lon=message.locationLongitude,
              lat.isFinite,lon.isFinite else{return nil}
        let c=CLLocationCoordinate2D(latitude:lat,longitude:lon)
        return CLLocationCoordinate2DIsValid(c) ? c:nil
    }
    private var coordinate:CLLocationCoordinate2D?{Self.coordinate(message)}
    private static func initialPosition(_ message:Message)->MapCameraPosition{
        guard let coordinate=coordinate(message) else{return .automatic}
        return .region(MKCoordinateRegion(center:coordinate,latitudinalMeters:350,longitudinalMeters:350))
    }
    private var coordinateString:String?{
        guard let c=coordinate else{return nil}
        return String(format:"%.6f,%.6f",locale:Locale(identifier:"en_US_POSIX"),c.latitude,c.longitude)
    }
    private var appleURL:URL?{
        coordinateString.flatMap{URL(string:"https://maps.apple.com/?ll="+$0)}
    }
    var body:some View{
        VStack(spacing:0){
            header
            if let c=coordinate{
                Map(position:$position,interactionModes:.all){
                    Annotation("",coordinate:c,anchor:.bottom){pin.offset(y:11)}
                }
                .mapStyle(.standard)
                .safeAreaInset(edge:.bottom,spacing:0){
                    Color.clear.frame(height:56).allowsHitTesting(false).accessibilityHidden(true)
                }
                .overlay(alignment:.bottom){bottomControls.padding(.horizontal,12).padding(.bottom,8)}
                .accessibilityLabel("Mapa da localização registrada")
            }else{
                Text("Localização indisponível").frame(maxWidth:.infinity,maxHeight:.infinity)
            }
        }
        .background(accountSheetBackground.ignoresSafeArea())
        .allowsHitTesting(!showActions).accessibilityHidden(showActions)
        .overlay(alignment:.bottom){
            if showActions{actionPanel.transition(.opacity)}
        }
        .toolbar(.hidden,for:.navigationBar)
        .modifier(PixelGroupTabHidden())
        .task{await lookupAddress()}
        .onDisappear{geocoder.cancelGeocode();searchTask?.cancel();searchRequest?.cancel()}
        .alert("Nenhum local encontrado",isPresented:$searchFailed){Button("OK",role:.cancel){}}
    }
    private var header:some View{
        AccountHeaderLayout{
            AccountCircleButton(icon:.back,label:"Voltar"){dismiss()}
            VStack(spacing:2){
                Text(title).font(.system(size:17,weight:.semibold)).lineLimit(1)
                Text(subtitle).font(.system(size:11)).foregroundStyle(pixelMuted).lineLimit(1)
            }.multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
            Color.clear.frame(width:44,height:44).accessibilityHidden(true)
        }.padding(.horizontal,16).padding(.top,2)
            .background(pixelAdaptiveColor(dark:0x1B2028,light:0xF2F2F7).ignoresSafeArea(edges:.top))
            .background(PixelNativeBackGestureBridge().frame(width:0,height:0))
    }
    private var pin:some View{
        VStack(spacing:0){
            if showCallout{
                VStack(spacing:-2){
                    HStack(spacing:0){
                        Button{openActions()}label:{
                            Image(systemName:"car.fill").font(.system(size:22))
                                .foregroundStyle(pixelAccentActionIconInk).frame(width:44,height:49)
                                .background(accent)
                        }.buttonStyle(.plain).accessibilityLabel("Abrir opções de navegação")
                        Text(senderName).font(.system(size:16)).lineLimit(2)
                            .padding(.horizontal,10).frame(minHeight:49)
                    }.background(accountSheetCard)
                        .clipShape(RoundedRectangle(cornerRadius:8))
                    Image(systemName:"triangle.fill").font(.system(size:17)).rotationEffect(.degrees(180))
                        .foregroundStyle(accountSheetCard)
                }.shadow(color:.black.opacity(0.25),radius:7,x:0,y:4)
            }
            Button{
                withAnimation(reduceMotion ? nil:.easeInOut(duration:0.18)){showCallout.toggle()}
            }label:{
                ZStack(alignment:.top){
                    ZStack{
                        Circle().fill(.white.opacity(0.85))
                        Circle().fill(accent).frame(width:15,height:15)
                        Circle().fill(.white).frame(width:4,height:4)
                    }.frame(width:22,height:22).offset(y:26)
                    Capsule().fill(Color(white:0.72)).frame(width:2,height:31).offset(y:5)
                    Circle().fill(Color(red:1,green:0.21,blue:0.17)).frame(width:14,height:14)
                        .overlay(alignment:.topLeading){Circle().fill(.white).frame(width:4,height:4).padding(3)}
                }.frame(width:44,height:48).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityLabel("Localização de "+senderName)
                .accessibilityHint("Mostra ou oculta as opções")
        }
    }
    private var bottomControls:some View{
        HStack(spacing:12){
            if let appleURL{
                ShareLink(item:appleURL){
                    Image(systemName:"square.and.arrow.up").font(.system(size:20))
                        .foregroundStyle(pixelInk).frame(width:44,height:44).pixelGlass(Circle(),interactive:true)
                }.buttonStyle(.plain).accessibilityLabel("Compartilhar localização registrada")
            }
            Spacer(minLength:6)
            if showSearch{
                HStack(spacing:8){
                    Image(systemName:"magnifyingglass").foregroundStyle(pixelMuted)
                    TextField("Buscar",text:$query).focused($searchFocused).submitLabel(.search)
                        .onSubmit{runSearch()}
                    Button{
                        searchFocused=false;query=""
                        withAnimation(reduceMotion ? nil:.snappy(duration:0.25)){showSearch=false}
                    }label:{Image(systemName:"xmark.circle.fill").foregroundStyle(pixelMuted)}
                        .buttonStyle(.plain).accessibilityLabel("Fechar busca")
                }.padding(.horizontal,12).frame(width:180,height:44)
                    .pixelGlass(Capsule(),interactive:true)
                    .transition(.scale(scale:0.7,anchor:.trailing).combined(with:.opacity))
            }else{
                PixelRoundButton(icon:"ellipsis",glyph:22,label:"Buscar no mapa"){
                    withAnimation(reduceMotion ? nil:.snappy(duration:0.25)){showSearch=true}
                }
            }
        }
    }
    private func openActions(){
        searchFocused=false
        withAnimation(reduceMotion ? nil:.snappy(duration:0.25)){showActions=true}
    }
    private func closeActions(){
        withAnimation(reduceMotion ? nil:.snappy(duration:0.25)){showActions=false}
    }
    private var actionPanel:some View{
        ZStack(alignment:.bottom){
            Color.black.opacity(0.40).ignoresSafeArea()
                .onTapGesture{closeActions()}.accessibilityHidden(true)
            VStack(spacing:16){
                AccountHeader(title:"Selecione uma ação",left:nil,action:{}){
                    AccountCircleButton(icon:.close,label:"Fechar"){closeActions()}
                }.padding(.top,14)
                AccountCard(sheet:true){
                    Button{openDestination(.apple)}label:{AccountRow(title:"Abrir com Mapas",arrow:false)}.buttonStyle(.plain)
                    AccountDivider()
                    Button{openDestination(.google)}label:{AccountRow(title:"Abrir com Google Maps",arrow:false)}.buttonStyle(.plain)
                    AccountDivider()
                    Button{openDestination(.waze)}label:{AccountRow(title:"Abrir com Waze",arrow:false)}.buttonStyle(.plain)
                }.padding(.horizontal,16)
            }.padding(.bottom,20)
                .frame(maxWidth:.infinity)
                .background{
                    UnevenRoundedRectangle(topLeadingRadius:38,topTrailingRadius:38)
                        .fill(accountSheetBackground).ignoresSafeArea(edges:.bottom)
                }
                .accessibilityAction(.escape){closeActions()}
        }.frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.bottom)
    }
    private enum Destination{case apple,google,waze}
    private func openDestination(_ destination:Destination){
        guard let c=coordinate,let text=coordinateString else{return}
        closeActions()
        switch destination{
        case .apple:
            let item=MKMapItem(placemark:MKPlacemark(coordinate:c))
            item.name=title
            item.openInMaps(launchOptions:nil)
        case .google:
            if let url=URL(string:"https://www.google.com/maps/search/?api=1&query="+text){openURL(url)}
        case .waze:
            if let url=URL(string:"https://www.waze.com/ul?ll="+text){openURL(url)}
        }
    }
    private func lookupAddress() async{
        guard let c=coordinate else{return}
        do{
            let results=try await geocoder.reverseGeocodeLocation(CLLocation(latitude:c.latitude,longitude:c.longitude),preferredLocale:Locale(identifier:"pt_BR"))
            guard !Task.isCancelled,let place=results.first else{return}
            title=place.thoroughfare ?? place.name ?? "Localização"
            let locality=[place.locality,place.administrativeArea].compactMap{$0}.joined(separator:" ")
            subtitle=locality.isEmpty ? "Posição registrada":locality
        }catch{/* Maintain the clearly labeled fallback if lookup is unavailable. */}
    }
    private func runSearch(){
        let text=query.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !text.isEmpty else{return}
        searchFocused=false;searchTask?.cancel();searchRequest?.cancel()
        let request=MKLocalSearch.Request()
        request.naturalLanguageQuery=text
        if let c=coordinate{request.region=MKCoordinateRegion(center:c,latitudinalMeters:25_000,longitudinalMeters:25_000)}
        let search=MKLocalSearch(request:request);searchRequest=search
        searchTask=Task{
            do{
                let response=try await search.start()
                guard !Task.isCancelled else{return}
                guard let point=response.mapItems.first?.placemark.coordinate else{searchFailed=true;return}
                withAnimation(reduceMotion ? nil:.easeInOut(duration:0.30)){
                    position = .region(MKCoordinateRegion(center:point,latitudinalMeters:800,longitudinalMeters:800))
                }
            }catch{if !Task.isCancelled{searchFailed=true}}
        }
    }
}
