import SwiftUI
import UIKit
#if canImport(Translation)
import Translation
#endif

struct PixelMessageBoundsKey:PreferenceKey {
    static var defaultValue:[UUID:Anchor<CGRect>]=[:]
    static func reduce(value:inout [UUID:Anchor<CGRect>],nextValue:()->[UUID:Anchor<CGRect>]) {
        value.merge(nextValue(),uniquingKeysWith:{_,new in new})
    }
}
struct PixelMessageMenuState:Equatable {
    var message:Message
    var tail:Bool
    var width:CGFloat
}

// Layout follows the pressed bubble: reactions above, message highlighted,
// actions below. Clamp the entire composition inside the visible viewport.
struct PixelMessageMenuOverlay<Bubble:View,Actions:View,Reactions:View>:View {
    let rect:CGRect
    let mine:Bool
    var preferredMenuHeight:CGFloat=280
    let dismiss:()->Void
    @ViewBuilder var bubble:()->Bubble
    @ViewBuilder var actions:()->Actions
    @ViewBuilder var reactions:()->Reactions
    var body:some View {
        GeometryReader { geo in
            let width=geo.size.width
            let height=geo.size.height
            let inset:CGFloat=16
            let reactionH:CGFloat=56
            let menuW=min(250,max(160,width-2*inset))
            let reactionW=min(342,max(160,width-2*inset))
            let maxMenuH=max(80,min(preferredMenuHeight,height-reactionH-100))
            let previewH=max(36,min(rect.height,height-reactionH-maxMenuH-40))
            let lower=height-previewH-maxMenuH-18
            let bubbleY=max(reactionH+12,min(rect.minY,lower))
            let scale=min(1,previewH/max(1,rect.height))
            let shownWidth=rect.width*scale
            let bubbleX=mine ? min(width-shownWidth/2,rect.maxX-shownWidth/2):max(shownWidth/2,rect.minX+shownWidth/2)
            let menuX=mine ? min(width-inset-menuW/2,max(inset+menuW/2,rect.maxX-menuW/2)):min(width-inset-menuW/2,max(inset+menuW/2,rect.minX+menuW/2))
            let barX=mine ? width-inset-reactionW/2:inset+reactionW/2
            ZStack {
                // The host chat owns the single backdrop. This menu and the
                // emoji panel share it so moving between them never flashes.
                reactions().frame(width:reactionW,height:reactionH)
                    .pixelGlass(Capsule(),interactive:true)
                    .position(x:barX,y:bubbleY-8-reactionH/2)
                bubble().frame(width:rect.width,height:rect.height,alignment:.top)
                    .scaleEffect(scale)
                    .frame(width:shownWidth,height:previewH)
                    .allowsHitTesting(false).accessibilityHidden(true)
                    .position(x:bubbleX,y:bubbleY+previewH/2)
                ScrollView {
                    actions().padding(.vertical,10)
                }.scrollBounceBehavior(.basedOnSize).scrollIndicators(.hidden)
                    .frame(width:menuW,height:maxMenuH)
                    .background(.ultraThinMaterial,in:RoundedRectangle(cornerRadius:29,style:.continuous))
                    .overlay { RoundedRectangle(cornerRadius:29,style:.continuous).strokeBorder(pixelInk.opacity(0.17),lineWidth:0.7).allowsHitTesting(false) }
                    .shadow(color:.black.opacity(0.17),radius:13,y:6)
                    .position(x:menuX,y:bubbleY+previewH+12+maxMenuH/2)
            }
            .accessibilityElement(children:.contain)
            .accessibilityAction(.escape) { dismiss() }
        }
    }
}
struct PixelMessageMenuLabel:View {
    let title:String
    let icon:String
    var destructive=false
    var body:some View {
        HStack(spacing:14) {
            if icon=="pixel.ai" {
                Canvas { ctx,sz in
                    let center=CGPoint(x:sz.width/2,y:sz.height/2)
                    for i in 0..<8 {
                        let angle=Double(i)*Double.pi/4
                        var g=ctx
                        g.translateBy(x:center.x,y:center.y)
                        g.rotate(by:.radians(angle))
                        g.stroke(Path(roundedRect:CGRect(x:-2,y:-9,width:4,height:6),cornerRadius:2),with:.color(pixelInk),lineWidth:1.3)
                    }
                }.frame(width:22,height:22)
            } else if icon=="sticker" {
                ChatStickerGlyph().stroke(pixelInk,lineWidth:1.5).frame(width:21,height:21).frame(width:25,height:25)
            } else {
                Image(systemName:icon).font(.system(size:20,weight:.regular))
                    .frame(width:25,height:25)
            }
            Text(title).font(.system(size:17)).lineLimit(2)
            Spacer(minLength:0)
        }.foregroundStyle(destructive ? pixelAdaptiveColor(dark:0xFF616B,light:0xBD2636):pixelInk)
            .padding(.horizontal,23).frame(minHeight:40).contentShape(Rectangle())
    }
}

struct PixelChatMessageShare:Identifiable {
    let id=UUID()
    let items:[Any]
    let temporaryDirectory:URL?
    static func prepare(_ messages:[Message])->Self? {
        var items:[Any]=[]
        let directory=FileManager.default.temporaryDirectory.appendingPathComponent("PixelMessageShare-"+UUID().uuidString,isDirectory:true)
        var madeDirectory=false
        let expanded=messages.flatMap{message in
            message.isMediaAlbum ? (message.albumMedia ?? []).map{$0.message(parent:message)}:[message]
        }
        for message in expanded {
            if let video=message.videoMedia?.url { items.append(video) }
            else if let file=PixelSharedFile.media(message) {
                do {
                    if !madeDirectory { try FileManager.default.createDirectory(at:directory,withIntermediateDirectories:true);madeDirectory=true }
                    let url=directory.appendingPathComponent(file.name)
                    try file.data.write(to:url,options:[.atomic,.completeFileProtection])
                    items.append(url)
                } catch { continue }
            } else if !message.text.isEmpty { items.append(message.text) }
            else { items.append(chatMessageSnippet(message)) }
        }
        guard !items.isEmpty else { if madeDirectory{try? FileManager.default.removeItem(at:directory)};return nil }
        return .init(items:items,temporaryDirectory:madeDirectory ? directory:nil)
    }
}
struct PixelChatActivitySheet:UIViewControllerRepresentable {
    let payload:PixelChatMessageShare
    func makeUIViewController(context:Context)->UIActivityViewController {
        let controller=UIActivityViewController(activityItems:payload.items,applicationActivities:nil)
        controller.completionWithItemsHandler={_,_,_,_ in
            if let directory=payload.temporaryDirectory { try? FileManager.default.removeItem(at:directory) }
        }
        return controller
    }
    func updateUIViewController(_ uiViewController:UIActivityViewController,context:Context){}
}

// Full-screen route: the selected bubble keeps its exact chat rendering
// and wallpaper. Only confirmed local metadata is shown as such.
struct PixelMessageInfoScreen<Bubble:View>:View {
    @Environment(\.dismiss) private var dismiss
    let message:Message
    let wallpaperChoice:Int
    let wallpaperPhoto:Data
    let wallpaperBrightness:Double
    let wallpaperPattern:Bool
    @ViewBuilder var bubble:(CGFloat)->Bubble
    var body:some View {
        GeometryReader { geo in
            let top=geo.safeAreaInsets.top
            let fullHeight=geo.size.height+top+geo.safeAreaInsets.bottom
            ScrollView {
                VStack(spacing:0) {
                    VStack(spacing:0) {
                        Color.clear.frame(height:top)
                        AccountHeader(title:"Dados da mensagem",action:{dismiss()}){EmptyView()}
                        Text(chatDayTitle(message.date))
                            .font(.system(size:13,weight:.semibold))
                            .padding(.horizontal,20).padding(.vertical,3)
                            .background(pixelSurface(0.09),in:RoundedRectangle(cornerRadius:8))
                            .padding(.top,34).padding(.bottom,13)
                        HStack(spacing:0) {
                            if message.mine { Spacer(minLength:0) }
                            bubble(min(292,max(150,geo.size.width*0.82))).allowsHitTesting(false)
                            if !message.mine { Spacer(minLength:0) }
                        }.padding(.horizontal,10).padding(.bottom,12)
                    }.frame(maxWidth:.infinity)
                        .background(alignment:.top) {
                            PixelWallpaper(choice:wallpaperChoice,imageData:wallpaperPhoto,brightness:wallpaperBrightness,pattern:wallpaperPattern)
                                .frame(width:geo.size.width,height:fullHeight,alignment:.top)
                        }.clipped()
                    AccountCard {
                        if message.kind=="voice" {
                            receiptRow("Reproduzida",color:Color(red:0.25,green:0.65,blue:1),microphone:true)
                            AccountDivider(leading:0)
                        }
                        receiptRow(["voice","photo","image","gif","video","sticker"].contains(message.kind ?? "") ? "Vista":"Lida",color:Color(red:0.25,green:0.65,blue:1))
                        AccountDivider(leading:0)
                        receiptRow("Entregue",color:pixelMuted)
                    }.padding(.horizontal,16).padding(.top,20)
                    AccountNote(text:"Registro local: "+message.date.formatted(date:.abbreviated,time:.shortened)+". Sem confirmação de entrega ou leitura remota.",centered:true)
                        .padding(.top,5).padding(.horizontal,16)
                    Color.clear.frame(height:32)
                }
            }.scrollIndicators(.hidden).ignoresSafeArea(.container,edges:.top)
        }.background(pixelBackground.ignoresSafeArea())
            .toolbar(.hidden,for:.navigationBar).toolbar(.hidden,for:.tabBar)
    }
    private func receiptRow(_ label:String,color:Color,microphone:Bool=false)->some View {
        HStack(spacing:15) {
            if microphone {Image(systemName:"mic.fill").font(.system(size:19)).foregroundStyle(color).frame(width:21,height:21)}
            else {PixelDoubleCheck().stroke(color,style:StrokeStyle(lineWidth:1.7,lineCap:.round,lineJoin:.round)).frame(width:21,height:16)}
            Text(label).font(.system(size:17))
            Spacer()
            HStack(spacing:4) {
                ForEach(0..<3,id:\.self){_ in Circle().strokeBorder(pixelInk.opacity(0.85),lineWidth:0.8).frame(width:6,height:6)}
            }.accessibilityLabel("Sem confirmação")
        }.padding(.horizontal,20).frame(minHeight:51)
    }
}
struct PixelMessageQuestionSheet:View {
    @Environment(\.dismiss) private var dismiss
    let message:Message
    @State private var question=""
    @State private var copied=false
    var body:some View {
        VStack(spacing:18) {
            AccountHeader(title:"Perguntar à IA do Pixel",left:.close,action:{dismiss()}){EmptyView()}
            AccountCard(sheet:true){AccountNote(text:chatMessageSnippet(message)).padding(8)}.padding(.horizontal,16)
            TextField("Escreva sua pergunta",text:$question,axis:.vertical)
                .lineLimit(2...5).padding(14).background(accountSheetCard,in:RoundedRectangle(cornerRadius:16)).padding(.horizontal,16)
            AccountNote(text:"Prévia local. Ainda não há IA conectada; você pode preparar e copiar a pergunta sem enviar a conversa.",centered:true)
            AccountPrimaryButton(title:copied ? "Pergunta copiada":"Copiar pergunta"){
                UIPasteboard.general.string="Mensagem: "+chatMessageSnippet(message)+"\nPergunta: "+question
                copied=true
            }.disabled(question.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty).padding(.horizontal,16)
            Spacer()
        }.padding(.top,16).background(accountSheetBackground).presentationCornerRadius(38)
    }
}
struct PixelMessageTranslation:ViewModifier {
    @Binding var presented:Bool
    let text:String
    @ViewBuilder func body(content:Content)->some View {
        #if canImport(Translation)
        if #available(iOS 17.4,*) {
            content.translationPresentation(isPresented:$presented,text:text)
        } else {
            content.alert("Tradução indisponível",isPresented:$presented){Button("OK",role:.cancel){}}message:{Text("Atualize o iOS para usar a tradução do sistema.")}
        }
        #else
        content.alert("Tradução indisponível",isPresented:$presented){Button("OK",role:.cancel){}}
        #endif
    }
}

/// Bottom-aligned confirmation panel composed inside the chat instead of
/// the floating system sheet. The surface reaches the screen and home inset.
struct PixelMessageDeleteSheet:View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @GestureState private var dragOffset:CGFloat=0
    var count:Int
    var allowEveryone:Bool
    let onDismiss:()->Void
    let onDelete:(Bool)->Void
    var body:some View {
        ZStack(alignment:.bottom){
            Color.black.opacity(0.58)
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture(perform:onDismiss)
                .accessibilityHidden(true)
            VStack(spacing:12) {
                Text(count==1 ? "Deseja apagar a mensagem?":"Deseja apagar as mensagens?")
                    .font(.headline)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal:false,vertical:true)
                    .frame(maxWidth:.infinity,minHeight:44)
                    .padding(.horizontal,20)
                    .accessibilityAddTraits(.isHeader)
                    .contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance:8)
                        .updating($dragOffset){value,state,_ in
                            state=max(0,value.translation.height)
                        }
                        .onEnded{value in
                            if value.translation.height>60 || value.predictedEndTranslation.height>110{onDismiss()}
                        })
                AccountCard(sheet:true) {
                    if allowEveryone {
                        Button{onDelete(true)}label:{AccountRow(title:"Apagar para todos",arrow:false,color:Color(red:1,green:0.35,blue:0.40))}
                            .buttonStyle(.plain)
                        AccountDivider()
                    }
                    Button{onDelete(false)}label:{AccountRow(title:"Apagar para mim",arrow:false,color:Color(red:1,green:0.35,blue:0.40))}
                        .buttonStyle(.plain)
                }.padding(.horizontal,16)
                if allowEveryone {
                    AccountNote(text:"A opção para todos é uma simulação local.",centered:true)
                }
            }
            .padding(.top,14)
            .padding(.bottom,16)
            .frame(maxWidth:.infinity)
            .background{
                UnevenRoundedRectangle(topLeadingRadius:32,topTrailingRadius:32)
                    .fill(accountSheetBackground)
                    .ignoresSafeArea(.container,edges:[.horizontal,.bottom])
            }
            .contentShape(Rectangle())
            .offset(y:reduceMotion ? 0:dragOffset)
            .accessibilityAction(.escape){onDismiss()}
        }
        .frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.bottom)
    }
}
