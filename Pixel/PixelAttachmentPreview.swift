import SwiftUI
import UIKit
import PhotosUI
import UniformTypeIdentifiers
import CoreImage
import AVKit
import AVFoundation

// Shared full-screen attachment footer. The send control stores only local
// messages; it does not imply server delivery.
struct PixelAttachmentPreviewFooter:View{
    @Binding var caption:String
    let recipient:String
    let accent:Color
    let sendInk:Color
    var addMore:(()->Void)?=nil
    var enabled=true
    let send:()->Void
    var body:some View{
        VStack(spacing:10){
            HStack(spacing:9){
                if let addMore{
                    Button(action:addMore){
                        Image(systemName:"plus.square.on.square").font(.system(size:21))
                            .frame(width:38,height:38)
                    }.buttonStyle(.plain).foregroundStyle(.white)
                        .accessibilityLabel("Adicionar mais mídias")
                }
                TextField("Adicionar legenda",text:$caption,axis:.vertical)
                    .font(.system(size:17)).foregroundStyle(.white).lineLimit(1...4)
                    .tint(.white)
            }.padding(.horizontal,14).padding(.vertical,9)
                .frame(minHeight:46)
                .background(Color.black,in:Capsule())
                .overlay{Capsule().strokeBorder(.white.opacity(0.25),lineWidth:1)}
            HStack{
                Text(recipient).font(.system(size:15)).lineLimit(1)
                    .foregroundStyle(.white).padding(.horizontal,13).frame(height:32)
                    .background(Color(white:0.15),in:Capsule())
                Spacer(minLength:8)
                Button(action:send){
                    Image(systemName:"paperplane.fill").font(.system(size:21,weight:.semibold))
                        .rotationEffect(.degrees(45)).foregroundStyle(sendInk)
                        .frame(width:44,height:44).background(accent,in:Circle())
                        .frame(minWidth:44,minHeight:44)
                }.buttonStyle(.plain).disabled(!enabled).opacity(enabled ? 1:0.5)
                    .accessibilityLabel("Salvar mensagem local")
            }
        }.padding(.horizontal,16).padding(.top,9).padding(.bottom,10)
            .background(Color.black.opacity(0.83).ignoresSafeArea(edges:.bottom))
    }
}

struct PixelDocumentSendPreview:View{
    @Environment(\.dismiss) private var dismiss
    let document:PixelDocumentMetadata
    let recipient:String
    let accent:Color
    let sendInk:Color
    let onSend:(String)->Bool
    @State private var caption=""
    @State private var failed=false
    private var baseName:String{
        let name=(document.fileName as NSString).deletingPathExtension
        return name.isEmpty ? document.fileName:name
    }
    private var typeLabel:String{
        let ext=(document.fileName as NSString).pathExtension
        guard let type=UTType(filenameExtension:ext),!type.isDynamic else{return "dados"}
        return type.localizedDescription ?? "dados"
    }
    private var sizeLabel:String{
        guard let bytes=document.bytes,bytes>=0 else{return "Tamanho não informado"}
        return bytes<1000 ? "\(bytes) "+(bytes==1 ? "byte":"bytes"):pixelChatDocumentSize(bytes)
    }
    var body:some View{
        VStack(spacing:0){
            ZStack{
                Text(document.fileName).font(.system(size:17,weight:.semibold))
                    .foregroundStyle(.white).lineLimit(1).truncationMode(.middle)
                    .padding(.horizontal,64)
                HStack{
                    previewCircle("xmark",label:"Fechar"){dismiss()}
                    Spacer()
                }.padding(.horizontal,12)
            }.frame(height:64).background(Color(white:0.045).ignoresSafeArea(edges:.top))
            VStack(spacing:5){
                Text(baseName).font(.title2.bold()).foregroundStyle(.white)
                    .multilineTextAlignment(.center).lineLimit(3)
                Text(typeLabel).font(.subheadline).foregroundStyle(Color(white:0.57))
                Text(sizeLabel).font(.subheadline).foregroundStyle(Color(white:0.57))
            }.padding(.horizontal,24).frame(maxWidth:.infinity,maxHeight:.infinity)
                .accessibilityElement(children:.combine)
                .accessibilityHint("Prévia de metadados. O conteúdo original não será copiado.")
            PixelAttachmentPreviewFooter(caption:$caption,recipient:recipient,accent:accent,sendInk:sendInk){
                if !onSend(caption.trimmingCharacters(in:.whitespacesAndNewlines)){failed=true}
            }
        }.background(Color.black.ignoresSafeArea())
            .preferredColorScheme(.dark)
            .alert("Não foi possível salvar a prévia",isPresented:$failed){Button("OK",role:.cancel){}}
    }
}

private func previewCircle(_ icon:String,label:String,action:@escaping()->Void)->some View{
    Button(action:action){
        Image(systemName:icon).font(.system(size:21,weight:.medium))
            .foregroundStyle(.white)
            .frame(width:40,height:40).background(Color(white:0.16).opacity(0.90),in:Circle())
            .frame(minWidth:44,minHeight:44).contentShape(Rectangle())
    }.buttonStyle(.plain).accessibilityLabel(label)
}

struct PixelPhotoSendPreview:View{
    @Environment(\.accessibilityReduceMotion) private var emojiReduceMotion
    @Environment(\.dismiss) private var dismiss
    let original:Data
    let recipient:String
    let accent:Color
    let sendInk:Color
    let hasLiveMotion:Bool
    let liveUnavailable:Bool
    let onSend:(Data,String,Bool,Bool,[PixelAlbumMedia])->Bool
    @State private var working:Data
    @State private var previewScale:CGFloat=1
    @GestureState private var previewPinch:CGFloat=1
    @State private var highQuality:Bool
    @State private var caption=""
    @State private var showEmoji=false
    @State private var showText=false
    @State private var overlayText=""
    @State private var showDraw=false
    @State private var showCrop=false
    @State private var showFilters=false
    @State private var showMore=false
    @State private var picks:[PhotosPickerItem]=[]
    @State private var extra:[PixelAlbumMedia]=[]
    @State private var importing=false
    @State private var importTask:Task<Void,Never>?
    @State private var importToken=UUID()
    @State private var committed=false
    @State private var notice:String?
    private var edited:Bool{working != original}
    init(data:Data,highQuality:Bool,recipient:String,accent:Color,sendInk:Color,hasLiveMotion:Bool,liveUnavailable:Bool,onSend:@escaping(Data,String,Bool,Bool,[PixelAlbumMedia])->Bool){
        original=data;self.recipient=recipient;self.accent=accent;self.sendInk=sendInk
        self.hasLiveMotion=hasLiveMotion;self.liveUnavailable=liveUnavailable;self.onSend=onSend
        _working=State(initialValue:data);_highQuality=State(initialValue:highQuality)
    }
    var body:some View{
        ZStack{
            Color.black.ignoresSafeArea()
            if let image=UIImage(data:working){
                GeometryReader{geo in
                    Image(uiImage:image).resizable().scaledToFit()
                        .frame(width:geo.size.width,height:geo.size.height)
                        .scaleEffect(max(0.65,min(3,previewScale*previewPinch)))
                        .gesture(MagnifyGesture().updating($previewPinch){value,state,_ in state=value.magnification}
                            .onEnded{value in previewScale=max(0.65,min(3,previewScale*value.magnification))})
                        .onTapGesture(count:2){withAnimation(.easeInOut(duration:0.18)){previewScale=1}}
                }.ignoresSafeArea(.container)
            }
            VStack(spacing:0){
                ViewThatFits(in:.horizontal){
                    toolbar
                    ScrollView(.horizontal){toolbar}.scrollIndicators(.hidden)
                }.padding(.horizontal,8).padding(.top,8)
                Spacer(minLength:0)
                if hasLiveMotion || liveUnavailable{
                    Text(hasLiveMotion && !edited ? "Live Photo · movimento incluído":"A foto será salva sem movimento.")
                        .font(.caption).foregroundStyle(.white)
                        .padding(8).background(.black.opacity(0.7),in:Capsule())
                }
                if !extra.isEmpty{
                    ScrollView(.horizontal){
                        HStack(spacing:5){
                            ForEach(extra){item in
                                ZStack(alignment:.topTrailing){
                                    PixelAlbumTile(item:item,width:44,height:44)
                                    Button{
                                        PixelAlbumMedia.discard([item]);extra.removeAll{$0.id==item.id}
                                    }label:{Image(systemName:"xmark.circle.fill").foregroundStyle(.white,.black)}
                                        .buttonStyle(.plain).accessibilityLabel("Remover mídia")
                                }
                            }
                        }.padding(.horizontal,16)
                    }.scrollIndicators(.hidden).padding(.vertical,6)
                }
                Button{showFilters=true}label:{Label("Filtros",systemImage:"wand.and.stars").font(.system(size:14,weight:.semibold)).padding(8).background(.black.opacity(0.55),in:Capsule())}
                    .buttonStyle(.plain).foregroundStyle(.white).padding(.bottom,6)
                PixelAttachmentPreviewFooter(caption:$caption,recipient:recipient,accent:accent,sendInk:sendInk,
                    addMore:extra.count<PixelAlbumMedia.limit-1 && !importing ? {showMore=true}:nil,
                    enabled:!importing,send:send)
            }
            if importing{ProgressView("Preparando mídias").tint(.white).foregroundStyle(.white)
                .padding(18).background(.black.opacity(0.84),in:RoundedRectangle(cornerRadius:16))}
        }.preferredColorScheme(.dark)
            .photosPicker(isPresented:$showMore,selection:$picks,maxSelectionCount:max(1,PixelAlbumMedia.limit-1-extra.count),selectionBehavior:.ordered,matching:.any(of:[.images,.videos]))
            .onChange(of:picks){_,values in
                guard !values.isEmpty else{return};picks=[];importMore(values)
            }
            .overlay {
                if showEmoji {
                    PixelEmojiInlineOverlay(current: "", onClose: { withAnimation(emojiReduceMotion ? nil : .easeInOut(duration: 0.22)) { showEmoji=false } }) { value in
                        applyText(value, emoji: true)
                    }
                    .transition(.move(edge: .bottom))
                }
            }
            .fullScreenCover(isPresented:$showCrop){
                PixelPhotoCropEditor(data:working,accent:accent){result in working=result;showCrop=false}
            }
            .fullScreenCover(isPresented:$showFilters){
                PixelPhotoFilterEditor(data:working,accent:accent){result in working=result;showFilters=false}
            }
            .sheet(isPresented:$showDraw){
                PixelPhotoDrawDraft(data:working){data in working=data;showDraw=false}
            }
            .alert("Adicionar texto",isPresented:$showText){
                TextField("Texto",text:$overlayText)
                Button("Adicionar"){applyText(overlayText,emoji:false);overlayText=""}
                Button("Cancelar",role:.cancel){}
            }
            .alert("Prévia",isPresented:Binding(get:{notice != nil},set:{if !$0{notice=nil}})){
                Button("OK",role:.cancel){notice=nil}
            }message:{Text(notice ?? "")}
            .onDisappear{
                // A nested picker or editor is not cancellation of the draft.
                // Full-screen preview exits via the explicit close/send controls.
                if committed{importTask?.cancel()}
            }
    }
    private func cancelDraft(){
        importToken=UUID();importTask?.cancel();importTask=nil
        if !committed{PixelAlbumMedia.discard(extra);extra=[]}
        dismiss()
    }
    private var toolbar:some View{
        HStack(spacing:2){
            previewCircle("xmark",label:"Fechar"){cancelDraft()}
            Spacer(minLength:0)
            PixelFileShareButton(files:[.init(name:"Foto-Pixel.jpg",data:working,kind:.photo)]){
                Image(systemName:"square.and.arrow.down").font(.system(size:21,weight:.medium))
                    .foregroundStyle(.white).frame(width:40,height:40)
                    .background(Color(white:0.16).opacity(0.90),in:Circle()).frame(width:44,height:44)
            }.accessibilityLabel("Salvar ou compartilhar cópia")
            Button{highQuality.toggle()}label:{
                Text("HD").font(.system(size:12,weight:.bold))
                    .foregroundStyle(highQuality ? .black:.white.opacity(0.65))
                    .padding(5).background(highQuality ? Color.white:Color.gray.opacity(0.3),in:RoundedRectangle(cornerRadius:5))
                    .frame(width:40,height:40).background(Color(white:0.16).opacity(0.90),in:Circle())
                    .frame(width:44,height:44)
            }.buttonStyle(.plain).accessibilityLabel("Qualidade HD").accessibilityValue(highQuality ? "Ativada":"Desativada")
            previewCircle("crop.rotate",label:"Recortar e girar"){showCrop=true}
            previewCircle("face.smiling",label:"Adicionar emoji"){withAnimation(emojiReduceMotion ? nil : .easeInOut(duration:0.22)){showEmoji=true}}
            previewCircle("textformat",label:"Adicionar texto"){overlayText="";showText=true}
            previewCircle("pencil",label:"Desenhar"){showDraw=true}
        }
    }
    private func send(){
        guard !importing,let image=UIImage(data:working) else{return}
        let prepared=highQuality ? PixelPhotoJPEG.fitAttachment(working):PixelPhotoJPEG.normalize(image,maxDimension:1400).flatMap(PixelPhotoJPEG.fitAttachment)
        guard let prepared else{notice="Não foi possível preparar a foto.";return}
        let preserveLive=hasLiveMotion && !edited
        if onSend(prepared,caption,preserveLive,highQuality,extra){committed=true}
        else{notice="Não foi possível salvar as mídias."}
    }
    private func importMore(_ items:[PhotosPickerItem]){
        guard !importing,items.count<=PixelAlbumMedia.limit-1-extra.count else{return}
        let token=UUID();importToken=token;importing=true
        importTask=Task{@MainActor in
            do{
                let added=try await PixelAlbumImporter.prepare(items,highQuality:highQuality){_ in}
                guard !Task.isCancelled,importToken==token else{PixelAlbumMedia.discard(added);return}
                let combined=extra+added
                let initial=PixelAlbumMedia(photoJPEG:working,highQuality:highQuality)
                guard PixelAlbumMedia.validBatch([initial]+combined) else{PixelAlbumMedia.discard(added);importing=false;notice="Limite de mídias atingido.";return}
                extra=combined;importing=false
            }catch{guard importToken==token else{return};importing=false;notice="Não foi possível preparar as mídias selecionadas."}
        }
    }
    private func render(size:CGSize,_ paint:(UIGraphicsImageRendererContext)->Void){
        guard size.width>0,size.height>0 else{return}
        let f=UIGraphicsImageRendererFormat();f.scale=1;f.opaque=true
        let image=UIGraphicsImageRenderer(size:size,format:f).image(actions:paint)
        if let data=PixelPhotoJPEG.normalize(image,maxDimension:2400).flatMap(PixelPhotoJPEG.fitAttachment){working=data}
    }
    private func rotate(){
        guard let image=UIImage(data:working) else{return}
        let size=CGSize(width:image.size.height,height:image.size.width)
        render(size:size){ctx in
            ctx.cgContext.translateBy(x:size.width/2,y:size.height/2);ctx.cgContext.rotate(by:.pi/2)
            image.draw(in:CGRect(x:-image.size.width/2,y:-image.size.height/2,width:image.size.width,height:image.size.height))
        }
    }
    private func cropSquare(){
        guard let image=UIImage(data:working) else{return}
        let side=min(image.size.width,image.size.height)
        render(size:CGSize(width:side,height:side)){_ in
            image.draw(in:CGRect(x:(side-image.size.width)/2,y:(side-image.size.height)/2,width:image.size.width,height:image.size.height))
        }
    }
    private func applyText(_ value:String,emoji:Bool){
        let text=String(value.prefix(120)).trimmingCharacters(in:.whitespacesAndNewlines)
        guard !text.isEmpty,let image=UIImage(data:working) else{return}
        let size=image.size
        render(size:size){_ in
            image.draw(in:CGRect(origin:.zero,size:size))
            let font=UIFont.systemFont(ofSize:min(size.width,size.height)*(emoji ? 0.20:0.085),weight:.semibold)
            let paragraph=NSMutableParagraphStyle();paragraph.alignment = .center
            let attrs:[NSAttributedString.Key:Any]=[.font:font,.foregroundColor:UIColor.white,.paragraphStyle:paragraph,
                .strokeColor:UIColor.black,.strokeWidth:emoji ? 0:-2]
            let attributed=NSAttributedString(string:text,attributes:attrs)
            let w=size.width*0.90
            let bounds=attributed.boundingRect(with:CGSize(width:w,height:size.height*0.85),options:[.usesLineFragmentOrigin,.usesFontLeading],context:nil)
            attributed.draw(with:CGRect(x:size.width*0.05,y:max(0,(size.height-bounds.height)/2),width:w,height:min(size.height,bounds.height+4)),options:[.usesLineFragmentOrigin,.usesFontLeading],context:nil)
        }
    }
}

private struct PixelPhotoDrawDraft:View{
    @Environment(\.dismiss) private var dismiss
    let data:Data
    let onSave:(Data)->Void
    @State private var strokes:[[CGPoint]]=[]
    @State private var current:[CGPoint]=[]
    var body:some View{
        VStack{
            HStack{
                previewCircle("xmark",label:"Cancelar"){dismiss()}
                Spacer()
                Button("Desfazer"){if !strokes.isEmpty{strokes.removeLast()}}.foregroundStyle(.white).disabled(strokes.isEmpty)
                Button("Concluir"){save()}.foregroundStyle(.white).fontWeight(.semibold).padding(.leading,12)
            }.padding(.horizontal,12)
            if let image=UIImage(data:data){
                GeometryReader{geo in
                    let scale=min(geo.size.width/image.size.width,geo.size.height/image.size.height)
                    let size=CGSize(width:max(1,image.size.width*scale),height:max(1,image.size.height*scale))
                    ZStack{
                        Image(uiImage:image).resizable().frame(width:size.width,height:size.height)
                        Canvas{context,canvas in
                            for line in strokes+[current]{
                                guard let first=line.first else{continue}
                                var p=Path();p.move(to:CGPoint(x:first.x*canvas.width,y:first.y*canvas.height))
                                for point in line.dropFirst(){p.addLine(to:CGPoint(x:point.x*canvas.width,y:point.y*canvas.height))}
                                context.stroke(p,with:.color(.white),style:StrokeStyle(lineWidth:max(2,min(canvas.width,canvas.height)*0.009),lineCap:.round,lineJoin:.round))
                            }
                        }.frame(width:size.width,height:size.height)
                            .contentShape(Rectangle())
                            .gesture(DragGesture(minimumDistance:0).onChanged{value in
                                current.append(CGPoint(x:min(1,max(0,value.location.x/size.width)),y:min(1,max(0,value.location.y/size.height))))
                            }.onEnded{_ in if !current.isEmpty{strokes.append(current)};current=[]})
                    }.frame(width:geo.size.width,height:geo.size.height)
                }
            }
        }.background(Color.black.ignoresSafeArea()).preferredColorScheme(.dark)
    }
    private func save(){
        guard let image=UIImage(data:data) else{return}
        let size=image.size
        let f=UIGraphicsImageRendererFormat();f.scale=1;f.opaque=true
        let edited=UIGraphicsImageRenderer(size:size,format:f).image{ctx in
            image.draw(in:CGRect(origin:.zero,size:size))
            let c=ctx.cgContext;c.setStrokeColor(UIColor.white.cgColor);c.setLineWidth(max(2,min(size.width,size.height)*0.009))
            c.setLineCap(.round);c.setLineJoin(.round)
            for line in strokes{
                guard let first=line.first else{continue}
                c.beginPath();c.move(to:CGPoint(x:first.x*size.width,y:first.y*size.height))
                for pt in line.dropFirst(){c.addLine(to:CGPoint(x:pt.x*size.width,y:pt.y*size.height))}
                c.strokePath()
            }
        }
        if let jpeg=PixelPhotoJPEG.normalize(edited,maxDimension:2400).flatMap(PixelPhotoJPEG.fitAttachment){onSave(jpeg)}
    }
}

// Older metadata-only messages intentionally cannot share a nonexistent file.
struct PixelDocumentReadPreview:View{
    @Environment(\.dismiss) private var dismiss
    let document:PixelDocumentMetadata
    private var name:String{let value=(document.fileName as NSString).deletingPathExtension;return value.isEmpty ? document.fileName:value}
    private var type:String{UTType(filenameExtension:(document.fileName as NSString).pathExtension)?.localizedDescription ?? "Documento"}
    var body:some View{
        ZStack(alignment:.top){
            Color.black.ignoresSafeArea()
            VStack(spacing:5){
                Text(name).font(.system(size:22,weight:.bold)).foregroundStyle(.white)
                Text(type).font(.system(size:14)).foregroundStyle(.gray)
                Text(document.bytes.map{ $0<1000 ? "\($0) "+($0==1 ? "byte":"bytes"):pixelChatDocumentSize($0)} ?? "Tamanho não informado").font(.system(size:14)).foregroundStyle(.gray)
            }.multilineTextAlignment(.center).padding(.horizontal,20).frame(maxWidth:.infinity,maxHeight:.infinity)
            HStack{
                PixelRoundButton(icon:"xmark",color:.white,label:"Fechar"){dismiss()}
                Spacer()
                Text(name).font(.headline).foregroundStyle(.white).lineLimit(1)
                Spacer()
                Image(systemName:"square.and.arrow.up").foregroundStyle(.gray).frame(width:44,height:44).accessibilityLabel("Arquivo original indisponível para compartilhar")
            }.padding(.horizontal,16).padding(.top,10)
        }.preferredColorScheme(.dark)
    }
}


enum PixelLocalMediaFilter:Int,CaseIterable,Identifiable{
    case none,pop,mono,cold,chrome,fade
    var id:Int{rawValue}
    var title:String{["Nenhum","Pop","P&B","Frio","Cromo","Filme"][rawValue]}
    var ciName:String?{[nil,"CIPhotoEffectProcess","CIPhotoEffectMono","CIPhotoEffectTransfer","CIPhotoEffectChrome","CIPhotoEffectFade"][rawValue]}
    func apply(_ image:CIImage)->CIImage{
        guard let ciName,let filter=CIFilter(name:ciName) else{return image}
        filter.setValue(image,forKey:kCIInputImageKey)
        return filter.outputImage?.cropped(to:image.extent) ?? image
    }
    func photo(_ data:Data)->Data{
        guard self != .none,let image=CIImage(data:data),let cg=CIContext().createCGImage(apply(image),from:image.extent),
              let jpeg=PixelPhotoJPEG.normalize(UIImage(cgImage:cg),maxDimension:2400),
              let fitted=PixelPhotoJPEG.fitAttachment(jpeg) else{return data}
        return fitted
    }
}
private struct PixelPhotoFilterEditor:View{
    @Environment(\.dismiss) private var dismiss
    let data:Data
    let accent:Color
    let onSave:(Data)->Void
    @State private var selection:PixelLocalMediaFilter = .none
    @State private var previews:[PixelLocalMediaFilter:Data]=[:]
    var body:some View{
        VStack(spacing:12){
            HStack{previewCircle("chevron.left",label:"Voltar"){dismiss()};Spacer()
                Button{onSave(selection.photo(data))}label:{Image(systemName:"checkmark").font(.title3.bold()).frame(width:44,height:44).background(accent,in:Circle()).foregroundStyle(pixelAccentActionIconInk)}.buttonStyle(.plain)
            }.padding(.horizontal,16)
            if let image=UIImage(data:previews[selection] ?? data){Image(uiImage:image).resizable().scaledToFit().frame(maxWidth:.infinity,maxHeight:.infinity).padding(20)}
            ScrollView(.horizontal){
                HStack(spacing:10){
                    ForEach(PixelLocalMediaFilter.allCases){filter in
                        Button{selection=filter}label:{
                            VStack(spacing:7){
                                if let image=UIImage(data:previews[filter] ?? data){Image(uiImage:image).resizable().scaledToFill().frame(width:66,height:82).clipped().clipShape(RoundedRectangle(cornerRadius:7)).overlay{RoundedRectangle(cornerRadius:7).strokeBorder(selection==filter ? .white:.clear,lineWidth:2)}}
                                Text(filter.title).font(.caption).foregroundStyle(.white)
                            }
                        }.buttonStyle(.plain).accessibilityAddTraits(selection==filter ? .isSelected:[])
                    }
                }.padding(.horizontal,16)
            }.scrollIndicators(.hidden).padding(.vertical,12)
        }.background(Color.black.ignoresSafeArea()).preferredColorScheme(.dark)
            .task{let thumbnail=PixelPhotoJPEG.decode(data,maxDimension:650) ?? data
                for filter in PixelLocalMediaFilter.allCases{guard !Task.isCancelled else{return};previews[filter]=filter.photo(thumbnail)}
            }
    }
}
private struct PixelPhotoCropEditor:View{
    @Environment(\.dismiss) private var dismiss
    let data:Data
    let accent:Color
    let onSave:(Data)->Void
    @State private var angle:Double=0
    @State private var quarterTurns=0
    @State private var mirrored=false
    @State private var crop=CGRect(x:0,y:0,width:1,height:1)
    private var rotatedAngle:Double{angle+Double(quarterTurns)*90}
    var body:some View{
        VStack(spacing:4){
            GeometryReader{geo in
                if let image=UIImage(data:data){
                    let rotated=quarterTurns%2 != 0
                    let logical=rotated ? CGSize(width:image.size.height,height:image.size.width):image.size
                    let scale=min((geo.size.width-32)/max(1,logical.width),(geo.size.height-18)/max(1,logical.height))
                    let size=CGSize(width:max(1,logical.width*scale),height:max(1,logical.height*scale))
                    let box=CGRect(x:crop.minX*size.width,y:crop.minY*size.height,width:crop.width*size.width,height:crop.height*size.height)
                    ZStack(alignment:.topLeading){
                        Color.black
                        Image(uiImage:image).resizable().frame(width:image.size.width*scale,height:image.size.height*scale)
                            .scaleEffect(x:mirrored ? -1:1,y:1).rotationEffect(.degrees(rotatedAngle))
                            .position(x:size.width/2,y:size.height/2)
                        Canvas{context,_ in
                            var mask=Path(CGRect(origin:.zero,size:size));mask.addRect(box)
                            context.fill(mask,with:.color(.black.opacity(0.55)),style:FillStyle(eoFill:true))
                            context.stroke(Path(box),with:.color(.white),lineWidth:1)
                            var grid=Path()
                            for index in 1...2{
                                let x=box.minX+box.width*CGFloat(index)/3,y=box.minY+box.height*CGFloat(index)/3
                                grid.move(to:CGPoint(x:x,y:box.minY));grid.addLine(to:CGPoint(x:x,y:box.maxY))
                                grid.move(to:CGPoint(x:box.minX,y:y));grid.addLine(to:CGPoint(x:box.maxX,y:y))
                            }
                            context.stroke(grid,with:.color(.white.opacity(0.4)),lineWidth:0.7)
                        }.allowsHitTesting(false)
                        ForEach(0..<4,id:\.self){corner in
                            let x=corner%2==0 ? box.minX:box.maxX
                            let y=corner/2==0 ? box.minY:box.maxY
                            Rectangle().strokeBorder(.white,lineWidth:2).frame(width:13,height:13)
                                .frame(width:44,height:44).contentShape(Rectangle()).position(x:x,y:y)
                                .gesture(DragGesture(minimumDistance:0,coordinateSpace:.named("crop.canvas")).onChanged{value in
                                    resize(corner:corner,x:value.location.x/size.width,y:value.location.y/size.height)
                                }).accessibilityLabel("Ajustar canto do recorte")
                        }
                    }.frame(width:size.width,height:size.height).coordinateSpace(name:"crop.canvas")
                        .frame(maxWidth:.infinity,maxHeight:.infinity)
                }
            }
            Text(String(format:"%+.0f°",angle)).font(.system(.caption,design:.monospaced)).foregroundStyle(.white)
            VStack(spacing:0){
                HStack(spacing:0){ForEach(0..<19,id:\.self){i in Rectangle().fill(.white.opacity(i%3==0 ? 0.8:0.36)).frame(width:1,height:i%3==0 ? 10:5).frame(maxWidth:.infinity)}}
                Slider(value:$angle,in:-45...45,step:1).tint(.white).accessibilityLabel("Inclinar foto")
            }.padding(.horizontal,57)
            HStack{
                previewCircle("rotate.left",label:"Girar 90 graus"){quarterTurns=(quarterTurns+1)%4;crop=CGRect(x:0,y:0,width:1,height:1)}
                Spacer()
                Button("Redefinir"){angle=0;quarterTurns=0;mirrored=false;crop=CGRect(x:0,y:0,width:1,height:1)}.foregroundStyle(.white)
                Spacer()
                previewCircle("arrow.left.and.right",label:"Espelhar foto"){mirrored.toggle()}
            }.padding(.horizontal,12)
            HStack{
                previewCircle("xmark",label:"Cancelar"){dismiss()}
                Spacer()
                Button(action:save){Image(systemName:"checkmark").font(.title3.bold()).frame(width:44,height:44).background(accent,in:Circle()).foregroundStyle(pixelAccentActionIconInk)}.buttonStyle(.plain).accessibilityLabel("Concluir recorte")
            }.padding(.horizontal,12).padding(.bottom,10)
        }.foregroundStyle(.white).background(Color(white:0.07).ignoresSafeArea()).preferredColorScheme(.dark)
    }
    private func resize(corner:Int,x:CGFloat,y:CGFloat){
        var left=crop.minX,right=crop.maxX,top=crop.minY,bottom=crop.maxY
        if corner%2==0{left=max(0,min(right-0.12,x))}else{right=min(1,max(left+0.12,x))}
        if corner/2==0{top=max(0,min(bottom-0.12,y))}else{bottom=min(1,max(top+0.12,y))}
        crop=CGRect(x:left,y:top,width:right-left,height:bottom-top)
    }
    private func save(){
        guard let image=UIImage(data:data) else{return}
        let logical=quarterTurns%2 != 0 ? CGSize(width:image.size.height,height:image.size.width):image.size
        let rect=CGRect(x:logical.width*crop.minX,y:logical.height*crop.minY,width:logical.width*crop.width,height:logical.height*crop.height)
        let format=UIGraphicsImageRendererFormat();format.scale=1;format.opaque=true
        let result=UIGraphicsImageRenderer(size:rect.size,format:format).image{ctx in
            let g=ctx.cgContext;g.setFillColor(UIColor.black.cgColor);g.fill(CGRect(origin:.zero,size:rect.size))
            g.translateBy(x:logical.width/2-rect.minX,y:logical.height/2-rect.minY)
            g.rotate(by:CGFloat(rotatedAngle * .pi/180));g.scaleBy(x:mirrored ? -1:1,y:1)
            image.draw(in:CGRect(x:-image.size.width/2,y:-image.size.height/2,width:image.size.width,height:image.size.height))
        }
        if let jpeg=PixelPhotoJPEG.normalize(result,maxDimension:2400).flatMap(PixelPhotoJPEG.fitAttachment){onSave(jpeg)}
    }
}


struct PixelChatVideoSendPreview:View{
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    let media:PixelVideoMedia
    let videoNote:Bool
    let recipient:String
    let accent:Color
    let sendInk:Color
    let onSend:(PixelVideoMedia,String)->Bool
    @State private var caption=""
    @State private var player:AVPlayer?
    @State private var duration:Double=0
    @State private var lower:Double=0
    @State private var upper:Double=1
    @State private var muted=false
    @State private var filter:PixelLocalMediaFilter = .none
    @State private var filterPanel=false
    @State private var filterBeforePanel:PixelLocalMediaFilter = .none
    @State private var frames:[Data]=[]
    @State private var exporting=false
    @State private var problem=false
    @State private var exportTask:Task<Void,Never>?
    private var length:Double{max(0,duration*(upper-lower))}
    var body:some View{
        VStack(spacing:0){
            HStack(spacing:9){
                previewCircle("xmark",label:"Fechar"){exportTask?.cancel();dismiss()}
                Spacer()
                if let url=media.url{ShareLink(item:url){Image(systemName:"square.and.arrow.up").font(.system(size:20)).frame(width:40,height:40).background(.black.opacity(0.55),in:Circle())}.accessibilityLabel("Compartilhar vídeo original")}
                previewCircle(muted ? "speaker.slash.fill":"speaker.wave.2.fill",label:muted ? "Ativar som":"Silenciar"){muted.toggle();player?.isMuted=muted}
                previewCircle("wand.and.stars",label:"Filtros"){player?.pause();filterBeforePanel=filter;filterPanel=true}
            }.padding(.horizontal,12).padding(.top,8)
            if !videoNote{
                trimTimeline.frame(height:46).padding(.horizontal,12).padding(.top,9)
                HStack(spacing:7){
                    Button{muted.toggle();player?.isMuted=muted}label:{Image(systemName:muted ? "speaker.slash.fill":"speaker.wave.2.fill").frame(width:36,height:30).background(.white.opacity(0.15),in:Capsule())}.buttonStyle(.plain)
                    Text(String(format:"%d:%02d",Int(length)/60,Int(length)%60)+" · "+ByteCountFormatter.string(fromByteCount:Int64(media.bytes),countStyle:.file)).font(.caption).padding(8).background(.white.opacity(0.15),in:Capsule())
                    Spacer()
                }.padding(.horizontal,12).padding(.vertical,7)
            }
            GeometryReader{geo in
                if let player,!filterPanel{
                    if videoNote{
                        VideoPlayer(player:player).frame(width:min(geo.size.width,geo.size.height),height:min(geo.size.width,geo.size.height)).clipShape(Circle()).frame(maxWidth:.infinity,maxHeight:.infinity)
                    }else{VideoPlayer(player:player).frame(maxWidth:.infinity,maxHeight:.infinity)}
                }else{ProgressView().tint(.white).frame(maxWidth:.infinity,maxHeight:.infinity)}
            }
            if videoNote{Text("Recado de vídeo · até 1 minuto").font(.caption).foregroundStyle(.white.opacity(0.72)).padding(8)}
            else{
                Button{player?.pause();filterBeforePanel=filter;filterPanel=true}label:{Label("Filtros",systemImage:"wand.and.stars").font(.system(size:14,weight:.semibold)).padding(8).background(.white.opacity(0.11),in:Capsule())}.buttonStyle(.plain).padding(.bottom,6)
            }
            PixelAttachmentPreviewFooter(caption:$caption,recipient:recipient,accent:accent,sendInk:sendInk,enabled:!exporting && duration>0,send:send)
        }.foregroundStyle(.white).background(Color.black.ignoresSafeArea()).preferredColorScheme(.dark)
            .overlay{if exporting{ProgressView("Preparando vídeo…").tint(.white).padding(18).background(.black.opacity(0.82),in:RoundedRectangle(cornerRadius:16))}}
            .task(id:media.id){await load()}
            .onDisappear{player?.pause()}
            .onChange(of:scenePhase){_,phase in if phase != .active{player?.pause()}}
            .fullScreenCover(isPresented:$filterPanel){
                VStack(spacing:10){
                    HStack{previewCircle("chevron.left",label:"Voltar"){filter=filterBeforePanel;applyFilter();filterPanel=false};Spacer()
                        Button{filterPanel=false}label:{Image(systemName:"checkmark").font(.title3.bold()).frame(width:44,height:44).background(accent,in:Circle()).foregroundStyle(pixelAccentActionIconInk)}.buttonStyle(.plain)
                    }.padding(.horizontal,16)
                    if let player{VideoPlayer(player:player).frame(maxWidth:.infinity,maxHeight:.infinity).padding(16)}
                    ScrollView(.horizontal){
                        HStack(spacing:10){
                            ForEach(PixelLocalMediaFilter.allCases){option in
                                Button{filter=option;applyFilter()}label:{
                                    VStack(spacing:6){
                                        if let original=media.thumbnail,let im=UIImage(data:option.photo(original)){Image(uiImage:im).resizable().scaledToFill().frame(width:64,height:82).clipped().clipShape(RoundedRectangle(cornerRadius:7)).overlay{RoundedRectangle(cornerRadius:7).strokeBorder(filter==option ? .white:.clear,lineWidth:2)}}
                                        Text(option.title).font(.caption).foregroundStyle(.white)
                                    }
                                }.buttonStyle(.plain).accessibilityAddTraits(filter==option ? .isSelected:[])
                            }
                        }.padding(.horizontal,16)
                    }.scrollIndicators(.hidden).padding(.bottom,12)
                }.background(Color.black.ignoresSafeArea()).preferredColorScheme(.dark)
            }
            .alert("Não foi possível preparar o vídeo",isPresented:$problem){Button("OK",role:.cancel){}}
    }
    private var trimTimeline:some View{
        GeometryReader{geo in
            let width=max(1,geo.size.width),left=CGFloat(lower)*width,right=CGFloat(upper)*width
            ZStack(alignment:.leading){
                HStack(spacing:1){
                    let images=frames.isEmpty ? [media.thumbnail].compactMap{$0}:frames
                    ForEach(Array(images.enumerated()),id:\.offset){_,data in
                        if let ui=UIImage(data:data){Image(uiImage:ui).resizable().scaledToFill().frame(width:max(1,width/CGFloat(images.count)-1),height:42).clipped()}
                    }
                }.frame(width:width,height:42).background(.white.opacity(0.1)).clipped()
                Rectangle().fill(.black.opacity(0.55)).frame(width:left,height:42)
                Rectangle().fill(.black.opacity(0.55)).frame(width:max(0,width-right),height:42).offset(x:right)
                RoundedRectangle(cornerRadius:4).strokeBorder(.white,lineWidth:2).frame(width:max(1,right-left),height:44).offset(x:left)
                ForEach(0..<2,id:\.self){edge in
                    Capsule().fill(.white).frame(width:5,height:43).frame(width:26,height:46).contentShape(Rectangle())
                        .position(x:edge==0 ? left:right,y:23)
                        .gesture(DragGesture(minimumDistance:0,coordinateSpace:.named("video.trim")).onChanged{value in
                            guard duration>0 else{return}
                            let fraction=Double(value.location.x/width),gap=min(1,0.5/duration)
                            if edge==0{lower=max(0,min(upper-gap,fraction))}
                            else{upper=min(1,max(lower+gap,fraction))}
                            seekTrim(edge==0 ? lower:upper)
                        }.onEnded{_ in seekTrim(lower)})
                        .accessibilityLabel(edge==0 ? "Início do vídeo":"Fim do vídeo")
                        .accessibilityAdjustableAction{direction in
                            let step=min(0.2,1/max(1,duration))
                            let delta=direction == .increment ? step:-step
                            if edge==0{lower=max(0,min(upper-step,lower+delta))}else{upper=min(1,max(lower+step,upper+delta))}
                            seekTrim(lower)
                        }
                }
            }.coordinateSpace(name:"video.trim")
        }
    }
    @MainActor private func load() async{
        guard let url=media.url else{problem=true;return}
        let asset=AVURLAsset(url:url)
        guard let time=try? await asset.load(.duration),time.seconds.isFinite,time.seconds>0 else{problem=true;return}
        duration=time.seconds;player=AVPlayer(url:url)
        let length=time.seconds
        frames=await Task.detached(priority:.userInitiated){
            let generator=AVAssetImageGenerator(asset:AVURLAsset(url:url));generator.appliesPreferredTrackTransform=true;generator.maximumSize=CGSize(width:180,height:180)
            return (0..<9).compactMap{index -> Data? in
                guard let cg=try? generator.copyCGImage(at:CMTime(seconds:length*Double(index)/9,preferredTimescale:600),actualTime:nil) else{return nil}
                return UIImage(cgImage:cg).jpegData(compressionQuality:0.65)
            }
        }.value
    }
    private func seekTrim(_ fraction:Double){
        player?.pause()
        player?.currentItem?.forwardPlaybackEndTime=CMTime(seconds:duration*upper,preferredTimescale:600)
        player?.seek(to:CMTime(seconds:duration*fraction,preferredTimescale:600),toleranceBefore:.zero,toleranceAfter:.zero)
    }
    private func applyFilter(){
        guard let item=player?.currentItem,let url=media.url else{return}
        let selected=filter
        item.videoComposition=selected == .none ? nil:AVVideoComposition(asset:AVURLAsset(url:url),applyingCIFiltersWithHandler:{request in
            request.finish(with:selected.apply(request.sourceImage),context:nil)
        })
    }
    private func send(){
        guard !exporting,let url=media.url,duration>0 else{return}
        player?.pause()
        if lower<0.001,upper>0.999,!muted,filter == .none{
            if !onSend(media,caption){problem=true};return
        }
        exporting=true
        let selected=filter,mute=muted
        let range=CMTimeRange(start:CMTime(seconds:duration*lower,preferredTimescale:600),duration:CMTime(seconds:length,preferredTimescale:600))
        exportTask=Task{@MainActor in
            do{
                let edited=try await PixelVideoFiles.importAsset(AVURLAsset(url:url),trim:range,muted:mute,filter:selected)
                guard !Task.isCancelled else{PixelVideoFiles.removeDraft(edited);return}
                if !onSend(edited,caption){PixelVideoFiles.removeDraft(edited);problem=true}
            }catch{if !Task.isCancelled{problem=true}}
            exporting=false
        }
    }
}
