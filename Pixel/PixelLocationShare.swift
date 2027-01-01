import SwiftUI
import UIKit
import CoreLocation
import MapKit

struct PixelLocationFix {
    let latitude:Double
    let longitude:Double
    let horizontalAccuracy:Double
    let timestamp:Date
    let approximate:Bool

    var isRecent:Bool{
        abs(Date().timeIntervalSince(timestamp))<=120
    }
    var latitudeText:String{
        String(format:approximate ? "%.3f":"%.5f",latitude)
    }
    var longitudeText:String{
        String(format:approximate ? "%.3f":"%.5f",longitude)
    }
}
enum PixelLocationState {
    case idle
    case requestingPermission
    case locating
    case ready(PixelLocationFix)
    case denied
    case restricted
    case unavailable(String)
}

/// Core Location one-shot session. Requests foreground access only, receives
/// exactly one delivery from requestLocation(), and cancels on sheet dismissal
/// or app backgrounding. No heading, visits, region monitoring, geocoder,
/// cached coordinate database, or ongoing location updates are used. The
/// share sheet displays Apple's native map for the explicitly opened feature.
@MainActor final class PixelOneShotLocation:NSObject,ObservableObject,CLLocationManagerDelegate {
    @Published private(set) var state:PixelLocationState = .idle
    private let manager=CLLocationManager()
    private var active=false
    private var requestedPermission=false
    private var wantsFix=false
    private var pending=false
    private var timeout:Task<Void,Never>?

    override init(){
        super.init()
        manager.delegate=self
        manager.desiredAccuracy=kCLLocationAccuracyNearestTenMeters
    }

    var fix:PixelLocationFix?{
        if case .ready(let value)=state{return value}
        return nil
    }

    func start(){
        guard !active else{return}
        active=true
        manager.delegate=self
        wantsFix=true
        requestedPermission=false
        evaluateAuthorization()
    }

    func retry(){
        guard active else{return}
        cancelPending()
        wantsFix=true
        requestedPermission=false
        evaluateAuthorization()
    }

    func stop(){
        active=false
        wantsFix=false
        cancelPending()
        manager.delegate=nil
        state = .idle
    }

    private func cancelPending(){
        pending=false
        timeout?.cancel()
        timeout=nil
        manager.stopUpdatingLocation()
    }

    private func evaluateAuthorization(){
        guard active else{return}
        switch manager.authorizationStatus{
        case .notDetermined:
            state = .requestingPermission
            // Native prompt appears only while this explicitly opened share
            // sheet is active, never merely while browsing a chat.
            if !requestedPermission{
                requestedPermission=true
                manager.requestWhenInUseAuthorization()
            }
        case .authorizedAlways,.authorizedWhenInUse:
            if case .denied=state{wantsFix=true}
            if case .restricted=state{wantsFix=true}
            if wantsFix && !pending{requestOneFix()}
        case .denied:
            wantsFix=false
            cancelPending()
            state = .denied
        case .restricted:
            wantsFix=false
            cancelPending()
            state = .restricted
        @unknown default:
            wantsFix=false
            cancelPending()
            state = .unavailable("A autorização de localização não está disponível nesta versão do iOS.")
        }
    }

    private func requestOneFix(){
        wantsFix=false
        pending=true
        state = .locating
        timeout?.cancel()
        timeout=Task{ @MainActor [weak self] in
            try? await Task.sleep(for:.seconds(24))
            guard !Task.isCancelled,let self,self.active,self.pending else{return}
            self.cancelPending()
            self.state = .unavailable("Não foi possível obter sua localização a tempo. Tente novamente.")
        }
        manager.requestLocation()
    }

    // Core Location invokes delegate methods on the run loop where its manager
    // was created. Dispatch to the main actor explicitly for observable state.
    nonisolated func locationManagerDidChangeAuthorization(_ manager:CLLocationManager){
        Task { @MainActor [weak self] in self?.evaluateAuthorization() }
    }

    nonisolated func locationManager(_ manager:CLLocationManager,didUpdateLocations locations:[CLLocation]){
        Task { @MainActor [weak self] in
            self?.receive(locations)
        }
    }

    nonisolated func locationManager(_ manager:CLLocationManager,didFailWithError error:Error){
        let denied=(error as? CLError)?.code == .denied
        Task { @MainActor [weak self] in
            guard let self,self.active,self.pending else{return}
            self.cancelPending()
            if denied {
                self.state = self.manager.authorizationStatus == .restricted ? .restricted:.denied
            }else{
                self.state = .unavailable("Sua posição não pôde ser encontrada agora. Verifique os Serviços de Localização e tente novamente.")
            }
        }
    }

    private func receive(_ locations:[CLLocation]){
        guard active,pending else{return}
        let valid=locations.filter{
            CLLocationCoordinate2DIsValid($0.coordinate)
            && $0.coordinate.latitude.isFinite
            && $0.coordinate.longitude.isFinite
            && $0.horizontalAccuracy.isFinite
            && $0.horizontalAccuracy>=0
            && abs(Date().timeIntervalSince($0.timestamp))<=120
        }.max(by:{$0.timestamp<$1.timestamp})
        cancelPending()
        guard let location=valid else{
            state = .unavailable("O iPhone não retornou uma localização recente e válida. Tente novamente.")
            return
        }
        // Pass the location delivered by iOS as-is; no inferred address or
        // artificially improved precision. Reduced accuracy is respected.
        state = .ready(PixelLocationFix(latitude:location.coordinate.latitude,
                                       longitude:location.coordinate.longitude,
                                       horizontalAccuracy:location.horizontalAccuracy,
                                       timestamp:location.timestamp,
                                       approximate:manager.accuracyAuthorization == .reducedAccuracy))
    }

    /// Recheck permission and freshness right before the explicit send.
    func takeFixForSharing()->PixelLocationFix?{
        guard active else{return nil}
        guard manager.authorizationStatus == .authorizedWhenInUse
                || manager.authorizationStatus == .authorizedAlways else{
            evaluateAuthorization()
            return nil
        }
        guard let fix,fix.isRecent else{
            state = .unavailable("Essa posição não é mais recente. Atualize sua localização antes de enviar.")
            return nil
        }
        // If the person changed from precise to approximate access meanwhile,
        // don't share a previously acquired more precise fix.
        if !fix.approximate && manager.accuracyAuthorization == .reducedAccuracy{
            state = .unavailable("A precisão autorizada mudou. Atualize para usar a nova localização aproximada.")
            return nil
        }
        return fix
    }
}

// This identity is independent of the panel position and its gesture.
private struct PixelLocationCameraKey:Equatable {
    let latitude:Double
    let longitude:Double
    let accuracy:Double
    let timestamp:Date
    init(_ fix:PixelLocationFix){
        latitude=fix.latitude;longitude=fix.longitude
        accuracy=fix.horizontalAccuracy;timestamp=fix.timestamp
    }
}

@MainActor private struct PixelSendingMap:UIViewRepresentable {
    let fix:PixelLocationFix?
    let reset:Bool
    let live:Bool
    let initials:String
    let photo:Data?
    let accent:Color
    let bottom:CGFloat
    let size:CGSize
    let fallback:MKCoordinateRegion

    @MainActor final class Coordinator:NSObject,MKMapViewDelegate {
        var key:PixelLocationCameraKey?
        var pinned:MKPointAnnotation?
        var live=false
        var initials=""
        var photo:Data?
        var accent=Color.blue
        var inset:CGFloat = -1
        func mapView(_ mapView:MKMapView,viewFor annotation:MKAnnotation)->MKAnnotationView?{
            guard let point=annotation as? MKPointAnnotation,point === pinned else{return nil}
            if live{
                let view=MKAnnotationView(annotation:point,reuseIdentifier:nil)
                let content=UIHostingConfiguration {
                    VStack(spacing:-2){
                        PixelLiveLocationAvatar(initials:self.initials,photo:self.photo,size:48)
                        ZStack{
                            Circle().fill(.white.opacity(0.85))
                            Circle().fill(self.accent).frame(width:14,height:14)
                            Circle().fill(.white).frame(width:4,height:4)
                        }.frame(width:22,height:22)
                    }.frame(width:88,height:88)
                }.margins(.all,0).makeContentView()
                view.frame=CGRect(x:0,y:0,width:88,height:88)
                content.frame=view.bounds
                content.backgroundColor = .clear
                content.isUserInteractionEnabled=false
                view.addSubview(content)
                view.centerOffset=CGPoint(x:0,y:-34)
                view.accessibilityLabel="Localização simulada"
                return view
            }
            let view=MKMarkerAnnotationView(annotation:point,reuseIdentifier:nil)
            view.markerTintColor=UIColor(accent)
            view.titleVisibility = .visible
            return view
        }
    }
    func makeCoordinator()->Coordinator{Coordinator()}
    func makeUIView(context:Context)->MKMapView{
        let map=MKMapView(frame:CGRect(origin:.zero,size:size))
        map.delegate=context.coordinator
        map.showsUserLocation=false
        map.showsCompass=false
        map.accessibilityLabel="Mapa da Apple"
        map.setRegion(fallback,animated:false)
        return map
    }
    func updateUIView(_ map:MKMapView,context:Context){
        let state=context.coordinator
        // A discrete attribution margin, never the interactive displacement.
        let inset=max(0,min(bottom,size.height-100))
        if abs(state.inset-inset)>0.5{
            state.inset=inset
            UIView.performWithoutAnimation{
                map.layoutMargins=UIEdgeInsets(top:4,left:8,bottom:inset+4,right:8)
            }
        }
        guard let fix else{
            if let old=state.pinned{map.removeAnnotation(old);state.pinned=nil}
            if reset && state.key != nil{
                state.key=nil
                map.setRegion(fallback,animated:false)
            }
            return
        }
        let key=PixelLocationCameraKey(fix)
        let changed=state.key != key
        guard changed || state.pinned == nil || state.live != live else{return}
        guard size.width>=64,size.height>=100 else{return}
        if let old=state.pinned{map.removeAnnotation(old)}
        state.live=live;state.initials=initials;state.photo=photo;state.accent=accent
        let point=MKPointAnnotation()
        point.coordinate=CLLocationCoordinate2D(latitude:fix.latitude,longitude:fix.longitude)
        point.title=live ? nil:(fix.approximate ? "Localização aproximada":"Localização atual")
        state.pinned=point
        map.addAnnotation(point)
        guard changed else{return}
        state.key=key
        let centre=MKMapPoint(point.coordinate)
        let span=max(350,min(40_000,fix.horizontalAccuracy*4))*MKMapPointsPerMeterAtLatitude(fix.latitude)
        let rect=MKMapRect(x:centre.x-span/2,y:centre.y-span/2,width:span,height:span)
        map.setVisibleMapRect(rect,edgePadding:UIEdgeInsets(top:44,left:16,bottom:inset+12,right:16),animated:false)
    }
    static func dismantleUIView(_ map:MKMapView,coordinator:Coordinator){
        map.delegate=nil
    }
}

// The large sheet owns the map and search. Only this child observes a drag.
private struct PixelLocationStops:Equatable {
    enum Level:Equatable {case low,middle,high}
    let low:CGFloat
    let middle:CGFloat
    let high:CGFloat
    init(height:CGFloat,live:Bool,compactContent:CGFloat=258,bottom:CGFloat=0){
        high=max(1,height-min(12,height*0.02))
        // The location action, its accuracy subtitle and lower safe area must
        // fit at the collapsed stop, not just the first two rows.
        let compactMinimum = live ? 166 : max(166,compactContent+bottom)
        low=min(compactMinimum,high*0.46)
        middle=min(high,max(low+min(50,(high-low)/2),high*(live ? 0.64:0.58)))
    }
    func height(_ level:Level)->CGFloat{
        switch level{case .low:return low;case .middle:return middle;case .high:return high}
    }
    func visual(_ level:Level,dy:CGFloat)->CGFloat{
        guard dy.isFinite else{return height(level)}
        let h=height(level)-dy
        if h<low{return max(1,low-min(6,(low-h)*0.1))}
        if h>high{return high+min(3,(h-high)*0.1)}
        return h
    }
    func snap(_ level:Level,dy:CGFloat,predicted:CGFloat)->Level{
        guard dy.isFinite,predicted.isFinite,abs(dy)>=10 else{return level}
        let momentum=dy*predicted>0 ? min(90,max(0,abs(predicted)-abs(dy))*0.30):0
        let distance=abs(dy)+momentum
        if dy<0{
            if level == .high{return .high}
            let target:Level = level == .low ? .middle:.high
            if level == .low && -dy>middle-low+0.5*(high-middle){return .high}
            return distance>=min(65,max(22,(height(target)-height(level))*0.24)) ? target:level
        }
        if level == .low{return .low}
        let target:Level = level == .high ? .middle:.low
        if level == .high && dy>high-middle+0.5*(middle-low){return .low}
        return distance>=min(65,max(22,(height(level)-height(target))*0.24)) ? target:level
    }
    func normalizedVelocity(_ level:Level,dy:CGFloat,target:Level,velocity:CGFloat)->Double{
        let remaining=visual(level,dy:dy)-height(target)
        guard abs(remaining)>12,velocity.isFinite else{return 0}
        return Double(max(0,min(22,velocity/remaining)))
    }
}

private struct PixelLocationTray<Content:View>:View {
    let stops:PixelLocationStops
    @Binding var level:PixelLocationStops.Level
    let bottom:CGFloat
    let content:Content
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.scenePhase) private var scene
    @GestureState private var active=false
    @State private var drag:CGFloat=0
    @State private var vertical:Bool?
    private var upper:PixelLocationStops.Level{level == .low ? .middle:.high}
    private var lower:PixelLocationStops.Level{level == .high ? .middle:.low}
    private func settle(_ target:PixelLocationStops.Level,velocity:CGFloat=0){
        let speed=stops.normalizedVelocity(level,dy:drag,target:target,velocity:velocity)
        let omega=2*Double.pi/0.32
        let spring:Animation? = reduced ? nil:.interpolatingSpring(mass:1,stiffness:omega*omega,damping:2*0.84*omega,initialVelocity:speed)
        vertical=nil
        withAnimation(spring){level=target;drag=0}
    }
    private var pan:some Gesture{
        DragGesture(minimumDistance:6,coordinateSpace:.global)
            .updating($active){_,flag,_ in flag=true}
            .onChanged{v in
                if vertical == nil{vertical=abs(v.translation.height)>abs(v.translation.width)}
                if vertical == true{drag=v.translation.height}
            }
            .onEnded{v in
                guard vertical == true else{vertical=nil;return}
                let target=stops.snap(level,dy:v.translation.height,predicted:v.predictedEndTranslation.height)
                settle(target,velocity:v.velocity.height)
            }
    }
    var body:some View{
        let h=stops.visual(level,dy:reduced ? 0:drag)
        VStack(spacing:0){
            Capsule().fill(pixelMuted.opacity(0.72)).frame(width:40,height:5)
                .padding(.top,6)
                .frame(maxWidth:.infinity).frame(height:32,alignment:.top)
                .contentShape(Rectangle())
                .highPriorityGesture(pan)
                .onTapGesture{settle(level == .high ? .middle:upper)}
                .accessibilityElement(children:.ignore)
                .accessibilityLabel("Altura das opções de localização")
                .accessibilityValue(level == .high ? "Expandida":level == .low ? "Recolhida":"Intermediária")
                .accessibilityAddTraits(.isButton)
                .accessibilityAction{settle(level == .high ? .middle:upper)}
                .accessibilityAdjustableAction{direction in
                    switch direction{
                    case .increment:settle(upper)
                    case .decrement:settle(lower)
                    @unknown default:break
                    }
                }
            ScrollView{
                content.padding(.bottom,bottom)
            }
            .scrollDismissesKeyboard(.interactively)
            .scrollBounceBehavior(.basedOnSize)
            .allowsHitTesting(!active)
        }
        .frame(maxWidth:.infinity).frame(height:h,alignment:.top)
        .background(accountSheetBackground)
        .clipShape(UnevenRoundedRectangle(topLeadingRadius:32,topTrailingRadius:32))
        .contentShape(UnevenRoundedRectangle(topLeadingRadius:32,topTrailingRadius:32))
        .onChange(of:active){_,value in if !value && vertical != nil{settle(level)}}
        .onChange(of:scene){_,value in if value != .active{vertical=active ? false:nil;drag=0}}
        .onChange(of:stops){_,_ in vertical=active ? false:nil;drag=0}
        .accessibilityAction(.escape){if level != .low{settle(lower)}}
    }
}

struct PixelLocationShareSheet:View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.pixelAccent) private var accent
    @Environment(\.openURL) private var openURL
    @EnvironmentObject private var model:PixelStore
    @AppStorage("pixel.demo.avatar") private var avatarIndex=0
    @StateObject private var session=PixelOneShotLocation()
    @StateObject private var mapSnapshotter=PixelLocationMapSnapshotter()
    @Environment(\.colorScheme) private var colorScheme
    let onShare:(PixelLocationFix,Data?)->Bool
    var onRequest:(()->Bool)?=nil
    var recipientName:String="Você"
    var onLiveShare:((PixelLocationFix,Data?,PixelLiveLocationDuration,String)->Bool)?=nil
    @State private var liveNotice=false
    @State private var liveMode=false
    @State private var liveDuration:PixelLiveLocationDuration = .oneHour
    @State private var liveCaption=""
    @State private var requestFailed=false
    @State private var shareFailed=false
    @State private var addressQuery=""
    @State private var level:PixelLocationStops.Level = .middle
    @ScaledMetric(relativeTo:.body) private var compactLocationContent:CGFloat=258
    @FocusState private var captionFocused:Bool
    @FocusState private var addressFocused:Bool
    @State private var optionsReady=false
    private static let initialMapRegion=MKCoordinateRegion(
        center:CLLocationCoordinate2D(latitude:-14.2,longitude:-51.9),
        span:MKCoordinateSpan(latitudeDelta:60,longitudeDelta:60))
    @State private var info=false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body:some View{
        GeometryReader{geo in
            let bottom=min(44,max(0,geo.safeAreaInsets.bottom))
            let height=geo.size.height+bottom
            let stops=PixelLocationStops(height:height,live:liveMode,compactContent:compactLocationContent,bottom:bottom)
            ZStack(alignment:.bottom){
                VStack(spacing:0){
                    AccountHeader(title:"Enviar localização",left:.close,leftLabel:"Fechar",action:close){
                        PixelRoundButton(icon:"arrow.clockwise",label:"Atualizar localização"){session.retry()}.disabled(mapSnapshotter.working)
                    }.padding(.top,12)
                    PixelSearchField(text:$addressQuery,placeholder:"Pesquise ou insira um endereço",glass:false)
                        .padding(.horizontal,16).padding(.vertical,9)
                        .focused($addressFocused)
                        .onSubmit{addressFocused=false;info=true}
                    GeometryReader{mapGeo in
                        PixelSendingMap(fix:session.fix,reset:resetCamera,live:liveMode,
                            initials:pixelProfileInitials(model.profile.name),photo:model.profile.photoJPEG,
                            accent:accent,bottom:level == .low ? stops.low:stops.middle,
                            size:mapGeo.size,fallback:Self.initialMapRegion)
                            .frame(width:mapGeo.size.width,height:mapGeo.size.height)
                            .clipShape(UnevenRoundedRectangle(topLeadingRadius:24,topTrailingRadius:24))
                            .overlay(alignment:.topTrailing){
                                if liveMode{
                                    VStack(spacing:0){
                                        Button{info=true}label:{Image(systemName:"info.circle").font(.system(size:24)).frame(width:44,height:44)}
                                            .buttonStyle(.plain).accessibilityLabel("Sobre a localização")
                                        Rectangle().fill(pixelInk.opacity(0.1)).frame(width:36,height:0.5)
                                        Button{session.retry()}label:{Image(systemName:"location.fill").font(.system(size:23)).frame(width:44,height:44)}
                                            .buttonStyle(.plain).disabled(mapSnapshotter.working).accessibilityLabel("Atualizar posição")
                                    }.foregroundStyle(accent).pixelGlass(Capsule(),interactive:true).padding(10)
                                }else{
                                    VStack(spacing:6){
                                        PixelRoundButton(icon:"info.circle",size:36,glyph:19,label:"Sobre a localização"){info=true}
                                        PixelRoundButton(icon:"location.fill",size:36,glyph:18,label:"Atualizar posição"){session.retry()}.disabled(mapSnapshotter.working)
                                    }.padding(10)
                                }
                            }
                    }
                }
                .accessibilityHidden(level == .high)
                if optionsReady {
                    PixelLocationTray(stops:stops,level:$level,bottom:bottom,content:options)
                        .transition(.identity)
                }
            }
            .frame(width:geo.size.width,height:height)
            .clipped()
        }
        .onChange(of:level){_,value in
            if value != .low{addressFocused=false}
            if value == .low{captionFocused=false}
        }
        .onChange(of:captionFocused){_,focused in if focused{level = .high}}
        .onChange(of:addressFocused){_,focused in if focused{level = .low}}
        .background(accountSheetBackground.ignoresSafeArea())
        .allowsHitTesting(!liveNotice)
        .accessibilityHidden(liveNotice)
        .overlay{
            if liveNotice{
                PixelLiveLocationNotice(onCancel:{dismissLiveNotice()},onContinue:{
                    withAnimation(reduceMotion ? nil:.snappy(duration:0.28)){
                        liveNotice=false;liveMode=true;level = .middle;liveDuration = .oneHour;liveCaption=""
                    }
                },onLearnMore:{info=true})
                    .transition(.opacity)
            }
        }
        // The modal cannot be resized or dismissed by a swipe. Only the
        // inner handle above changes height; scrolling and map gestures remain.
        .presentationDetents([.large])
        .presentationContentInteraction(.scrolls)
        .interactiveDismissDisabled(true)
        .alert("Localização no Pixel",isPresented:$info){
            Button("OK",role:.cancel){}
        }message:{Text("O mapa da Apple pode precisar de internet para carregar. Apenas a localização autorizada e confirmada por você é registrada nesta conversa local. O pedido de localização é registrado apenas no dispositivo e não é enviado ao contato. Não há busca de endereços nem compartilhamento em tempo real nesta versão.")}
        .alert("Não foi possível registrar o pedido",isPresented:$requestFailed){Button("OK",role:.cancel){}}
        .alert("Não foi possível salvar a localização",isPresented:$shareFailed){Button("OK",role:.cancel){}}
        .presentationCornerRadius(38)
        .presentationDragIndicator(.hidden)
        .onAppear{if scenePhase == .active{session.start()}}
        // Stage the options separately from the native sheet entrance.
        .task {
            guard !optionsReady else{return}
            if !reduceMotion {
                do {try await Task.sleep(for:.milliseconds(440))} catch {return}
            }
            if !Task.isCancelled{optionsReady=true}
        }
        .onDisappear{mapSnapshotter.cancel();session.stop()}
        .onChange(of:scenePhase){_,phase in
            if phase == .background{mapSnapshotter.cancel();session.stop()}
            if phase == .active{session.start()}
        }
    }

    private func dismissLiveNotice(){
        withAnimation(reduceMotion ? nil:.easeInOut(duration:0.18)){liveNotice=false}
    }
    private var liveOptions:some View{
        VStack(alignment:.leading,spacing:17){
            HStack(spacing:12){
                PixelRoundButton(icon:"chevron.left",size:44,glyph:23,label:"Voltar"){
                    mapSnapshotter.cancel()
                    withAnimation(reduceMotion ? nil:.snappy(duration:0.28)){liveMode=false;level = .middle;liveCaption=""}
                }
                VStack(alignment:.leading,spacing:2){
                    Text("Compartilhar localização em tempo real").font(.system(size:15,weight:.semibold)).foregroundStyle(pixelInk)
                        .lineLimit(2)
                    Text("Com "+recipientName).font(.system(size:12)).foregroundStyle(pixelMuted).lineLimit(1)
                }
                Spacer(minLength:0)
            }
            AccountCard(sheet:true){
                ForEach(PixelLiveLocationDuration.allCases){duration in
                    Button{liveDuration=duration}label:{
                        HStack{
                            Text(duration.title).font(.system(size:17)).foregroundStyle(pixelInk)
                            Spacer()
                            if liveDuration==duration{Image(systemName:"checkmark").font(.system(size:19,weight:.semibold)).foregroundStyle(accent)}
                        }.padding(.horizontal,20).frame(minHeight:51).contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityAddTraits(liveDuration==duration ? .isSelected:[])
                    if duration != .eightHours{AccountDivider(leading:20)}
                }
            }
            HStack(spacing:7){
                TextField("Adicione uma legenda...",text:$liveCaption,axis:.vertical)
                    .focused($captionFocused).lineLimit(1...3).font(.system(size:16)).padding(.horizontal,12).padding(.vertical,9)
                    .frame(minHeight:39).background(pixelInk.opacity(0.14),in:Capsule())
                Button(action:shareLiveSimulation){
                    ZStack{
                        Circle().fill(accent)
                        if mapSnapshotter.working{ProgressView().tint(pixelAccentActionIconInk)}
                        else{Image(systemName:"paperplane.fill").rotationEffect(.degrees(45)).font(.system(size:20,weight:.semibold)).foregroundStyle(pixelAccentActionIconInk)}
                    }.frame(width:40,height:40)
                }.buttonStyle(.plain).disabled(session.fix==nil || mapSnapshotter.working)
                    .accessibilityLabel("Registrar compartilhamento local")
            }.padding(.top,17)
            Text("Prévia local · sem rastreamento em tempo real.").font(.caption2).foregroundStyle(pixelMuted).padding(.horizontal,2)
        }.padding(.horizontal,16).padding(.bottom,16)
    }
    private func shareLiveSimulation(){
        guard liveMode,!mapSnapshotter.working,let fix=session.takeFixForSharing(),let onLiveShare else{return}
        let duration=liveDuration
        let caption=String(liveCaption.prefix(4000))
        mapSnapshotter.begin(latitude:fix.latitude,longitude:fix.longitude,accuracy:fix.horizontalAccuracy,dark:colorScheme == .dark,
            drawPin:false,size:CGSize(width:288,height:82)){jpeg in
            guard scenePhase == .active,liveMode,let current=session.takeFixForSharing(),
                  current.latitude==fix.latitude,current.longitude==fix.longitude else{return}
            guard onLiveShare(current,jpeg,duration,caption) else{shareFailed=true;return}
            session.stop();dismiss()
        }
    }

    private var resetCamera:Bool{
        switch session.state {
        case .idle,.denied,.restricted:return true
        default:return false
        }
    }
    @ViewBuilder private var options:some View{
        if liveMode{liveOptions}
        else{
        VStack(alignment:.leading,spacing:14){
            AccountCard(sheet:true){
                Button{withAnimation(reduceMotion ? nil:.easeInOut(duration:0.18)){liveNotice=true}}label:{
                    HStack(spacing:12){
                        PixelLocationRequestGlyph(ink:accent).frame(width:22,height:22)
                        Text("Compartilhar localização em tempo real").font(.body).lineLimit(1).foregroundStyle(accent).frame(maxWidth:.infinity,alignment:.leading)
                    }.padding(.horizontal,18).frame(minHeight:51).contentShape(Rectangle())
                }.buttonStyle(.plain).disabled(mapSnapshotter.working)
                AccountDivider()
                Button{requestLocation()}label:{AccountRow(title:"Solicitar localização",arrow:false,color:accent)}.buttonStyle(.plain).disabled(mapSnapshotter.working)
            }
            Text("Locais próximos").font(.subheadline).foregroundStyle(pixelMuted).padding(.leading,12)
            if let fix=session.fix{
                Button(action:share){
                    HStack(spacing:12){
                        Image(systemName:"location.circle.fill").foregroundStyle(accent).font(.system(size:28))
                        VStack(alignment:.leading,spacing:3){
                            Text(mapSnapshotter.working ? "Preparando prévia do mapa…":"Localização atual").font(.body.weight(.medium)).foregroundStyle(pixelInk)
                            Text(accuracyText(fix)).font(.caption).foregroundStyle(pixelMuted)
                        }
                        Spacer()
                        if mapSnapshotter.working{ProgressView().tint(accent)}
                        else{Image(systemName:"chevron.right").foregroundStyle(pixelMuted)}
                    }.padding(14).frame(maxWidth:.infinity,alignment:.leading).background(accountSheetCard,in:RoundedRectangle(cornerRadius:18))
                }.buttonStyle(.plain).disabled(mapSnapshotter.working)
            }else{stateContent}
            Text("Mapa da Apple. A posição é registrada somente nesta conversa local; pesquisa de endereços e compartilhamento em tempo real ainda não estão disponíveis.").font(.caption).foregroundStyle(pixelMuted).padding(.horizontal,12)
        }.padding(.horizontal,16).padding(.bottom,14)
        }
    }

    @ViewBuilder private var stateContent:some View{
        switch session.state{
        case .idle,.requestingPermission:
            VStack(spacing:9){
                ProgressView().tint(accent)
                Text("Permitir acesso à localização").font(.headline)
                Text("Autorize somente enquanto usa o app, no aviso do iPhone.")
                    .font(.subheadline).foregroundStyle(pixelMuted)
                    .multilineTextAlignment(.center).fixedSize(horizontal:false,vertical:true)
            }.padding(16).frame(maxWidth:.infinity)
        case .locating:
            VStack(spacing:11){
                ProgressView().tint(accent)
                Text("Obtendo sua localização…").font(.headline)
                Text("Aguarde enquanto o iPhone encontra uma posição.")
                    .font(.subheadline).foregroundStyle(pixelMuted)
                    .multilineTextAlignment(.center)
            }.padding(16).frame(maxWidth:.infinity)
        case .ready(let fix):
            VStack(spacing:13){
                VStack(spacing:5){
                    Text(fix.approximate ? "Localização aproximada":"Sua localização atual")
                        .font(.title3.weight(.semibold))
                        .multilineTextAlignment(.center)
                    Text(accuracyText(fix))
                        .font(.subheadline).foregroundStyle(pixelMuted)
                        .multilineTextAlignment(.center)
                }.frame(maxWidth:.infinity)
                AccountCard(sheet:true){
                    coordinateRow(label:"Latitude",value:fix.latitudeText)
                    AccountDivider()
                    coordinateRow(label:"Longitude",value:fix.longitudeText)
                }
                Button{session.retry()}label:{
                    Label("Atualizar localização",systemImage:"arrow.clockwise")
                        .font(.body.weight(.medium)).foregroundStyle(accent)
                        .multilineTextAlignment(.center).frame(minHeight:44)
                }.buttonStyle(.plain)
            }
        case .denied:
            unavailable(title:"Acesso à localização desativado",
                        detail:"Permita o acesso durante o uso do aplicativo nos Ajustes do iPhone. Nenhuma posição foi adicionada à conversa.",
                        symbol:"location.slash"){
                Button{
                    if let url=URL(string:UIApplication.openSettingsURLString){openURL(url)}
                }label:{
                    Text("Abrir Ajustes").font(.body.weight(.semibold))
                        .foregroundStyle(accent).frame(minHeight:44)
                }.buttonStyle(.plain)
            }
        case .restricted:
            unavailable(title:"Localização restrita",
                        detail:"O iPhone não permite o acesso à localização neste momento. Isso pode resultar de controles parentais ou configurações do aparelho.",
                        symbol:"lock.shield"){EmptyView()}
        case .unavailable(let message):
            unavailable(title:"Localização indisponível",detail:message,symbol:"location.slash"){
                Button{session.retry()}label:{
                    Text("Tentar novamente").font(.body.weight(.semibold))
                        .foregroundStyle(accent).frame(minHeight:44)
                }.buttonStyle(.plain)
            }
        }
    }
    private func accuracyText(_ fix:PixelLocationFix)->String{
        // Display sensible precision only. Guard conversion for unusual
        // framework values; the raw coordinate itself remains unchanged.
        let meters=min(fix.horizontalAccuracy,10_000_000)
        if meters>=1000 {
            return String(format:"Precisão estimada: %.1f km",meters/1000)
        }
        return "Precisão estimada: \(max(1,Int(meters.rounded()))) m"
    }
    private func coordinateRow(label:String,value:String)->some View{
        HStack{
            Text(label).font(.body)
            Spacer(minLength:8)
            Text(value).font(.body.monospacedDigit()).foregroundStyle(pixelMuted)
        }.padding(.horizontal,18).padding(.vertical,12).frame(minHeight:51)
    }
    private func unavailable<V:View>(title:String,detail:String,symbol:String,@ViewBuilder action:()->V)->some View{
        VStack(spacing:13){
            Image(systemName:symbol).font(.system(size:31,weight:.medium)).foregroundStyle(pixelMuted).accessibilityHidden(true)
            Text(title).font(.title3.bold()).multilineTextAlignment(.center).fixedSize(horizontal:false,vertical:true)
            Text(detail).font(.subheadline).foregroundStyle(pixelMuted).multilineTextAlignment(.center).fixedSize(horizontal:false,vertical:true)
            action()
        }.frame(maxWidth:.infinity).padding(20).background(accountSheetCard,in:RoundedRectangle(cornerRadius:24))
    }
    private func requestLocation(){
        guard let onRequest else{info=true;return}
        guard onRequest() else{requestFailed=true;return}
        // No coordinate is read or sent by creating a request.
        session.stop();dismiss()
    }
    private func close(){mapSnapshotter.cancel();session.stop();dismiss()}
    private func share(){
        guard !mapSnapshotter.working,let fix=session.takeFixForSharing() else{return}
        // The map is requested only after the explicit share action, and
        // contains the exact authorized coordinate. No live tracking.
        mapSnapshotter.begin(latitude:fix.latitude,longitude:fix.longitude,accuracy:fix.horizontalAccuracy,dark:colorScheme == .dark){jpeg in
            guard scenePhase == .active,let current=session.takeFixForSharing(),
                  current.latitude==fix.latitude,current.longitude==fix.longitude else{return}
            // A map timeout does not fabricate tiles or lose the authorized
            // coordinate; a missing preview can be loaded explicitly later.
            guard onShare(current,jpeg) else{shareFailed=true;return}
            session.stop();dismiss()
        }
    }
}
