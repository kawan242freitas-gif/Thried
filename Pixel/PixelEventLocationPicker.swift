import SwiftUI
import MapKit
import CoreLocation
import UIKit

struct PixelEventPlace:Codable,Equatable {
    var name:String
    var address:String
    var latitude:Double?
    var longitude:Double?
    var label:String { address.isEmpty || address==name ? name: name+" · "+address }
    var coordinate:CLLocationCoordinate2D?{
        guard let latitude,let longitude else{return nil}
        let c=CLLocationCoordinate2D(latitude:latitude,longitude:longitude)
        return CLLocationCoordinate2DIsValid(c) ? c:nil
    }
}
private struct PixelMapPlace:Identifiable {
    let id=UUID()
    let value:PixelEventPlace
    init(_ item:MKMapItem){
        value=PixelEventPlace(name:item.name ?? item.placemark.title ?? "Local",
            address:item.placemark.title ?? "",latitude:item.placemark.coordinate.latitude,
            longitude:item.placemark.coordinate.longitude)
    }
}

struct PixelEventLocationPicker:View{
    @Environment(\.dismiss) private var dismiss
    @Environment(\.pixelAccent) private var accent
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var locator=PixelOneShotLocation()
    @State private var position:MapCameraPosition = .region(MKCoordinateRegion(
        center:CLLocationCoordinate2D(latitude:-14.2,longitude:-51.9),
        span:MKCoordinateSpan(latitudeDelta:60,longitudeDelta:60)))
    @State private var center:CLLocationCoordinate2D?
    @State private var address=""
    @State private var searchText=""
    @State private var results:[PixelMapPlace]=[]
    @State private var searching=false
    @State private var searchError=""
    @State private var searchTask:Task<Void,Never>?
    @State private var addressTask:Task<Void,Never>?
    @State private var searchRequest:MKLocalSearch?
    @State private var searchGeneration=0
    @State private var addressGeneration=0
    @State private var geocoder=CLGeocoder()
    @State private var followUser=true
    @State private var locatorStarted=false
    @State private var satellite=false
    @State private var info=false
    @State private var detent=1
    @GestureState private var drag:CGFloat=0
    @FocusState private var searchFocused:Bool

    var initial:PixelEventPlace?
    let onChoose:(PixelEventPlace?)->Void
    private var trimmed:String{searchText.trimmingCharacters(in:.whitespacesAndNewlines)}

    var body:some View {
        VStack(spacing:8){
            AccountHeader(title:"Selecionar local do evento",left:.close,leftLabel:"Fechar",action:{dismiss()}){
                PixelRoundButton(icon:"arrow.clockwise",glyph:20,label:"Atualizar locais"){refresh()}
            }.padding(.top,10)
            searchBar.padding(.horizontal,16)
            GeometryReader{geo in
                let h=geo.size.height
                let expanded=max(min(62,h),h-8)
                let stops:[CGFloat]=[min(62,h),min(max(h*0.56,150),expanded),expanded]
                let current=min(h,max(stops[0],stops[detent]-drag))
                ZStack(alignment:.bottom){
                    mapSurface
                        .frame(height:max(90,h-current+16))
                        .frame(maxHeight:.infinity,alignment:.top)
                    nearbyPanel(height:current,stops:stops)
                }.clipped()
            }
        }.background(accountSheetBackground.ignoresSafeArea())
            .presentationCornerRadius(38)
            .task {
                if let initial,let c=initial.coordinate{
                    followUser=false
                    focus(c,address:initial.address.isEmpty ? initial.name:initial.address)
                }else{locator.start();locatorStarted=true}
            }
            .onReceive(locator.$state){state in
                guard followUser,case .ready(let fix)=state else{return}
                followUser=false
                focus(CLLocationCoordinate2D(latitude:fix.latitude,longitude:fix.longitude))
            }
            .onChange(of:searchText){_,query in
                if !query.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty {
                    followUser=false;detent=2;runSearch(delay:0.38)
                }else{runSearch(delay:0.25)}
            }
            .onChange(of:scenePhase){_,phase in
                if phase == .background{locator.stop();locatorStarted=false}
            }
            .onDisappear{
                locator.stop();searchTask?.cancel();addressTask?.cancel()
                searchRequest?.cancel();geocoder.cancelGeocode()
            }
            .confirmationDialog("Tipo de mapa",isPresented:$info,titleVisibility:.visible){
                Button("Mapa padrão"){satellite=false}
                Button("Satélite"){satellite=true}
                Button("Cancelar",role:.cancel){}
            }
    }

    private var searchBar:some View{
        HStack(spacing:9){
            Image(systemName:"magnifyingglass").font(.system(size:16)).foregroundStyle(pixelMuted)
            TextField("Pesquise ou insira um endereço",text:$searchText)
                .font(.system(size:15)).submitLabel(.search).focused($searchFocused)
                .onSubmit{searchFocused=false;runSearch(delay:0)}
            if !searchText.isEmpty{
                Button{searchText="";searchFocused=false;detent=1}label:{
                    Image(systemName:"xmark.circle.fill").foregroundStyle(pixelMuted)
                }.buttonStyle(.plain).accessibilityLabel("Limpar pesquisa")
            }
        }.padding(.horizontal,14).frame(height:44)
            .background(pixelSurface(0.16),in:Capsule())
    }

    private var mapSurface:some View{
        ZStack(alignment:.topTrailing){
            Map(position:$position,interactionModes:.all){
                ForEach(results.prefix(14)){place in
                    if let c=place.value.coordinate{
                        Annotation("",coordinate:c){
                            Button{
                                searchFocused=false;followUser=false
                                focus(c,address:place.value.address)
                            }label:{
                                Image(systemName:"mappin.circle.fill").font(.system(size:20))
                                    .foregroundStyle(pixelInk,accent).shadow(radius:2)
                            }.buttonStyle(.plain).accessibilityLabel(place.value.name)
                        }.annotationTitles(.hidden)
                    }
                }
            }
            .mapStyle(satellite ? .hybrid:.standard)
            .onMapCameraChange(frequency:.onEnd){context in
                guard position.positionedByUser else{return}
                followUser=false
                let c=context.region.center
                center=c
                lookupAddress(c)
                if trimmed.isEmpty{runSearch(delay:0.4)}
            }
            .mapControls{MapCompass();MapScaleView()}
            if center != nil{
                VStack(spacing:3){
                    Button{
                        chooseCenter()
                    }label:{
                        VStack(spacing:3){
                            Text("Enviar essa localização").font(.system(size:13,weight:.semibold))
                            if !address.isEmpty{Text(address).font(.system(size:11)).lineLimit(1).foregroundStyle(pixelMuted)}
                        }.foregroundStyle(pixelInk).padding(.horizontal,10).padding(.vertical,7)
                            .background(Color.black.opacity(0.87),in:RoundedRectangle(cornerRadius:9))
                    }.buttonStyle(.plain)
                    Image(systemName:"mappin.circle.fill").font(.system(size:31,weight:.medium))
                        .foregroundStyle(pixelInk,accent).shadow(radius:2)
                }.frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.center)
            }
            VStack(spacing:0){
                Button{info=true}label:{Image(systemName:"info.circle").font(.system(size:19)).frame(width:40,height:39)}
                    .buttonStyle(.plain).accessibilityLabel("Tipo de mapa")
                Rectangle().fill(pixelInk.opacity(0.13)).frame(width:28,height:0.5)
                Button{recenter()}label:{Image(systemName:"location.fill").font(.system(size:18)).frame(width:40,height:39)}
                    .buttonStyle(.plain).accessibilityLabel("Minha localização")
            }.foregroundStyle(accent).pixelGlass(RoundedRectangle(cornerRadius:17))
                .padding(12)
        }
    }

    private func nearbyPanel(height:CGFloat,stops:[CGFloat])->some View{
        VStack(alignment:.leading,spacing:0){
            VStack(spacing:7){
                Capsule().fill(pixelInk.opacity(0.34)).frame(width:36,height:4)
                Text(trimmed.isEmpty ? "Locais próximos":"Resultados da pesquisa")
                    .font(.system(size:15)).foregroundStyle(pixelMuted)
                    .frame(maxWidth:.infinity,alignment:.leading)
            }.padding(.top,5).padding(.horizontal,16).padding(.bottom,8)
                .frame(minHeight:48).contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance:8)
                    .updating($drag){v,state,_ in state=v.translation.height}
                    .onEnded{v in
                        let current=stops[detent]-v.predictedEndTranslation.height
                        let next=stops.indices.min(by:{abs(stops[$0]-current)<abs(stops[$1]-current)}) ?? detent
                        withAnimation(reduceMotion ? nil:.snappy(duration:0.28)){detent=next}
                    })
                .accessibilityAdjustableAction{direction in
                    withAnimation{if direction == .increment{detent=min(2,detent+1)}else if direction == .decrement{detent=max(0,detent-1)}}
                }
            ScrollView{
                VStack(spacing:0){
                    if center != nil{
                        Button{chooseCenter()}label:{
                            resultRow("Selecionar essa localização",subtitle:address.isEmpty ? "Ponto marcado no mapa":address,icon:"mappin.circle.fill",selected:true)
                        }.buttonStyle(.plain)
                    }else{permissionHint}
                    if !trimmed.isEmpty{
                        Button{onChoose(PixelEventPlace(name:trimmed,address:"",latitude:nil,longitude:nil))}label:{
                            resultRow("Usar endereço digitado",subtitle:trimmed,icon:"text.bubble",selected:false)
                        }.buttonStyle(.plain)
                    }
                    if searching{ProgressView("Pesquisando…").frame(maxWidth:.infinity).padding(16)}
                    else if !searchError.isEmpty{Text(searchError).font(.footnote).foregroundStyle(pixelMuted).padding(16)}
                    ForEach(results){place in
                        Rectangle().fill(pixelInk.opacity(0.09)).frame(height:0.5).padding(.leading,60)
                        Button{onChoose(place.value)}label:{
                            resultRow(place.value.name,subtitle:place.value.address,icon:"mappin.circle.fill",selected:false)
                        }.buttonStyle(.plain)
                    }
                    if initial != nil{
                        Button(role:.destructive){onChoose(nil)}label:{
                            Text("Remover localização").foregroundStyle(.red).padding(15).frame(maxWidth:.infinity)
                        }.buttonStyle(.plain)
                    }
                }.background(pixelSurface(0.13),in:RoundedRectangle(cornerRadius:18)).padding(.horizontal,12).padding(.bottom,15)
            }.scrollIndicators(.hidden).scrollDismissesKeyboard(.interactively)
        }.frame(height:height,alignment:.top)
            .background(accountSheetBackground,in:RoundedRectangle(cornerRadius:28))
            .clipShape(RoundedRectangle(cornerRadius:28))
    }

    @ViewBuilder private var permissionHint:some View {
        switch locator.state{
        case .requestingPermission,.locating:
            ProgressView("Obtendo localização…").frame(maxWidth:.infinity).padding(16)
        case .denied,.restricted:
            VStack(alignment:.leading,spacing:7){
                Text("Localização não autorizada").font(.system(size:15,weight:.semibold))
                Text("Pesquise um endereço ou mova o mapa. Você também pode autorizar nos Ajustes.")
                    .font(.footnote).foregroundStyle(pixelMuted)
                Button("Abrir Ajustes"){if let url=URL(string:UIApplication.openSettingsURLString){UIApplication.shared.open(url)}}
                    .foregroundStyle(accent)
            }.frame(maxWidth:.infinity,alignment:.leading).padding(14)
        default:
            Text("Pesquise um endereço ou centralize o mapa para selecionar o local.")
                .font(.footnote).foregroundStyle(pixelMuted).frame(maxWidth:.infinity,alignment:.leading).padding(14)
        }
    }

    private func resultRow(_ title:String,subtitle:String,icon:String,selected:Bool)->some View{
        HStack(spacing:11){
            Image(systemName:icon).font(.system(size:21))
                .foregroundStyle(selected ? accent:.white)
                .frame(width:34,height:34)
                .background(pixelSurface(0.20),in:Circle())
            VStack(alignment:.leading,spacing:3){
                Text(title).font(.system(size:16)).foregroundStyle(pixelInk).lineLimit(1)
                if !subtitle.isEmpty{Text(subtitle).font(.system(size:12)).foregroundStyle(pixelMuted).lineLimit(1)}
            }
            Spacer(minLength:0)
        }.padding(.horizontal,14).frame(minHeight:54).contentShape(Rectangle())
    }

    private func refresh(){if let center{lookupAddress(center)};runSearch(delay:0)}
    private func recenter(){
        searchFocused=false;searchText="";followUser=true;detent=1
        // start() is idempotent; retry() works after permission or a prior fix.
        if locatorStarted{locator.retry()}else{locator.start();locatorStarted=true}
    }
    private func focus(_ c:CLLocationCoordinate2D,address known:String=""){
        center=c;address=known
        position = .region(MKCoordinateRegion(center:c,latitudinalMeters:1000,longitudinalMeters:1000))
        lookupAddress(c)
        if trimmed.isEmpty{runSearch(delay:0.15)}
    }
    private func chooseCenter(){
        guard let c=center else{return}
        let fallback=String(format:"%.4f, %.4f",c.latitude,c.longitude)
        onChoose(PixelEventPlace(name:address.isEmpty ? fallback:address,address:"",latitude:c.latitude,longitude:c.longitude))
    }
    private func lookupAddress(_ c:CLLocationCoordinate2D){
        addressTask?.cancel();geocoder.cancelGeocode()
        addressGeneration+=1
        let generation=addressGeneration
        let previous=address
        address=""
        addressTask=Task{@MainActor in
            try? await Task.sleep(for:.milliseconds(300))
            guard !Task.isCancelled else{return}
            do{
                let found=try await geocoder.reverseGeocodeLocation(CLLocation(latitude:c.latitude,longitude:c.longitude))
                guard !Task.isCancelled,addressGeneration==generation else{return}
                if let place=found.first{
                    let names=[place.thoroughfare,place.subThoroughfare,place.locality,place.administrativeArea].compactMap{$0}
                    address=names.isEmpty ? previous:names.joined(separator:", ")
                }
            }catch{if !Task.isCancelled,addressGeneration==generation{address=""}}
        }
    }
    private func runSearch(delay:Double){
        searchTask?.cancel();searchRequest?.cancel();searchGeneration+=1
        let generation=searchGeneration,query=trimmed,location=center
        guard !query.isEmpty || location != nil else{results=[];searching=false;return}
        searching=true;searchError=""
        searchTask=Task{@MainActor in
            try? await Task.sleep(for:.seconds(delay))
            guard !Task.isCancelled else{return}
            let request:MKLocalSearch
            if !query.isEmpty{
                let q=MKLocalSearch.Request();q.naturalLanguageQuery=query
                if let location{q.region=MKCoordinateRegion(center:location,latitudinalMeters:25000,longitudinalMeters:25000)}
                request=MKLocalSearch(request:q)
            }else if let location{
                request=MKLocalSearch(request:MKLocalPointsOfInterestRequest(center:location,radius:3000))
            }else{return}
            searchRequest=request
            do{
                let response=try await request.start()
                guard !Task.isCancelled,searchGeneration==generation else{return}
                results=Array(response.mapItems.prefix(30)).map(PixelMapPlace.init)
                searchError=results.isEmpty ? "Nenhum local encontrado. Tente outro endereço.":""
                searching=false
            }catch{
                guard !Task.isCancelled,searchGeneration==generation else{return}
                results=[];searching=false;searchError="Não foi possível buscar locais. Confira a internet ou digite um endereço."
            }
        }
    }
}
