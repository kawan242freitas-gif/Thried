import SwiftUI
import PhotosUI
import UIKit
import AVKit
import AVFoundation
import UniformTypeIdentifiers
import ImageIO

private struct PixelFeedbackAttachment:Identifiable{
    let id=UUID()
    var image:Data?
    var movie:URL?
    var thumbnail:Data?
    var isMovie:Bool{movie != nil}
    var preview:Data?{image ?? thumbnail}
    func clean(){if let movie{try? FileManager.default.removeItem(at:movie)}}
}

struct PixelFeedbackView:View{
    @Environment(\.dismiss) private var dismiss
    @Environment(\.pixelAccent) private var accent
    @EnvironmentObject private var shakeFeedback:PixelShakeFeedbackController
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var feedbackToken=UUID()
    @State private var shakeConfirmation:UUID?
    @State private var headerHeight:CGFloat=70
    @AppStorage("pixel.feedback.introSeen") private var introSeen=false
    @AppStorage("pixel.feedback.shakePreference") private var shake=false
    @State private var intro=false
    @State private var draft=""
    @State private var attachments:[PixelFeedbackAttachment]=[]
    @State private var selectedItems:[PhotosPickerItem]=[]
    @State private var pick=false
    @State private var loading=false
    @State private var importTask:Task<Void,Never>?
    @State private var editing:PixelFeedbackAttachment?
    @State private var discard=false
    @State private var help=false
    @State private var notice:String?
    @FocusState private var focused:Bool
    private var canSend:Bool{!draft.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty && !loading}
    var body:some View{
        VStack(spacing:0){
            AccountHeader(title:"Enviar feedback",left:.close,leftLabel:"Fechar",action:{
                focused=false
                withAnimation(reduceMotion ? nil:.easeInOut(duration:0.25)){discard=true}
            }){
                Button{focused=false;notice="O serviço de suporte ainda não está conectado. Nenhum feedback ou anexo foi enviado."}label:{
                    Text("Enviar").font(.system(size:17,weight:.semibold))
                        .foregroundStyle(canSend ? Color.black:pixelMuted)
                        .padding(.horizontal,16).frame(height:44)
                        .background(canSend ? accent:pixelSurface(0.27),in:Capsule())
                }.buttonStyle(.plain).disabled(!canSend)
            }.fixedSize(horizontal:false,vertical:true)
                // A large sheet starts at its rounded top edge, where the
                // system may report zero local top safe-area inset. Match
                // the spacing of the other modal forms before laying out
                // the glass controls; do not move or clip them with offset.
                .padding(.top,16)
                .background(pixelBackground)
                .background{GeometryReader{geo in
                    Color.clear.preference(key:AccountHeaderHeightKey.self,value:geo.size.height)
                }}
            ScrollView{
                VStack(alignment:.leading,spacing:0){
                    helpText(centered:false).padding(.horizontal,20).padding(.top,25).padding(.bottom,17)
                    AccountCard{
                        ZStack(alignment:.topLeading){
                            TextEditor(text:$draft).font(.system(size:17)).scrollContentBackground(.hidden)
                                .background(Color.clear).focused($focused)
                                .accessibilityLabel("Descreva o problema técnico")
                            if draft.isEmpty{
                                Text("Descreva o problema técnico").font(.system(size:17))
                                    .foregroundStyle(pixelMuted).padding(.top,8).padding(.leading,5)
                                    .allowsHitTesting(false).accessibilityHidden(true)
                            }
                        }.padding(16).frame(height:140)
                    }
                    AccountSectionLabel(title:"Gravação ou capturas de tela (opcional)").padding(.top,28)
                    attachmentCard
                    AccountNote(text:"Toque em uma captura de tela para editar ou remover informações sensíveis.").padding(.bottom,20)
                    Button{notice="O Pixel não coleta nem envia dados técnicos nesta versão. As mídias escolhidas são temporárias e podem ser removidas antes de fechar."}label:{
                        (Text("O feedback e os anexos permanecem neste dispositivo. Nenhum dado técnico será enviado nesta versão. ").foregroundColor(pixelMuted)+Text("Saiba mais").foregroundColor(accent).fontWeight(.semibold))
                            .font(.system(size:13.5)).lineSpacing(3).frame(maxWidth:.infinity,alignment:.leading)
                            .padding(.horizontal,20)
                    }.buttonStyle(.plain).padding(.vertical,12)
                    AccountCard{AccountToggle(title:"Chacoalhar o celular para enviar feedback",value:$shake)}.padding(.top,16)
                    AccountNote(text:shakeFeedback.sensorProblem && shake
                        ? "O sensor complementar está indisponível. O Pixel ainda tentará reconhecer o gesto nativo do iOS."
                        : "Quando ativado, chacoalhe o iPhone para abrir este formulário. Se ele já estiver aberto, aparecerá uma confirmação. Nenhum feedback é enviado automaticamente.")
                }.padding(.horizontal,16).padding(.bottom,24)
            }.scrollIndicators(.hidden).scrollDismissesKeyboard(.interactively)
        }
        .background(pixelBackground.ignoresSafeArea())
        .onPreferenceChange(AccountHeaderHeightKey.self){headerHeight=$0}
        .background{
            PixelNativeShakeBridge(controller:shakeFeedback,enabled:shake && !intro && !help && !pick && editing==nil && !discard && notice==nil)
                .frame(width:1,height:1)
                .accessibilityHidden(true)
                .allowsHitTesting(false)
        }
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden,for:.navigationBar).toolbar(.hidden,for:.tabBar)
        .modifier(PixelAccountTabHidden())
        .onAppear{shakeFeedback.setFeedbackVisible(feedbackToken,visible:true);if !introSeen{intro=true}}
        .onChange(of:shakeFeedback.feedbackSignal){_,signal in
            guard shake,!intro,!help,!pick,editing==nil,!discard,notice==nil else{return}
            UIImpactFeedbackGenerator(style:.light).impactOccurred()
            withAnimation(reduceMotion ? nil:.easeInOut(duration:0.18)){shakeConfirmation=signal}
        }
        .overlay(alignment:.top){
            if shakeConfirmation != nil{
                Label("Gesto detectado. O formulário já está aberto.",systemImage:"checkmark.circle.fill")
                    .font(.system(size:14,weight:.semibold))
                    .foregroundStyle(pixelInk)
                    .padding(.horizontal,16).padding(.vertical,12)
                    .background(pixelCard,in:Capsule())
                    .padding(.horizontal,12).padding(.top,headerHeight+4)
                    .allowsHitTesting(false)
                    .accessibilityLabel("Gesto detectado. O formulário já está aberto.")
                    .transition(.opacity)
            }
        }
        .task(id:shakeConfirmation){
            guard let signal=shakeConfirmation else{return}
            try? await Task.sleep(for:.seconds(2.5))
            guard !Task.isCancelled,shakeConfirmation==signal else{return}
            withAnimation(reduceMotion ? nil:.easeInOut(duration:0.18)){shakeConfirmation=nil}
        }
        .pixelBottomSheet(isPresented:$intro,onDismiss:{introSeen=true}){
            PixelFeedbackIntro{introSeen=true;intro=false}
        }
        .sheet(isPresented:$help){PixelNavigationStack{AccountHelpDetail(title:"Central de ajuda")}}
        .photosPicker(isPresented:$pick,selection:$selectedItems,maxSelectionCount:max(1,4-attachments.count),matching:.any(of:[.images,.videos]))
        .onChange(of:selectedItems){_,items in
            guard !items.isEmpty else{return}
            load(items)
        }
        .sheet(item:$editing){item in
            PixelFeedbackAttachmentEditor(item:item,onSave:{data in
                if let i=attachments.firstIndex(where:{$0.id==item.id}){attachments[i].image=data}
                editing=nil
            },onRemove:{remove(item);editing=nil})
        }
        .accessibilityHidden(discard)
        .allowsHitTesting(!discard)
        .overlay{
            if discard{
                PixelFeedbackDiscardOverlay(onDiscard:{
                    clearDraft();discard=false;dismiss()
                },onContinue:{
                    withAnimation(reduceMotion ? nil:.easeInOut(duration:0.25)){discard=false}
                })
            }
        }
        .alert("Feedback do Pixel",isPresented:Binding(get:{notice != nil},set:{if !$0{notice=nil}})){
            Button("OK",role:.cancel){notice=nil}
        }message:{Text(notice ?? "")}
        .onDisappear{
            shakeFeedback.setFeedbackVisible(feedbackToken,visible:false)
            if !intro && !help && !pick && editing==nil{clearDraft()}
        }
    }
    private func helpText(centered:Bool)->some View{
        Button{focused=false;help=true}label:{
            (Text("Para outros problemas, como spam ou golpes, você pode encontrar respostas na ").foregroundColor(pixelMuted)+Text("Central de Ajuda.").foregroundColor(accent).fontWeight(.semibold))
                .font(.system(size:13.5)).lineSpacing(3).multilineTextAlignment(centered ? .center:.leading)
                .frame(maxWidth:.infinity,alignment:centered ? .center:.leading)
        }.buttonStyle(.plain)
    }
    private var attachmentCard:some View{
        AccountCard{
            ScrollView(.horizontal){
                HStack(spacing:10){
                    ForEach(attachments){item in
                        Button{focused=false;editing=item}label:{
                            ZStack{
                                RoundedRectangle(cornerRadius:8).fill(accountSheetCard)
                                if let data=item.preview,let image=UIImage(data:data){
                                    Image(uiImage:image).resizable().scaledToFill().frame(width:90,height:90).clipped()
                                }
                                if item.isMovie{Image(systemName:"play.circle.fill").font(.title).foregroundStyle(.white)}
                            }.frame(width:90,height:90).clipShape(RoundedRectangle(cornerRadius:8))
                        }.buttonStyle(.plain).accessibilityLabel(item.isMovie ? "Revisar gravação":"Editar captura")
                    }
                    if attachments.count<4{
                        Button{focused=false;pick=true}label:{
                            ZStack{
                                RoundedRectangle(cornerRadius:8).fill(accountSheetCard)
                                if loading{ProgressView().tint(pixelInk)}
                                else{Image(systemName:"photo.badge.plus").font(.system(size:23,weight:.medium)).foregroundStyle(pixelInk)}
                            }.frame(width:90,height:90)
                        }.buttonStyle(.plain).disabled(loading).accessibilityLabel("Adicionar captura ou gravação")
                    }
                }.padding(20)
            }.scrollIndicators(.hidden)
        }
    }
    private func load(_ items:[PhotosPickerItem]){
        importTask?.cancel()
        loading=true
        importTask=Task{
            for item in items.prefix(max(0,4-attachments.count)){
                if Task.isCancelled{break}
                do{
                    if item.supportedContentTypes.contains(where:{$0.conforms(to:.movie)}){
                        guard let picked=try await item.loadTransferable(type:PixelPickedMovie.self) else{continue}
                        var keep=false
                        defer{if !keep{try? FileManager.default.removeItem(at:picked.url)}}
                        let attrs=try FileManager.default.attributesOfItem(atPath:picked.url.path)
                        let size=(attrs[.size] as? NSNumber)?.intValue ?? 0
                        let asset=AVURLAsset(url:picked.url)
                        let time=try await asset.load(.duration)
                        let duration=time.seconds
                        guard !Task.isCancelled,size>0,size<=100_000_000,duration.isFinite,duration>0,duration<=120 else{
                            notice="Escolha uma gravação de até 2 minutos e 100 MB.";continue
                        }
                        try? FileManager.default.setAttributes([.protectionKey:FileProtectionType.complete],ofItemAtPath:picked.url.path)
                        let generator=AVAssetImageGenerator(asset:asset)
                        generator.appliesPreferredTrackTransform=true;generator.maximumSize=CGSize(width:360,height:360)
                        let cg=try? generator.copyCGImage(at:.zero,actualTime:nil)
                        let thumbnail=cg.flatMap{UIImage(cgImage:$0).jpegData(compressionQuality:0.75)}
                        guard !Task.isCancelled else{continue}
                        attachments.append(PixelFeedbackAttachment(movie:picked.url,thumbnail:thumbnail));keep=true
                    }else if let data=try await item.loadTransferable(type:Data.self),data.count<=20_000_000{
                        guard !Task.isCancelled else{break}
                        let opts=[kCGImageSourceCreateThumbnailFromImageAlways:true,kCGImageSourceCreateThumbnailWithTransform:true,kCGImageSourceThumbnailMaxPixelSize:1800] as CFDictionary
                        if let source=CGImageSourceCreateWithData(data as CFData,nil),
                           let cg=CGImageSourceCreateThumbnailAtIndex(source,0,opts),
                           let flat=UIImage(cgImage:cg).jpegData(compressionQuality:0.9){
                            attachments.append(PixelFeedbackAttachment(image:flat))
                        }else{notice="Não foi possível abrir esta imagem."}
                    }else{notice="Escolha uma imagem de até 20 MB."}
                }catch{if !Task.isCancelled{notice="Não foi possível carregar a mídia selecionada."}}
            }
            if !Task.isCancelled{loading=false;selectedItems=[]}
        }
    }
    private func remove(_ item:PixelFeedbackAttachment){
        item.clean();attachments.removeAll{$0.id==item.id}
    }
    private func clearDraft(){
        importTask?.cancel();importTask=nil
        attachments.forEach{$0.clean()};attachments=[]
        selectedItems=[];loading=false;draft=""
    }
}

private struct PixelFeedbackIntro:View{
    @Environment(\.dismiss) private var dismiss
    @Environment(\.pixelAccent) private var accent
    let onContinue:()->Void
    var body:some View{
        ZStack(alignment:.topTrailing){
            VStack(spacing:0){
                ViewThatFits(in:.vertical){
                    explanation(compact:false).fixedSize(horizontal:false,vertical:true)
                    explanation(compact:true).fixedSize(horizontal:false,vertical:true)
                    ScrollView{explanation(compact:true)}.scrollIndicators(.hidden)
                }.frame(maxHeight:.infinity,alignment:.top).padding(.top,22)
                AccountPrimaryButton(title:"Continuar",action:onContinue)
                    .padding(.horizontal,16).padding(.top,10).padding(.bottom,8)
            }
            PixelRoundButton(icon:"xmark",label:"Fechar"){dismiss()}
                .padding(.horizontal,16).padding(.top,16)
        }.background(accountSheetBackground)
            .presentationDetents([.height(560),.large]).pixelBottomSheetLayout([.height(560),.large], grabber: false).presentationCornerRadius(38).presentationDragIndicator(.hidden)
    }
    private func explanation(compact:Bool)->some View{
        VStack(spacing:compact ? 12:24){
            FeedbackArtwork().frame(width:96,height:74)
            Text("Envie seu feedback para ajudar a resolver problemas técnicos.").font(.system(.title,design:.default).weight(.bold))
                .multilineTextAlignment(.center).fixedSize(horizontal:false,vertical:true)
            VStack(spacing:compact ? 16:26){
                row("exclamationmark.bubble","Relate problemas como app travando, falhas ou recursos com erros.")
                row("photo","Inclua detalhes e capturas de tela para nos ajudar a entender seu feedback.")
            }.padding(.horizontal,22)
            Text("Para outros problemas, como spam ou golpes, consulte a Central de Ajuda.")
                .font(.system(size:13.5)).foregroundStyle(pixelMuted).multilineTextAlignment(.center)
                .fixedSize(horizontal:false,vertical:true)
        }.padding(.horizontal,20).padding(.vertical,8)
    }
    private func row(_ icon:String,_ text:String)->some View{
        HStack(spacing:24){
            Image(systemName:icon).font(.system(size:20)).frame(width:25).accessibilityHidden(true)
            Text(text).font(.system(size:17)).fixedSize(horizontal:false,vertical:true)
            Spacer(minLength:0)
        }
    }
}
private struct FeedbackArtwork:View{
    var body:some View{
        ZStack{
            RoundedRectangle(cornerRadius:7).fill(Color(red:0.39,green:0.80,blue:0.45))
                .overlay{RoundedRectangle(cornerRadius:5).strokeBorder(pixelSurface(0.12),lineWidth:1.5).padding(5)}
                .frame(width:45,height:74).offset(x:-21)
            RoundedRectangle(cornerRadius:7).fill(Color(red:0.90,green:0.99,blue:0.83))
                .overlay{RoundedRectangle(cornerRadius:7).strokeBorder(pixelSurface(0.12),lineWidth:1.5)}
                .frame(width:53,height:52).offset(x:6,y:11)
            VStack(spacing:11){ForEach(0..<3,id:\.self){_ in Capsule().fill(pixelSurface(0.16)).frame(width:32,height:1.5)}}
                .offset(x:6,y:10)
            Image(systemName:"pencil.tip").font(.system(size:38,weight:.bold))
                .foregroundStyle(Color(red:0.39,green:0.80,blue:0.45))
                .rotationEffect(.degrees(45)).offset(x:34,y:9)
        }.accessibilityHidden(true)
    }
}

// Redaction is applied to a flattened copy. Original Photos are untouched.
// Video previews can be removed; no video-redaction capability is implied.
private struct PixelFeedbackAttachmentEditor:View{
    @Environment(\.dismiss) private var dismiss
    let item:PixelFeedbackAttachment
    let onSave:(Data)->Void
    let onRemove:()->Void
    @State private var strokes:[[CGPoint]]=[]
    @State private var current:[CGPoint]=[]
    @State private var player:AVPlayer?
    var body:some View{
        VStack(spacing:12){
            AccountHeader(title:item.isMovie ? "Revisar gravação":"Editar captura",left:.close,action:{dismiss()}){
                if !item.isMovie{AccountCircleButton(icon:.check,label:"Concluir"){save()}}
            }.padding(.top,14)
            if let url=item.movie{
                if let player{VideoPlayer(player:player).frame(maxHeight:.infinity)}
                else{ProgressView().frame(maxHeight:.infinity)}
                Text("Revise a gravação ou remova-a se contiver informações sensíveis.").font(.footnote).foregroundStyle(pixelMuted)
            }else if let data=item.image,let image=UIImage(data:data){
                GeometryReader{geo in
                    let scale=min(geo.size.width/max(1,image.size.width),geo.size.height/max(1,image.size.height))
                    let size=CGSize(width:image.size.width*scale,height:image.size.height*scale)
                    ZStack{
                        Image(uiImage:image).resizable().frame(width:size.width,height:size.height)
                        Canvas{ctx,bounds in
                            for stroke in strokes+[current]{
                                guard let first=stroke.first else{continue}
                                var path=Path();path.move(to:CGPoint(x:first.x*bounds.width,y:first.y*bounds.height))
                                for point in stroke.dropFirst(){path.addLine(to:CGPoint(x:point.x*bounds.width,y:point.y*bounds.height))}
                                ctx.stroke(path,with:.color(.black),style:StrokeStyle(lineWidth:max(12,bounds.width*0.045),lineCap:.round,lineJoin:.round))
                            }
                        }.contentShape(Rectangle()).gesture(DragGesture(minimumDistance:0,coordinateSpace:.local).onChanged{v in
                            current.append(CGPoint(x:min(1,max(0,v.location.x/max(1,size.width))),y:min(1,max(0,v.location.y/max(1,size.height)))))
                        }.onEnded{_ in if current.count==1{current.append(current[0])};strokes.append(current);current=[]})
                    }.frame(width:size.width,height:size.height).clipped()
                        .frame(maxWidth:.infinity,maxHeight:.infinity)
                }
                Text("Desenhe sobre as informações sensíveis para ocultá-las.").font(.footnote).foregroundStyle(pixelMuted)
                Button("Desfazer"){if !strokes.isEmpty{strokes.removeLast()}}.disabled(strokes.isEmpty)
            }
            Button("Remover anexo",role:.destructive,action:onRemove).padding(.bottom,14)
        }.padding(.horizontal,16).background(accountSheetBackground)
            .presentationDetents([.large]).presentationCornerRadius(38)
            .task{if let url=item.movie{player=AVPlayer(url:url)}}
            .onDisappear{player?.pause();player=nil}
    }
    private func save(){
        guard let data=item.image,let image=UIImage(data:data) else{return}
        let format=UIGraphicsImageRendererFormat()
        format.scale=1;format.opaque=true
        let renderer=UIGraphicsImageRenderer(size:image.size,format:format)
        let flat=renderer.image{r in
            image.draw(in:CGRect(origin:.zero,size:image.size))
            let ctx=r.cgContext
            ctx.setStrokeColor(UIColor.black.cgColor);ctx.setLineWidth(max(12,image.size.width*0.045));ctx.setLineCap(.round);ctx.setLineJoin(.round)
            for stroke in strokes{
                guard let first=stroke.first else{continue}
                ctx.beginPath();ctx.move(to:CGPoint(x:first.x*image.size.width,y:first.y*image.size.height))
                for point in stroke.dropFirst(){ctx.addLine(to:CGPoint(x:point.x*image.size.width,y:point.y*image.size.height))}
                ctx.strokePath()
            }
        }
        if let output=flat.jpegData(compressionQuality:0.92){onSave(output)}
    }
}
