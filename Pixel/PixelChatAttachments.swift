import SwiftUI
import Photos
import UIKit

enum PixelChatAttachment: String, CaseIterable {
    case photos="Fotos", camera="Câmera", location="Localização", contact="Contato"
    case document="Documento", poll="Enquete", event="Evento", pix="Pix"
    var symbol:String {
        switch self {
        case .photos:return "photo.on.rectangle.angled"
        case .camera:return "camera.fill"
        case .location:return "mappin.circle.fill"
        case .contact:return "person.crop.circle"
        case .document:return "doc.fill"
        case .poll:return "chart.bar.xaxis"
        case .event:return "calendar"
        case .pix:return "diamond.inset.filled"
        }
    }
    var color:Color {
        switch self {
        case .photos:return Color(red:0.28,green:0.65,blue:0.99)
        case .camera,.contact:return pixelInk
        case .location:return Color(red:0.09,green:0.79,blue:0.59)
        case .document:return Color(red:0.0,green:0.65,blue:0.89)
        case .poll:return Color(red:1,green:0.71,blue:0.26)
        case .event:return Color(red:1,green:0.16,blue:0.28)
        case .pix:return Color(red:0.15,green:0.77,blue:0.37)
        }
    }
}

private let attachmentSurface = pixelAdaptiveColor(dark:0x171818,light:0xF5F5F5)
private let attachmentButton = pixelAdaptiveColor(dark:0x2D2E2E,light:0xE6E7E7)

// The footer reserves its original compact height. The same grid can extend
// above the composer without resizing the message history for every drag tick.
struct PixelAttachmentSlot:PreferenceKey {
    static var defaultValue:Anchor<CGRect>? { nil }
    static func reduce(value:inout Anchor<CGRect>?,nextValue:()->Anchor<CGRect>?){
        if let next=nextValue(){value=next}
    }
}

struct PixelPanelStops {
    enum Level:Equatable { case compact, middle, full }
    let compact:CGFloat
    let middle:CGFloat
    let full:CGFloat
    init(compact:CGFloat,available:CGFloat,viewport:CGFloat) {
        self.compact=max(1,compact)
        full=max(self.compact,available)
        let span=full-self.compact
        middle=span < 112 ? full : min(full-56,max(self.compact+56,viewport*0.602))
    }
    func height(_ level:Level)->CGFloat {
        switch level {case .compact:return compact;case .middle:return middle;case .full:return full}
    }
    func visual(_ level:Level,dy:CGFloat)->CGFloat {
        let raw=height(level)-dy
        if raw>full{return full+min(5,(raw-full)*0.12)}
        if raw<compact{return max(1,compact-min(level == .compact ? 85:5,max(0,compact-raw)*(level == .compact ? 0.75:0.12)))}
        return raw
    }
    func reveal(_ h:CGFloat)->CGFloat {
        min(1,max(0,(h-compact)/min(134,max(1,middle-compact))))
    }
    func spread(_ h:CGFloat)->CGFloat {
        if full == middle {return reveal(h)}
        return min(1,max(0,(h-middle)/(full-middle)))
    }
    func gridInset(_ h:CGFloat)->CGFloat {177.5-111.5*reveal(h)}
    func releaseSpeed(from h:CGFloat,to target:Level,velocity:CGFloat)->Double {
        let travel=h-height(target)
        guard abs(travel)>12,velocity.isFinite else{return 0}
        return Double(max(0,min(22,velocity/travel)))
    }
    func destination(_ level:Level,dy:CGFloat,predicted:CGFloat)->Level? {
        guard dy.isFinite,predicted.isFinite,abs(dy)>=12 else{return level}
        let speed=dy*predicted>0 ? min(150,abs(predicted-dy)*0.34):0
        let distance=abs(dy)+speed
        if dy>0 {
            switch level {
            case .full:
                if distance<44{return .full}
                return middle == full || dy>full-middle+0.52*(middle-compact) ? .compact:.middle
            case .middle:return distance>34 ? .compact:.middle
            case .compact:return distance>62 ? nil:.compact
            }
        }
        guard distance>=32 else{return level}
        switch level {
        case .full:return .full
        case .middle:return .full
        case .compact:
            return middle == full || distance>middle-compact+0.25*(full-middle) || predicted < -410 ? .full:.middle
        }
    }
    static func captures(_ level:Level,dx:CGFloat,dy:CGFloat,header:Bool)->Bool {
        guard dx.isFinite,dy.isFinite,abs(dy)>abs(dx) else{return false}
        // Compact shortcuts keep their existing swipe-to-expand gesture.
        // Once the gallery opens, only the actual header can resize it:
        // scrolling at either edge of either grid never moves the card.
        if level == .compact{return true}
        guard header else{return false}
        return level != .full || dy>0
    }
}

struct PixelChatAttachmentPanel:View {
    @ObservedObject var library:StatusPhotoLibrary
    @Binding var hd:Bool
    let stops:PixelPanelStops
    let bottomInset:CGFloat
    let onAction:(PixelChatAttachment)->Void
    let onAsset:(PHAsset)->Void
    let onSystemPicker:()->Void
    let onClose:()->Void
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var level:PixelPanelStops.Level = .compact
    @GestureState private var touching=false
    @State private var owns:Bool?
    @State private var dy:CGFloat=0
    @State private var lastDrag:TimeInterval = -1
    private var tapAllowed:Bool { owns == nil && ProcessInfo.processInfo.systemUptime-lastDrag>0.08 && !library.loading }
    private var next:PixelPanelStops.Level { stops.middle == stops.full ? .full:.middle }
    private var lower:PixelPanelStops.Level {
        level == .full && stops.middle != stops.full ? .middle:.compact
    }
    private func settle(_ target:PixelPanelStops.Level?,velocity:CGFloat=0) {
        owns=nil
        guard let target else{onClose();return}
        let speed=stops.releaseSpeed(from:stops.visual(level,dy:dy),to:target,velocity:velocity)
        let omega=2*Double.pi/(target == .compact ? 0.27:0.34)
        let animation:Animation? = reduced ? nil : .interpolatingSpring(
            mass:1,stiffness:omega*omega,damping:2*0.78*omega,initialVelocity:speed)
        withAnimation(animation){level=target;dy=0}
    }
    private func pan(header:Bool)->AnyGesture<DragGesture.Value> {
        let gesture = DragGesture(minimumDistance:9,coordinateSpace:.global)
            .updating($touching){_,state,_ in state=true}
            .onChanged{v in
                let t=v.translation
                if owns == nil {
                    owns=PixelPanelStops.captures(level,dx:t.width,dy:t.height,header:header)
                }
                if owns == true {dy=t.height}
            }
            .onEnded{v in
                lastDrag=ProcessInfo.processInfo.systemUptime
                guard owns == true else{owns=nil;return}
                settle(stops.destination(level,dy:v.translation.height,predicted:v.predictedEndTranslation.height),velocity:v.velocity.height)
            }
        return AnyGesture(gesture)
    }
    var body:some View {
        let h=stops.visual(level,dy:reduced ? 0:dy)
        let compact=level == .compact
        ZStack(alignment:.bottom){
            dimmingBackdrop(height:h,compact:compact)
            attachmentCard(height:h,compact:compact)
        }.disabled(library.loading)
    }
    private func dimmingBackdrop(height:CGFloat,compact:Bool)->some View{
        let span:CGFloat=max(1,stops.middle-stops.compact)
        let fraction:CGFloat=min(1,max(0,(height-stops.compact)/span))
        let opacity=0.52*Double(fraction)
        return Color.black.opacity(opacity)
            .ignoresSafeArea()
            .contentShape(Rectangle()).onTapGesture{settle(.compact)}
            .allowsHitTesting(!compact).accessibilityHidden(true)
    }
    private func gallery(height:CGFloat,compact:Bool)->PixelChatPhotoGallery{
        let headerGesture:AnyGesture<DragGesture.Value>? = compact ? nil:pan(header:true)
        return PixelChatPhotoGallery(library:library,hd:$hd,onClose:{settle(.compact)},
            onSystemPicker:{if tapAllowed{onSystemPicker()}},
            onAsset:{asset in if tapAllowed{onAsset(asset)}},
            inlineInset:stops.gridInset(height),inlineReveal:stops.reveal(height),
            inlineFull:level == .full && owns != true,inlineBottom:bottomInset,
            inlineScrollEnabled:!compact && owns != true,
            headerPan:headerGesture,
            expand:{settle(next)})
    }
    private func cardContents(height:CGFloat,compact:Bool)->some View{
        let reveal=stops.reveal(height)
        return ZStack(alignment:.top){
            gallery(height:height,compact:compact)
            PixelAttachmentShortcuts(onAction:{action in
                guard tapAllowed else{return}
                if action == .photos{settle(next)}else{onAction(action)}
            },onExpand:{settle(next)})
            .offset(y:reduced ? 0 : -reveal*96)
            .opacity(Double(max(0,1-reveal*1.65)))
            .allowsHitTesting(compact && owns != true).accessibilityHidden(!compact)
        }
    }
    private func attachmentCard(height:CGFloat,compact:Bool)->some View{
        let spread=stops.spread(height)
        let mask:GestureMask=compact ? .all:.subviews
        return cardContents(height:height,compact:compact)
            .frame(maxWidth:.infinity).frame(height:height,alignment:.top)
            .background(attachmentSurface)
            .clipShape(RoundedRectangle(cornerRadius:32+5*spread,style:.continuous))
            .contentShape(Rectangle())
            // Disable the ancestor pan in both open gallery detents without
            // disabling the ScrollViews or the new header's own gesture.
            .simultaneousGesture(pan(header:false),including:mask)
            .onChange(of:touching){_,active in
                if !active && owns != nil {settle(level)}
            }
            .onChange(of:stops.full){_,_ in
                owns=nil;dy=0
                if level == .middle && stops.middle == stops.full {settle(.full)}
            }
            .accessibilityElement(children:.contain)
            .accessibilityAddTraits(compact ? []:.isModal)
            .accessibilityAction(.escape){if compact{onClose()}else{settle(lower)}}
            .accessibilityAction(named:Text("Expandir painel")){settle(compact ? next:.full)}
            .accessibilityAction(named:Text("Recolher painel")){settle(lower)}
            .accessibilityAction(named:Text("Fechar anexos")){onClose()}
            .padding(.horizontal,8*(1-spread))
            .overlay{if library.loading{ProgressView().padding(18).background(.regularMaterial,in:RoundedRectangle(cornerRadius:16))}}
    }
}

private struct PixelAttachmentShortcuts:View {
    let onAction:(PixelChatAttachment)->Void
    let onExpand:()->Void
    private let columns=Array(repeating:GridItem(.flexible(),spacing:2),count:4)
    var body:some View{
        VStack(spacing:0){
            Capsule().fill(pixelMuted.opacity(0.7)).frame(width:56,height:4)
                .frame(maxWidth:.infinity).frame(height:17).contentShape(Rectangle())
                .onTapGesture{onExpand()}
                .accessibilityLabel("Expandir galeria").accessibilityAddTraits(.isButton)
                .accessibilityAction{onExpand()}
            LazyVGrid(columns:columns,spacing:7) {
                ForEach(PixelChatAttachment.allCases,id:\.self){action in
                    Button{onAction(action)}label:{
                        VStack(spacing:7){
                            attachmentGlyph(action).frame(width:58,height:38)
                                .background(attachmentButton,in:Capsule())
                            Text(action.rawValue).font(.system(size:12)).foregroundStyle(pixelInk)
                                .lineLimit(1).minimumScaleFactor(0.75)
                        }.frame(maxWidth:.infinity,minHeight:64).contentShape(Rectangle())
                    }.buttonStyle(.plain)
                }
            }.padding(.horizontal,13.5).padding(.top,3.5).padding(.bottom,22.5)
        }
    }
    private func attachmentGlyph(_ action:PixelChatAttachment)->some View {
        let asset: String
        switch action {
        case .photos: asset = "AttachPhotos"
        case .camera: asset = "AttachCamera"
        case .location: asset = "AttachLocation"
        case .contact: asset = "AttachContact"
        case .document: asset = "AttachDocument"
        case .poll: asset = "AttachPoll"
        case .event: asset = "AttachEvent"
        case .pix: asset = "AttachPix"
        }
        let adaptive = action == .camera || action == .contact
        return Image(asset).renderingMode(adaptive ? .template : .original)
            .foregroundStyle(pixelInk.opacity(action == .camera ? 0.91 : (action == .contact ? 0.80 : 1)))
            .accessibilityHidden(true)
    }
}

// One gallery body. Only the separate Document picker uses sheet presentation.
// Inline resizing keeps the same photo grid, album, PhotoKit manager and HD binding.
struct PixelChatPhotoGallery:View {
    @ObservedObject var library:StatusPhotoLibrary
    @Binding var hd:Bool
    let onClose:()->Void
    let onSystemPicker:()->Void
    let onAsset:(PHAsset)->Void
    var inlineInset:CGFloat?=nil
    var inlineReveal:CGFloat=1
    var inlineFull:Bool=false
    var inlineBottom:CGFloat=0
    var inlineScrollEnabled:Bool=false
    var headerPan:AnyGesture<DragGesture.Value>?=nil
    var expand:(()->Void)?=nil
    @State private var albums=false
    @State private var detent:PresentationDetent = .fraction(0.60)
    @Environment(\.pixelBottomSheetLevel) private var hostedDetent
    @State private var month:String?
    @State private var monthTask:Task<Void,Never>?
    @Environment(\.scenePhase) private var scenePhase
    private var large:Bool{inlineInset == nil ? (hostedDetent.map { $0 == .large } ?? (detent == .large)):inlineFull}
    private let columns=Array(repeating:GridItem(.flexible(),spacing:2),count:4)
    var body:some View {
        Group {
            if inlineInset != nil { galleryBody }
            else {
                galleryBody
                    .presentationDetents([.fraction(0.60),.large],selection:$detent).pixelBottomSheetLayout([.fraction(0.60),.large], radius: 34, grabber: false, style: .background)
                    .presentationDragIndicator(.hidden)
                    .presentationCornerRadius(34)
                    .presentationContentInteraction(.scrolls)
                    .onAppear{library.selectAlbum(nil);library.open()}
                    .onChange(of:scenePhase){_,phase in if phase == .active{library.refresh()}}
            }
        }.onDisappear{monthTask?.cancel()}
    }
    private var galleryBody:some View {
        GeometryReader{geo in
            let side=max(1,(geo.size.width-6)/4)
            ZStack(alignment:.top){
                if inlineReveal<0.5 && (!library.allowed || (library.assets?.count ?? 0)==0) && !albums {
                    Button{expand?()}label:{
                        Label(library.allowed ? "Nenhuma foto recente":"Escolher fotos",systemImage:"photo.on.rectangle")
                            .font(.subheadline).foregroundStyle(pixelInk).frame(maxWidth:.infinity,minHeight:54)
                    }.buttonStyle(.plain).padding(.top,inlineInset ?? 0)
                }else if library.allowed{
                    if albums{albumGrid(width:geo.size.width)}
                    else{photoGrid(side:side)}
                }else{
                    VStack(spacing:16){
                        Spacer()
                        Image(systemName:"photo.on.rectangle").font(.system(size:44)).foregroundStyle(pixelMuted)
                        Text("Escolha fotos e vídeos").font(.headline)
                        Text("O Pixel mostra somente as mídias que você autorizar.").font(.subheadline).multilineTextAlignment(.center).foregroundStyle(pixelMuted)
                        Button("Abrir seletor do iPhone",action:onSystemPicker).padding(12).pixelGlass(Capsule(),interactive:true)
                        Button("Abrir Ajustes"){library.openSettings()}.font(.subheadline)
                        Spacer()
                    }.padding(.horizontal,28).padding(.top,68)
                }
                if library.allowed && !albums && inlineReveal>0.5{
                    VStack{
                        Spacer(minLength:0)
                        Button(action:onSystemPicker){
                            Label("Selecionar várias",systemImage:"checkmark.circle")
                                .font(.subheadline.weight(.semibold)).padding(.horizontal,17).frame(height:44)
                                .pixelGlass(Capsule(),interactive:true)
                        }.buttonStyle(.plain).padding(.bottom,10+inlineBottom)
                    }.frame(maxWidth:.infinity)
                }
                draggableHeader.background(alignment:.top){
                    if !large || inlineInset != nil{attachmentSurface}
                    // In the expanded detent only the individual glass
                    // controls cover the scrolling grid, as in the reference.
                }
                .opacity(Double(max(0,inlineReveal*2-1)))
                .allowsHitTesting(inlineReveal>0.8)
                .accessibilityHidden(inlineReveal<=0.8)
                if let month,!albums,large{
                    Text(month).font(.system(size:16,weight:.semibold)).foregroundStyle(.black)
                        .padding(.horizontal,12).padding(.vertical,8).background(.white,in:Capsule())
                        .frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.topTrailing)
                        .padding(.top,76).padding(.trailing,18).allowsHitTesting(false)
                }
            }
        }
        .background(attachmentSurface)
    }
    @ViewBuilder private var draggableHeader:some View{
        if let headerPan{
            // The 66-point header is the only drag target. Buttons remain
            // tappable because the resize pan is recognized simultaneously.
            header.contentShape(Rectangle()).simultaneousGesture(headerPan)
        }else{header}
    }
    private var header:some View{
        ZStack{
            HStack{
                PixelRoundButton(icon:"xmark",size:42,glyph:23,label:"Fechar galeria",action:onClose)
                Spacer()
                Button{hd.toggle()}label:{
                    ZStack(alignment:.bottomTrailing){
                        Text("HD").font(.system(size:14,weight:.heavy)).padding(5).background(hd ? pixelInk:pixelMuted,in:RoundedRectangle(cornerRadius:6))
                            .foregroundStyle(attachmentSurface)
                        if hd{Image(systemName:"checkmark.circle.fill").font(.system(size:11)).foregroundStyle(pixelInk).background(attachmentSurface,in:Circle()).offset(x:3,y:3)}
                    }.frame(width:42,height:42).pixelGlass(Circle(),interactive:true)
                }.buttonStyle(.plain).accessibilityLabel("Alta qualidade").accessibilityValue(hd ? "Ativada":"Desativada")
            }
            HStack(spacing:0){
                segment("Fotos",selected:!albums){albums=false;library.selectAlbum(nil)}
                segment("Álbuns",selected:albums){albums=true;month=nil}
            }.padding(3).pixelGlass(Capsule(),interactive:true)
        }.padding(.horizontal,15).frame(height:66)
    }
    private func segment(_ title:String,selected:Bool,action:@escaping()->Void)->some View{
        Button(action:action){Text(title).font(.system(size:14,weight:.medium)).foregroundStyle(pixelInk)
            .padding(.horizontal,11).frame(height:40)
            .background(selected ? pixelInk.opacity(0.12):Color.clear,in:Capsule())}
            .buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected:[])
    }
    @ViewBuilder private func photoGrid(side:CGFloat)->some View{
        if let assets=library.assets,assets.count>0{
            let grid=ScrollView{
                LazyVGrid(columns:columns,spacing:2){
                    ForEach(PixelPhotoAssets(assets),id:\.localIdentifier){asset in
                        Button{onAsset(asset)}label:{
                            PixelPhotoGridCell(side:side){StatusPhotoThumbnail(asset:asset,manager:library.manager,side:side)}
                        }.buttonStyle(.plain).frame(width:side,height:side)
                            .contentShape(.interaction,Rectangle())
                            .accessibilityLabel(pixelPhotoAccessibilityLabel(asset))
                    }
                }.padding(.top,inlineInset == nil && !large ? 66:0)
                    .padding(.bottom,58+inlineBottom)
            }.defaultScrollAnchor(.top)
                .scrollDisabled(inlineInset != nil && !inlineScrollEnabled)
                .padding(.top,inlineInset ?? 0)
            if #available(iOS 18.0,*){
                grid.onScrollGeometryChange(for:Int.self){geometry in
                    let y=max(0,geometry.contentOffset.y+geometry.contentInsets.top)
                    return Int(y/max(1,side+2))*4
                }action:{_,index in
                    guard large,assets.count>0,let date=assets.object(at:min(index,assets.count-1)).creationDate else{return}
                    month=date.formatted(.dateTime.month(.abbreviated).year().locale(Locale(identifier:"pt_BR")))
                    monthTask?.cancel()
                    monthTask=Task{ @MainActor in
                        try? await Task.sleep(for:.seconds(1.3))
                        if !Task.isCancelled{month=nil}
                    }
                }
            }else{grid}
        }else{
            ContentUnavailableView("Nenhuma mídia",systemImage:"photo",description:Text("Não há fotos ou vídeos autorizados neste álbum.")).padding(.top,70)
        }
    }
    private func albumGrid(width:CGFloat)->some View{
        ScrollView{
            LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:12),count:2),spacing:14){
                ForEach(library.albums){album in
                    Button{
                        library.selectAlbum(album.collection);albums=false
                    }label:{
                        VStack(alignment:.leading,spacing:4){
                            StatusPhotoThumbnail(asset:album.cover,manager:library.manager,side:max(1,(width-36)/2))
                                .clipShape(RoundedRectangle(cornerRadius:12)).allowsHitTesting(false)
                            Text(album.collection.localizedTitle ?? "Álbum").font(.subheadline).foregroundStyle(pixelInk).lineLimit(1)
                            Text("\(album.count)").font(.caption).foregroundStyle(pixelMuted)
                        }
                    }.buttonStyle(.plain)
                }
            }.padding(.horizontal,12).padding(.top,inlineInset == nil ? 72:6)
                .padding(.bottom,inlineBottom)
        }
            .scrollDisabled(inlineInset != nil && !inlineScrollEnabled)
            .padding(.top,inlineInset ?? 0)
    }
}

// The camera gallery has its own native presentation and layout. Dismissing
// it returns to the still-present camera instead of unwinding the chat stack.
struct PixelCameraPhotoGallery:View{
    @ObservedObject var library:StatusPhotoLibrary
    @Binding var hd:Bool
    let multipleAllowed:Bool
    let onClose:()->Void
    let onSelect:([PHAsset])->Void
    let onSystemPicker:()->Void
    @State private var albums=false
    @State private var multi=false
    @State private var longPressID:String?
    @State private var longPressAt=Date.distantPast
    @State private var selected:[PHAsset]=[]
    @State private var month:String?
    @State private var monthTask:Task<Void,Never>?
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.pixelAccent) private var accent
    private let columns=Array(repeating:GridItem(.flexible(),spacing:2),count:3)
    var body:some View{
        GeometryReader{geo in
            let side=max(1,(geo.size.width-4)/3)
            VStack(spacing:0){
                if !albums || !library.allowed{header}
                if library.allowed{
                    if albums{
                        ZStack(alignment:.top){albumList;header}
                    }else{photoGrid(side:side)}
                }else{
                    VStack(spacing:18){
                        Spacer()
                        Image(systemName:"photo.on.rectangle").font(.system(size:42)).foregroundStyle(.gray)
                        Text("Escolha fotos e vídeos").font(.headline)
                        Text("A galeria exibe apenas as mídias autorizadas.").font(.subheadline).foregroundStyle(.gray).multilineTextAlignment(.center)
                        Button("Abrir seletor do iPhone",action:onSystemPicker).padding(12).pixelGlass(Capsule(),interactive:true)
                        Button("Permitir acesso às fotos"){if library.status == .notDetermined{library.open()}else{library.openSettings()}}.font(.subheadline)
                        Spacer()
                    }.padding(.horizontal,24).frame(maxWidth:.infinity,maxHeight:.infinity)
                }
                if multi && !albums {
                    HStack{
                        Button{selected=[];multi=false}label:{Image(systemName:"xmark").font(.system(size:16,weight:.semibold)).frame(width:34,height:34)}.buttonStyle(.plain).accessibilityLabel("Cancelar seleção múltipla")
                        Text("\(selected.count) selecionado"+(selected.count==1 ? "":"s")).font(.subheadline)
                        Spacer()
                        Button{onSelect(selected)}label:{
                            Image(systemName:"arrow.right").font(.system(size:19,weight:.semibold))
                                .foregroundStyle(pixelAccentActionIconInk).frame(width:44,height:44).background(accent,in:Circle())
                        }.buttonStyle(.plain).disabled(selected.isEmpty).opacity(selected.isEmpty ? 0.45:1).accessibilityLabel("Continuar com mídias selecionadas")
                    }.padding(.horizontal,16).padding(.vertical,7).background(.black)
                }
            }
        }.foregroundStyle(.white).background(Color.black.ignoresSafeArea()).preferredColorScheme(.dark)
            .presentationDetents([.large]).presentationDragIndicator(.hidden).presentationCornerRadius(32)
            .onAppear{library.selectAlbum(nil);library.open();updateMonth(index:0)}
            .onChange(of:scenePhase){_,phase in if phase == .active{library.refresh()}}
            .onChange(of:library.status){_,_ in if !library.allowed{selected=[];multi=false}else{updateMonth(index:0)}}
            .onDisappear{monthTask?.cancel()}
    }
    private var header:some View{
        ZStack{
            HStack{
                PixelRoundButton(icon:"xmark",size:44,glyph:22,label:"Fechar galeria",action:onClose)
                Spacer()
                Button{hd.toggle()}label:{
                    ZStack(alignment:.bottomTrailing){
                        Text("HD").font(.system(size:13,weight:.heavy)).padding(5)
                            .background(hd ? Color(white:0.18):Color.gray,in:RoundedRectangle(cornerRadius:6))
                            .foregroundStyle(.white)
                        if hd{Image(systemName:"checkmark").font(.system(size:10,weight:.bold)).foregroundStyle(.black).padding(2).background(.white,in:Circle()).offset(x:3,y:3)}
                    }.frame(width:38,height:38)
                        .background(hd ? Color.white:Color(white:0.15),in:Circle())
                        .frame(width:44,height:44).pixelGlass(Circle(),interactive:true)
                }.buttonStyle(.plain).accessibilityLabel("Alta qualidade HD").accessibilityValue(hd ? "Ativada":"Desativada")

            }
            HStack(spacing:0){
                gallerySegment("Fotos",active:!albums){albums=false;library.selectAlbum(nil);updateMonth(index:0)}
                gallerySegment("Álbuns",active:albums){albums=true;month=nil;monthTask?.cancel()}
            }.padding(3).pixelGlass(Capsule(),interactive:true)
        }.padding(.horizontal,14).frame(height:56)
    }
    private func gallerySegment(_ title:String,active:Bool,action:@escaping()->Void)->some View{
        Button(action:action){Text(title).font(.system(size:14,weight:.medium)).foregroundStyle(.white)
            .padding(.horizontal,15).frame(height:34)
            .background(active ? Color.white.opacity(0.16):.clear,in:Capsule())}
            .buttonStyle(.plain).accessibilityAddTraits(active ? .isSelected:[])
    }
    @ViewBuilder private func photoGrid(side:CGFloat)->some View{
        if let assets=library.assets,assets.count>0{
            let grid=ScrollView{
                LazyVGrid(columns:columns,spacing:2){
                    ForEach(PixelPhotoAssets(assets),id:\.localIdentifier){asset in
                        let order=selected.firstIndex(where:{$0.localIdentifier==asset.localIdentifier})
                        Button{
                            // A button release following the long-press must
                            // not immediately deselect its first item.
                            if longPressID==asset.localIdentifier,Date().timeIntervalSince(longPressAt)<0.5{longPressID=nil;return}
                            if multi{toggle(asset)}else{onSelect([asset])}
                        }label:{
                            PixelPhotoGridCell(side:side){
                                StatusPhotoThumbnail(asset:asset,manager:library.manager,side:side,cameraStyle:true)
                            }.overlay(alignment:.topTrailing){
                                if multi{
                                    ZStack{
                                        Circle().fill(order == nil ? Color.black.opacity(0.25):accent)
                                        Circle().strokeBorder(.white,lineWidth:1.5)
                                        if let order{Text("\(order+1)").font(.system(size:13,weight:.bold)).foregroundStyle(.black)}
                                    }.frame(width:25,height:25).padding(6)
                                }
                            }
                        }.buttonStyle(.plain).frame(width:side,height:side).contentShape(Rectangle())
                            .simultaneousGesture(LongPressGesture(minimumDuration:0.42).onEnded{_ in
                                if multipleAllowed && !multi{longPressID=asset.localIdentifier;longPressAt=Date();multi=true;selected=[asset]}
                            })
                            .accessibilityAction(named:Text("Selecionar várias mídias")){if multipleAllowed{multi=true;toggle(asset)}}
                            .accessibilityLabel(pixelPhotoAccessibilityLabel(asset))
                            .accessibilityAddTraits(order != nil ? .isSelected:[])
                    }
                }
            }.scrollIndicators(.hidden).defaultScrollAnchor(.top)
                .overlay(alignment:.topTrailing){
                    if let month,!multi{
                        Text(month).font(.system(size:14,weight:.semibold)).foregroundStyle(.black)
                            .padding(.horizontal,10).padding(.vertical,7).background(.white,in:Capsule())
                            .padding(.top,8).padding(.trailing,12).allowsHitTesting(false)
                    }
                }
            if #available(iOS 18.0,*){
                grid.onScrollGeometryChange(for:Int.self){geometry in
                    Int(max(0,geometry.contentOffset.y+geometry.contentInsets.top)/max(1,side+2))*3
                }action:{_,index in updateMonth(index:index)}
            }else{grid}
        }else{
            ContentUnavailableView("Nenhuma mídia",systemImage:"photo",description:Text("Este álbum não tem mídias autorizadas."))
                .frame(maxWidth:.infinity,maxHeight:.infinity)
        }
    }
    private func toggle(_ asset:PHAsset){
        if let index=selected.firstIndex(where:{$0.localIdentifier==asset.localIdentifier}){selected.remove(at:index)}
        else if selected.count<PixelAlbumMedia.limit{selected.append(asset)}
    }
    private func updateMonth(index:Int){
        guard !albums,let list=library.assets,list.count>0,
              let date=list.object(at:min(max(0,index),list.count-1)).creationDate else{return}
        month=date.formatted(.dateTime.month(.abbreviated).year().locale(Locale(identifier:"pt_BR")))
        monthTask?.cancel();monthTask=Task{@MainActor in
            try? await Task.sleep(for:.seconds(1.3));if !Task.isCancelled{month=nil}
        }
    }
    private func rank(_ album:StatusPhotoAlbum)->Int{
        let title=(album.collection.localizedTitle ?? "").folding(options:[.diacriticInsensitive,.caseInsensitive],locale:Locale(identifier:"pt_BR"))
        let keywords=["recentes","videos","selfies","live photos","retratos","capturas de tela","gravacoes de tela","animados","salvos recentemente"]
        return keywords.firstIndex(where:{title==$0}) ?? 99
    }
    private var albumList:some View{
        let smart=library.albums.filter{$0.collection.assetCollectionType == .smartAlbum}.sorted{rank($0)<rank($1)}
        let personal=library.albums.filter{$0.collection.assetCollectionType != .smartAlbum}
        return ScrollView{
            VStack(spacing:18){
                albumGroup(smart)
                albumGroup(personal)
            }.padding(.horizontal,16).padding(.top,68).padding(.bottom,20)
        }.scrollIndicators(.hidden)
    }
    @ViewBuilder private func albumGroup(_ items:[StatusPhotoAlbum])->some View{
        if !items.isEmpty{
            VStack(spacing:0){
                ForEach(items){album in
                    Button{
                        library.selectAlbum(album.collection);albums=false;updateMonth(index:0)
                    }label:{
                        HStack(spacing:14){
                            StatusPhotoThumbnail(asset:album.cover,manager:library.manager,side:58,showVideoBadge:false).clipShape(RoundedRectangle(cornerRadius:9))
                            VStack(alignment:.leading,spacing:4){
                                Text(album.collection.localizedTitle ?? "Álbum").font(.system(size:17,weight:.medium)).lineLimit(1)
                                if album.collection.assetCollectionType != .smartAlbum{Text("\(album.count)").font(.caption).foregroundStyle(.gray)}
                            }
                            Spacer()
                            Image(systemName:"chevron.right").font(.system(size:13,weight:.semibold)).foregroundStyle(.gray)
                        }.padding(.horizontal,16).padding(.vertical,11).contentShape(Rectangle())
                    }.buttonStyle(.plain)
                    if album.id != items.last?.id{Divider().overlay(Color.white.opacity(0.06)).padding(.leading,92)}
                }
            }.background(Color(white:0.105),in:RoundedRectangle(cornerRadius:22)).clipShape(RoundedRectangle(cornerRadius:22))
        }
    }
}

struct PixelSharedContactCard:Codable,Equatable,Identifiable{
    var id=UUID()
    var name:String
    var phone:String?=nil
    var username:String?=nil
    var photo:Data?=nil
    var color:Int=0
    var sourceID:UUID?=nil
    var isSelf:Bool?=nil
    var handle:String?{username.map{ $0.hasPrefix("@") ? $0:"@"+$0}}
    var initials:String{pixelProfileInitials(name)}
}

struct PixelChatContactPicker:View{
    @EnvironmentObject private var model:PixelStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.pixelAccent) private var accent
    @State private var query=""
    @State private var selected=Set<UUID>()
    @State private var includeSelf=false
    @State private var reviewing=false
    @State private var reviewCards:[PixelSharedContactCard]=[]
    @State private var reviewOriginals:[PixelSharedContactCard]=[]
    @State private var selfSelectionID=UUID()
    @State private var error=false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let onShare:([PixelSharedContactCard])->Bool
    private var chosen:[PixelSharedContactCard]{
        var cards:[PixelSharedContactCard]=[]
        if includeSelf{cards.append(.init(id:selfSelectionID,name:model.profile.name,phone:model.profile.phone,username:model.profile.handle,photo:model.profile.photoJPEG,color:0,isSelf:true))}
        cards += model.conversations.filter{selected.contains($0.id)}.map{.init(id:$0.id,name:$0.title,phone:$0.phone,username:$0.username,color:$0.color,sourceID:$0.id)}
        return cards
    }
    private var count:Int{selected.count+(includeSelf ? 1:0)}
    private var contacts:[Conversation]{model.conversations.filter{
        $0.isPerson && !$0.isUnknownSender && $0.locked != true && $0.blocked != true && !$0.title.hasPrefix("Minhas notas") && (query.isEmpty || $0.title.localizedCaseInsensitiveContains(query))
    }.sorted{$0.title.localizedStandardCompare($1.title) == .orderedAscending}}
    private var letters:[String]{Array(Set(contacts.map{String($0.title.prefix(1)).uppercased()})).sorted()}
    var body:some View{
        Group{if reviewing{review}else{picker}}
            .background(attachmentSurface)
            .presentationDetents([.large]).presentationCornerRadius(36)
            .presentationDragIndicator(.hidden)
            .alert("Não foi possível salvar os contatos",isPresented:$error){Button("OK",role:.cancel){}}
    }
    private var picker:some View{
        VStack(spacing:10){
            ZStack{
                VStack(spacing:1){Text("Compartilhar contatos").font(.headline);Text("\(count)/12").font(.caption2).foregroundStyle(pixelMuted)}
                HStack{
                    PixelRoundButton(icon:"xmark",label:"Fechar"){dismiss()}
                    Spacer()
                    Button{
                        guard !chosen.isEmpty else{return}
                        reviewOriginals=chosen;reviewCards=reviewOriginals
                        withAnimation(reduceMotion ? nil:.easeInOut(duration:0.22)){reviewing=true}
                    }label:{Text("Avançar").font(.system(size:14,weight:.semibold)).foregroundStyle(count>0 ? .black:pixelMuted).padding(.horizontal,13).frame(height:40).background(count>0 ? accent:attachmentButton,in:Capsule())}
                    .buttonStyle(.plain).disabled(count==0)
                }
            }.padding(.horizontal,14).padding(.top,12)
            PixelSearchField(text:$query,placeholder:"Pesquisar",glass:false).padding(.horizontal,16)
            if count>0{
                ScrollView(.horizontal){HStack(spacing:12){
                    ForEach(chosen){card in
                        Button{
                            if card.isSelf==true{includeSelf=false}else if let id=card.sourceID{selected.remove(id)}
                        }label:{
                            VStack(spacing:4){
                                Avatar(initials:card.initials,color:card.color,size:42,photoJPEG:card.photo).overlay(alignment:.topTrailing){Image(systemName:"xmark.circle.fill").font(.system(size:16)).foregroundStyle(pixelMuted,attachmentSurface)}
                                Text(card.name).font(.caption2).lineLimit(1).foregroundStyle(pixelInk)
                            }.frame(width:58)
                        }.buttonStyle(.plain).accessibilityLabel("Remover "+card.name)
                    }
                }.padding(10)}.scrollIndicators(.hidden).background(accountSheetCard,in:RoundedRectangle(cornerRadius:20)).padding(.horizontal,16)
            }
            ScrollViewReader{reader in
                ZStack(alignment:.trailing){
                    ScrollView{
                        LazyVStack(alignment:.leading,spacing:14){
                            if query.isEmpty || model.profile.name.localizedCaseInsensitiveContains(query){
                                Text("Você").font(.subheadline).foregroundStyle(pixelMuted).padding(.leading,18)
                                row(title:model.profile.name,subtitle:nil,avatar:{Avatar(initials:pixelProfileInitials(model.profile.name),color:0,size:42,photoJPEG:model.profile.photoJPEG)},checked:includeSelf){if includeSelf || count<12{includeSelf.toggle()}}
                                    .background(attachmentButton,in:RoundedRectangle(cornerRadius:14))
                            }
                            ForEach(letters,id:\.self){letter in
                                Text(letter).font(.subheadline).foregroundStyle(pixelMuted).padding(.leading,18).id(letter)
                                VStack(spacing:0){
                                    ForEach(contacts.filter{String($0.title.prefix(1)).uppercased()==letter}){contact in
                                        row(title:contact.title,subtitle:contact.username,avatar:{Avatar(initials:contact.initials,color:contact.color,size:42)},checked:selected.contains(contact.id)){
                                            if selected.contains(contact.id){selected.remove(contact.id)}else if count<12{selected.insert(contact.id)}
                                        }
                                    }
                                }.background(attachmentButton,in:RoundedRectangle(cornerRadius:14))
                            }
                        }.padding(.horizontal,16).padding(.trailing,14).padding(.bottom,20)
                    }.scrollDismissesKeyboard(.interactively).scrollIndicators(.hidden)
                    VStack(spacing:0){
                        ForEach(Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ"),id:\.self){char in
                            Button{reader.scrollTo(String(char),anchor:.top)}label:{Text(String(char)).font(.system(size:10,weight:.semibold)).foregroundStyle(accent).frame(width:15,height:12)}.buttonStyle(.plain)
                        }
                    }
                }
            }
        }.background(attachmentSurface)
    }
    private var review:some View{
        VStack(spacing:0){
            ZStack{
                Text(reviewCards.count==1 ? "Enviar contato":"Enviar contatos").font(.system(size:17,weight:.semibold))
                HStack{
                    PixelRoundButton(icon:"xmark",glyph:25,label:"Voltar"){withAnimation(reduceMotion ? nil:.easeInOut(duration:0.22)){reviewing=false}}
                    Spacer()
                    Button{
                        if onShare(reviewCards){dismiss()}else{error=true}
                    }label:{Text("Enviar").font(.system(size:17,weight:.semibold)).foregroundStyle(.black).padding(.horizontal,17).frame(height:44).background(accent,in:Capsule())}.buttonStyle(.plain)
                }
            }.padding(.horizontal,16).padding(.vertical,16)
            ScrollView{
                VStack(spacing:26){
                    ForEach(Array(reviewCards.indices),id:\.self){index in
                        let original=reviewOriginals[index]
                        VStack(alignment:.leading,spacing:12){
                            HStack(spacing:13){
                                Avatar(initials:original.initials,color:original.color,size:36,photoJPEG:original.photo)
                                Text(original.name).font(.headline).foregroundStyle(pixelInk)
                            }.padding(.horizontal,13)
                            VStack(spacing:0){
                                if let phone=original.phone,!phone.isEmpty{
                                    fieldRow(label:"celular",value:phone,enabled:reviewCards[index].phone != nil){
                                        reviewCards[index].phone = reviewCards[index].phone==nil ? phone:nil
                                    }
                                }
                                if original.phone?.isEmpty==false && original.handle?.isEmpty==false{Rectangle().fill(pixelMuted.opacity(0.25)).frame(height:0.7).padding(.leading,62)}
                                if let handle=original.handle,!handle.isEmpty{
                                    fieldRow(label:"nome de usuário",value:handle,enabled:reviewCards[index].username != nil){
                                        reviewCards[index].username = reviewCards[index].username==nil ? original.username:nil
                                    }
                                }
                                if original.phone?.isEmpty != false && original.handle?.isEmpty != false{
                                    Text("Apenas o nome será compartilhado").font(.subheadline).foregroundStyle(pixelMuted).frame(maxWidth:.infinity,alignment:.leading).padding(16)
                                }
                            }.background(accountSheetCard,in:RoundedRectangle(cornerRadius:25,style:.continuous))
                        }
                    }
                }.padding(.horizontal,16).padding(.top,6).padding(.bottom,28)
            }.scrollIndicators(.hidden)
        }.transition(.opacity)
    }
    private func fieldRow(label:String,value:String,enabled:Bool,action:@escaping()->Void)->some View{
        Button(action:action){
            HStack(spacing:20){
                ZStack{
                    Circle().fill(enabled ? accent:.clear).frame(width:22,height:22)
                    if enabled{Image(systemName:"checkmark").font(.system(size:13,weight:.semibold)).foregroundStyle(.black)}
                    else{Circle().strokeBorder(pixelMuted,lineWidth:1.3).frame(width:22,height:22)}
                }.frame(width:22,height:22)
                VStack(alignment:.leading,spacing:5){Text(label).font(.system(size:13)).foregroundStyle(accent);Text(value).font(.system(size:17)).foregroundStyle(pixelInk).fixedSize(horizontal:false,vertical:true)}
                Spacer(minLength:0)
            }.padding(.horizontal,20).frame(minHeight:70).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityAddTraits(enabled ? .isSelected:[])
    }
    private func row<V:View>(title:String,subtitle:String?,@ViewBuilder avatar:()->V,checked:Bool,action:@escaping()->Void)->some View{
        Button(action:action){
            HStack(spacing:12){
                avatar()
                VStack(alignment:.leading,spacing:2){
                    Text(title).font(.body).foregroundStyle(pixelInk).lineLimit(1)
                    if let subtitle,!subtitle.isEmpty{Text(subtitle).foregroundStyle(pixelMuted).font(.caption).lineLimit(1)}
                }
                Spacer()
                Image(systemName:checked ? "checkmark.circle.fill":"circle").font(.system(size:22)).foregroundStyle(checked ? accent:pixelMuted)
            }.padding(.horizontal,14).frame(minHeight:58).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityAddTraits(checked ? .isSelected:[])
    }
}

private struct PixelPollOptionDraft:Identifiable {
    let id=UUID()
    var text=""
}

private struct PixelPollClosingMenuAnchor:PreferenceKey{
    static var defaultValue:Anchor<CGRect>?{nil}
    static func reduce(value:inout Anchor<CGRect>?,nextValue:()->Anchor<CGRect>?){value=nextValue() ?? value}
}
struct PixelChatPollEditor:View{
    @Environment(\.dismiss) private var dismiss
    @Environment(\.pixelAccent) private var accent
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var question=""
    @State private var options=[PixelPollOptionDraft(),PixelPollOptionDraft()]
    @State private var multiple=true
    @State private var closingDuration:PixelPollCloseDuration = .twentyFourHours
    @State private var closingMenuOpen=false
    private enum Field:Hashable{case question,option(UUID)}
    @FocusState private var focusedField:Field?
    let onCreate:(String,[String],Bool,Date)->Void
    private var limit:Int{PixelPollMetadata.maximumOptions}
    private var valid:[String]{options.map{$0.text.trimmingCharacters(in:.whitespacesAndNewlines)}.filter{!$0.isEmpty}}
    private var canCreate:Bool{options.count<=limit && PixelPollMetadata.validCreation(question:question,options:valid)}
    var body:some View{
        VStack(spacing:0){
            AccountHeader(title:"Criar enquete",left:.close,leftLabel:"Fechar",action:{dismiss()}){
                Button{
                    guard canCreate else{return}
                    onCreate(question.trimmingCharacters(in:.whitespacesAndNewlines),valid,multiple,closingDuration.deadline());dismiss()
                }label:{Text("Criar").font(.system(size:16,weight:.semibold)).padding(.horizontal,18).frame(height:44).foregroundStyle(canCreate ? .black:pixelMuted).background(canCreate ? accent:attachmentButton,in:Capsule())}.buttonStyle(.plain).disabled(!canCreate)
            }.padding(.top,12)
            ScrollViewReader{reader in
                ScrollView{
                    VStack(alignment:.leading,spacing:14){
                        Text("Pergunta").font(.subheadline).foregroundStyle(pixelMuted).padding(.leading,12)
                        TextField("Faça uma pergunta",text:$question,axis:.vertical)
                            .focused($focusedField,equals:.question).lineLimit(1...4)
                            .padding(16).background(attachmentButton,in:RoundedRectangle(cornerRadius:18))
                            .accessibilityIdentifier("poll.question")
                        Text("Opções").font(.subheadline).foregroundStyle(pixelMuted).padding(.top,8).padding(.leading,12)
                        VStack(spacing:0){
                            // Render immutable IDs, never an index-backed binding to a
                            // mutable collection. UIKit may finish editing after a row
                            // has vanished (especially when its keyboard is active).
                            ForEach(Array(options.enumerated()),id:\.element.id){index,option in
                                HStack{
                                    TextField("Adicionar",text:optionText(option.id)).lineLimit(1)
                                        .focused($focusedField,equals:.option(option.id))
                                        .submitLabel(.next)
                                        .onSubmit{focusNext(after:option.id,reader:reader)}
                                        .accessibilityLabel("Opção \(index+1)")
                                    if index>=2{
                                        Button{
                                            removeOption(option.id)
                                        }label:{Image(systemName:"minus.circle").foregroundStyle(pixelMuted)
                                            .frame(width:44,height:44).contentShape(Rectangle())}
                                            .buttonStyle(.plain).accessibilityLabel("Remover opção \(index+1)")
                                    }
                                }.padding(.horizontal,16).frame(minHeight:51)
                                    .id(option.id)
                                if index != options.count-1 || options.count<limit{Divider().padding(.horizontal,14)}
                            }
                            if options.count<limit{
                                Button{
                                    addOption(reader)
                                }label:{
                                    HStack(spacing:10){
                                        Image(systemName:"plus.circle.fill").font(.system(size:22,weight:.medium))
                                        Text("Adicionar opção").font(.body.weight(.medium))
                                        Spacer(minLength:0)
                                    }.foregroundStyle(accent)
                                        .padding(.horizontal,16).frame(minHeight:51)
                                        .contentShape(Rectangle())
                                }.buttonStyle(.plain)
                                    .accessibilityLabel("Adicionar opção")
                                    .accessibilityHint("Adiciona um campo de resposta. Limite de dez.")
                            }
                        }.background(attachmentButton,in:RoundedRectangle(cornerRadius:18))
                        if options.count==limit{
                            Text("Limite de 10 opções atingido").font(.caption).foregroundStyle(pixelMuted)
                                .padding(.leading,12)
                        }
                        Toggle("Permitir várias respostas",isOn:$multiple).tint(accent).padding(16).background(attachmentButton,in:RoundedRectangle(cornerRadius:18)).padding(.top,8)
                        Text("Encerramento da enquete").font(.subheadline).foregroundStyle(pixelMuted)
                            .padding(.top,8).padding(.leading,12)
                        Button{
                            focusedField=nil
                            closingMenuOpen.toggle()
                        }label:{
                            HStack{
                                Text("Encerrar em").foregroundStyle(pixelInk)
                                Spacer(minLength:6)
                                Text(closingDuration.title).foregroundStyle(pixelMuted)
                                Image(systemName:"chevron.up.chevron.down").font(.system(size:12,weight:.semibold))
                                    .foregroundStyle(pixelMuted)
                            }.padding(.horizontal,16).frame(minHeight:51)
                                .background(attachmentButton,in:RoundedRectangle(cornerRadius:18))
                                .contentShape(Rectangle())
                        }.buttonStyle(.plain)
                            .accessibilityLabel("Encerramento da enquete")
                            .accessibilityValue(closingDuration.title)
                            .anchorPreference(key:PixelPollClosingMenuAnchor.self,value:.bounds){$0}
                        Text("O prazo começa ao criar a enquete. Depois, novos votos ficam bloqueados.")
                            .font(.caption).foregroundStyle(pixelMuted).padding(.leading,12)
                        Text("Enquete registrada exclusivamente nesta conversa local.").font(.caption).foregroundStyle(pixelMuted).padding(.leading,12)
                    }.padding(16)
                }.scrollDismissesKeyboard(.interactively)
            }
        }
        .background(attachmentSurface)
        // Use the exact same anchored, animated Liquid Glass surface as
        // Lembrete in Criar evento, not the iOS Menu popover.
        .overlayPreferenceValue(PixelPollClosingMenuAnchor.self){anchor in
            GeometryReader{geo in
                if let anchor{
                    PixelEventReminderOverlay(row:geo[anchor],viewport:geo.size,
                        expanded:$closingMenuOpen,
                        selection:Binding(get:{closingDuration.title},set:{value in
                            if let duration=PixelPollCloseDuration.allCases.first(where:{$0.title==value}){closingDuration=duration}
                        }),
                        options:PixelPollCloseDuration.allCases.map(\.title))
                }
            }.allowsHitTesting(closingMenuOpen).accessibilityHidden(!closingMenuOpen)
        }
        .presentationDetents([.large]).presentationCornerRadius(34)
        .modifier(PixelTextEditorFocusScope())
        .task{
            // Wait for the actual modal to settle. Never replace a field
            // that the user has already tapped during the transition.
            do{try await Task.sleep(for:.milliseconds(340))}catch{return}
            guard !Task.isCancelled,focusedField==nil,!closingMenuOpen else{return}
            focusedField = .question
        }
    }
    private func focusNext(after id:UUID,reader:ScrollViewProxy){
        guard let index=options.firstIndex(where:{$0.id==id}) else{return}
        if options.indices.contains(index+1){
            let next=options[index+1].id
            focusedField = .option(next)
            withAnimation(reduceMotion ? nil:.easeOut(duration:0.18)){reader.scrollTo(next,anchor:.center)}
        }else if options.count<limit{addOption(reader)}
        else{focusedField=nil}
    }
    private func addOption(_ reader:ScrollViewProxy){
        guard options.count<limit else{return}
        let draft=PixelPollOptionDraft()
        withAnimation(reduceMotion ? nil:.snappy(duration:0.20)){options.append(draft)}
        DispatchQueue.main.async{
            guard options.contains(where:{$0.id==draft.id}) else{return}
            focusedField = .option(draft.id)
            withAnimation(reduceMotion ? nil:.snappy(duration:0.25)){reader.scrollTo(draft.id,anchor:.bottom)}
        }
    }
    // Resolve the option afresh for every edit. A delayed getter or setter
    // for a removed UUID must never crash or modify the option that moved.
    private func optionText(_ id:UUID)->Binding<String>{
        Binding(get:{options.first(where:{$0.id==id})?.text ?? ""},set:{value in
            guard let index=options.firstIndex(where:{$0.id==id}) else{return}
            options[index].text=value
        })
    }
    private func removeOption(_ id:UUID){
        guard options.count>2,let index=options.firstIndex(where:{$0.id==id}),index>=2 else{return}
        if focusedField == .option(id){
            // Move focus to a surviving field before destroying the focused
            // row, and avoid an animated removal during keyboard teardown.
            let survivor=options[index-1].id
            var transaction=Transaction(animation:nil)
            transaction.disablesAnimations=true
            withTransaction(transaction){
                focusedField = .option(survivor)
                options.removeAll{$0.id==id}
            }
        }else{
            withAnimation(reduceMotion ? nil:.snappy(duration:0.20)){options.removeAll{$0.id==id}}
        }
    }
}

enum PixelChatDocumentChoice{case files,photos,scan}
struct PixelChatDocumentMenu:View{
    @Environment(\.dismiss) private var dismiss
    let onChoose:(PixelChatDocumentChoice)->Void
    var body:some View{
        VStack(spacing:14){
            ZStack{
                VStack(spacing:4){
                    Text("Selecionar documento").font(.headline)
                    Text("Prévia de arquivos locais,\nsem envio remoto.")
                        .font(.subheadline).foregroundStyle(pixelMuted)
                        .multilineTextAlignment(.center)
                }
                HStack{Spacer();PixelRoundButton(icon:"xmark",label:"Fechar"){dismiss()}}
            }.padding(.top,12)
            VStack(spacing:0){
                item("Selecionar dos arquivos","doc",.files)
                Divider().padding(.leading,50)
                item("Selecionar foto ou vídeo","photo.on.rectangle",.photos)
                Divider().padding(.leading,50)
                item("Escanear documento","doc.viewfinder",.scan)
            }.background(attachmentButton,in:RoundedRectangle(cornerRadius:22))
            Spacer(minLength:0)
        }.padding(.horizontal,16).background(attachmentSurface)
            .presentationDetents([.height(258)]).pixelBottomSheetLayout([.height(258)], radius: 34, grabber: false, style: .attachment)
            .pixelNativeSheetBackground(attachmentSurface)
            .presentationCornerRadius(34).presentationDragIndicator(.hidden)
    }
    private func item(_ title:String,_ icon:String,_ choice:PixelChatDocumentChoice)->some View{
        Button{onChoose(choice);dismiss()}label:{
            HStack(spacing:13){Image(systemName:icon).font(.system(size:21)).frame(width:29);Text(title).font(.body);Spacer()}
                .foregroundStyle(pixelInk).padding(.horizontal,16).frame(height:50).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
}

struct PixelSharedContactBubble<Stamp:View>:View{
    let cards:[PixelSharedContactCard]
    let width:CGFloat
    let ink:Color
    let secondary:Color
    let onOpen:(PixelSharedContactCard)->Void
    let onChat:(PixelSharedContactCard)->Void
    @ViewBuilder var stamp:()->Stamp
    var body:some View{
        VStack(spacing:0){
            ForEach(cards){card in
                Button{onOpen(card)}label:{
                    HStack(spacing:9){
                        Avatar(initials:card.initials,color:card.color,size:46,photoJPEG:card.photo)
                        Text(card.name).font(.system(size:16,weight:.semibold)).foregroundStyle(ink).lineLimit(2)
                        Spacer(minLength:4)
                        Image(systemName:"chevron.right").font(.system(size:14,weight:.semibold)).foregroundStyle(secondary)
                    }.padding(.horizontal,7).frame(minHeight:54).contentShape(Rectangle())
                }.buttonStyle(.plain)
            }
            stamp().frame(maxWidth:.infinity,alignment:.trailing).padding(.trailing,5).padding(.vertical,4)
            if cards.count==1,let first=cards.first{
                Rectangle().fill(secondary.opacity(0.35)).frame(height:0.7)
                Button{onChat(first)}label:{
                    Text("Conversar").font(.system(size:16)).foregroundStyle(ink)
                        .frame(maxWidth:.infinity,minHeight:43).contentShape(Rectangle())
                }.buttonStyle(.plain)
            }
        }.frame(width:width)
    }
}

struct PixelSharedContactDetail:View{
    let card:PixelSharedContactCard
    @EnvironmentObject private var model:PixelStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.pixelAccent) private var accent
    @State private var savedID:UUID?
    @State private var showNew=false
    @State private var showEdit=false
    @State private var showToast=false
    @State private var showCall=false
    @State private var conversationID:UUID?
    private var saved:Conversation?{
        if let savedID,let value=model.chat(savedID){return value}
        if let id=card.sourceID,let value=model.chat(id),value.isPerson{return value}
        // Only use exact shared identifiers, never a coincidental display name.
        return model.conversations.first{ c in
            guard c.isPerson,!c.title.hasPrefix("Minhas notas") else{return false}
            if let phone=card.phone, !phone.isEmpty,phone.filter(\.isNumber)==c.phone?.filter(\.isNumber){return true}
            if let handle=card.handle?.lowercased(),let other=c.username?.lowercased(){return handle==(other.hasPrefix("@") ? other:"@"+other)}
            return false
        }
    }
    private var phone:String?{savedID != nil ? saved?.phone:card.phone}
    private var handle:String?{
        if savedID != nil,let saved{return saved.username.map{$0.hasPrefix("@") ? $0:"@"+$0}}
        return card.handle
    }
    private var name:String{saved?.title ?? card.name}
    var body:some View{
        VStack(spacing:0){
            HStack{
                PixelRoundButton(icon:"chevron.left",glyph:25,label:"Voltar"){dismiss()}
                Spacer()
                if saved != nil{Button{showEdit=true}label:{Text("Editar").font(.system(size:17)).padding(.horizontal,16).frame(height:44).pixelGlass(Capsule(),interactive:true)}.buttonStyle(.plain)}
            }.padding(.horizontal,16)
            ScrollView{
                VStack(spacing:18){
                    Avatar(initials:pixelProfileInitials(name),color:card.color,size:120,photoJPEG:card.photo)
                    Text(name).font(.system(size:28,weight:.bold)).foregroundStyle(pixelInk).multilineTextAlignment(.center)
                    VStack(spacing:18){
                        if saved==nil{
                            Button{showNew=true}label:{Text("Criar contato").foregroundStyle(accent).font(.system(size:17)).frame(maxWidth:.infinity,alignment:.leading).padding(.horizontal,20).frame(height:42).background(attachmentSurface,in:Capsule())}.buttonStyle(.plain)
                        }
                        if let phone,!phone.isEmpty{detailRow("celular",phone)}
                        if let handle,!handle.isEmpty, saved != nil || phone==nil{detailRow("Nome de usuário",handle)}
                    }.padding(.top,8).padding(.horizontal,16)
                }.padding(.top,42).padding(.bottom,30)
            }.scrollIndicators(.hidden)
        }.background(pixelSurface(0.045).ignoresSafeArea()).toolbar(.hidden,for:.navigationBar)
            .modifier(PixelAccountTabHidden())
            .background(PixelDestinationTabBarAnchor(hidden:true).frame(width:0,height:0))
            .sheet(isPresented:$showNew){
                NewContactForm(initialName:card.name,initialPhone:card.phone,initialUsername:card.username,sharedCardMode:true){id in
                    savedID=id;showNew=false
                    withAnimation(.easeInOut(duration:0.2)){showToast=true}
                    Task{try? await Task.sleep(for:.seconds(2.8));withAnimation{showToast=false}}
                }
            }
            .sheet(isPresented:$showEdit){if let saved{NewContactForm(existingID:saved.id,sharedCardMode:true){id in savedID=id;showEdit=false}}}
            .navigationDestination(isPresented:Binding(get:{conversationID != nil},set:{if !$0{conversationID=nil}})){
                if let conversationID{ChatView(id:conversationID)}
            }
            .alert("Ligação",isPresented:$showCall){Button("OK",role:.cancel){}}message:{Text("As ligações ainda são uma demonstração local do Pixel.")}
            .overlay(alignment:.bottom){
                if showToast{
                    HStack(spacing:14){Image(systemName:"checkmark.circle").foregroundStyle(accent).font(.system(size:21));Text(name+" foi adicionado(a) à sua lista de contatos").font(.system(size:14,weight:.semibold)).foregroundStyle(pixelInk)}
                        .padding(.horizontal,18).padding(.vertical,16).frame(maxWidth:.infinity).background(attachmentButton,in:Capsule()).padding(.horizontal,12).padding(.bottom,12).transition(.move(edge:.bottom).combined(with:.opacity))
                }
            }
    }
    private func openConversation(){
        if let saved{conversationID=saved.id}
        else if card.isSelf==true,let notes=model.conversations.first(where:{$0.title.hasPrefix("Minhas notas")}){conversationID=notes.id}
        else{showNew=true}
    }
    private func detailRow(_ label:String,_ value:String)->some View{
        HStack(spacing:8){
            VStack(alignment:.leading,spacing:5){
                Text(label).foregroundStyle(pixelMuted).font(.system(size:13))
                Text(value).foregroundStyle(accent).font(.system(size:16)).lineLimit(1).minimumScaleFactor(0.65)
            }.frame(maxWidth:.infinity,alignment:.leading)
            ForEach(["message.fill","video.fill","phone.fill"],id:\.self){icon in
                Button{if icon=="message.fill"{openConversation()}else{showCall=true}}label:{
                    Image(systemName:icon).font(.system(size:18,weight:.semibold)).foregroundStyle(accent.opacity(icon=="message.fill" ? 1:0.65)).frame(width:36,height:36).background(attachmentButton,in:Circle()).frame(minWidth:44,minHeight:44)
                }.buttonStyle(.plain).accessibilityLabel(icon=="message.fill" ? "Conversar":icon=="video.fill" ? "Videoligação":"Ligação")
            }
        }.padding(.horizontal,20).frame(minHeight:61).background(attachmentSurface,in:RoundedRectangle(cornerRadius:24))
    }
}
