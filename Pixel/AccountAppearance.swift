import SwiftUI
import PhotosUI
import UIKit

func appearanceColor(_ hex:Int)->Color{Color(red:Double((hex>>16)&255)/255,green:Double((hex>>8)&255)/255,blue:Double(hex&255)/255)}
let bubblePalette=[0x326b48,0x244b39,0x403693,0x2b2956,0x65347d,0x442456,0x783c27,0x492c23,0x24534e,0x183e42,0x204784,0x152d53,0x20476c,0x153248,0x40523c,0x293228,0x751a36,0x4d1524,0x4b4b4b,0x333333,0x08539b,0x092f57,0x424546,0x313131,0x245675,0x153247,0x593e2d,0x33261d,0x7a6850,0x41392c,0x306b60,0x20463d,0xae9d35,0x5c511c,0x617b30,0x354521,0xac325a,0x562437,0xa3223c,0x571b2c,0x942b17,0x54180c,0xa18337,0x554423]
let wallpaperPalette=[0x2b747b,0x537867,0x387259,0x2d6c69,0x12696e,0x267785,0x2c704e,0x337a36,0x667b32,0x7a7c35,0x686543,0x847013,0x303344,0x56375e,0x743b4e,0x754c3d,0x222626]
private let appPalette=[0x1FC25C,0xb8b8b8,0x3b89ee,0xc88be0,0xe95c8b,0x3474ed,0x438add,0xa191f5,0x99c94f,0x60c89d,0x469c94,0x8ba289,0xf9e74f,0xbba887,0xb98a6b,0xb95168,0xf5ca74,0xd97559,0xdd454c,0xe76146]
let pixelSpecialWallpaperIDs=[40,41,42]
struct PixelWallpaper:View{
    var choice:Int
    var imageData:Data=Data()
    var brightness:Double=0.15
    var pattern:Bool=false
    var parallax:Bool=false
    var animateLive:Bool=false
    var body:some View{GeometryReader{g in ZStack{
        if choice == -1,let image=UIImage(data:imageData){
            wallpaperImage(image,size:g.size)
        }
        else if choice==0{
            if let image=UIImage(named:"DesertWallpaper"){wallpaperImage(image,size:g.size)}
            else{Image("DesertWallpaper").resizable().scaledToFill().frame(width:g.size.width,height:g.size.height).clipped()}
        }
        else if choice == 1,let image=UIImage(named:"OceanGlassWallpaper"){
            wallpaperImage(image,size:g.size)
        }
        else if choice == 2,let image=UIImage(named:"SilverNightWallpaper"){
            wallpaperImage(image,size:g.size)
        }
        else if choice == 3,let image=UIImage(named:"EmeraldForestWallpaper"){
            wallpaperImage(image,size:g.size)
        }
        else if choice == 4,let image=UIImage(named:"AmethystWallpaper"){
            wallpaperImage(image,size:g.size)
        }
        else if choice == 5,let image=UIImage(named:"CopperTideWallpaper"){
            wallpaperImage(image,size:g.size)
        }
        else if choice == 6,let image=UIImage(named:"BlueAbyssWallpaper"){
            wallpaperImage(image,size:g.size)
        }
        else if choice == 7,let image=UIImage(named:"RainCityWallpaper"){
            wallpaperImage(image,size:g.size)
        }
        else if choice == 8,let image=UIImage(named:"GoldenValleyWallpaper"){
            wallpaperImage(image,size:g.size)
        }
        else if let live=PixelLiveWallpaperCatalog.entry(for:choice){
            PixelLiveWallpaperSurface(entry:live,animate:animateLive).frame(width:g.size.width,height:g.size.height)
        }
        else if choice == 20,let image=UIImage(named:"GraphiteWallpaper"){
            wallpaperImage(image,size:g.size)
        }
        else if choice == 21,let image=UIImage(named:"LinenWallpaper"){
            wallpaperImage(image,size:g.size)
        }
        else if choice == 22,let image=UIImage(named:"BrumaWallpaper"){
            wallpaperImage(image,size:g.size)
        }
        else if choice == 23,let image=UIImage(named:"RoseClayWallpaper"){
            wallpaperImage(image,size:g.size)
        }
        else if choice == 30,let image=UIImage(named:"ThriedDoodleWallpaper"){
            wallpaperImage(image,size:g.size)
        }
        else if choice == 31,let image=UIImage(named:"ConfetePastelWallpaper"){
            wallpaperImage(image,size:g.size)
        }
        else if choice == 32,let image=UIImage(named:"CosmosDoodleWallpaper"){
            wallpaperImage(image,size:g.size)
        }
        else if choice == 33,let image=UIImage(named:"JardimDoodleWallpaper"){
            wallpaperImage(image,size:g.size)
        }
        else if choice == 40,let image=UIImage(named:"HorizonteEspecialWallpaper"){
            wallpaperImage(image,size:g.size)
        }
        else if choice == 41,let image=UIImage(named:"OrbitaEspecialWallpaper"){
            wallpaperImage(image,size:g.size)
        }
        else if choice == 42,let image=UIImage(named:"PetalaEspecialWallpaper"){
            wallpaperImage(image,size:g.size)
        }
        else if choice>=PixelTheme.wallpaperColorBase && choice<=PixelTheme.wallpaperColorBase+0xffffff{appearanceColor(choice-PixelTheme.wallpaperColorBase)}
        else if choice>=100{appearanceColor(wallpaperPalette[(choice-100)%wallpaperPalette.count])}
        else if choice>=20{Color(white:0.055)}
        else{let colors:[Color]=[appearanceColor([0x294b9f,0x151b30,0x0a3946,0x745482,0x944c42,0x2b5e63,0x174365,0x665a47][(max(1,choice)-1)%8]),appearanceColor([0x929876,0x050507,0x141025,0x9c818b,0x26170f,0x071d2b,0x92a7ad,0x333a25][(max(1,choice)-1)%8])];LinearGradient(colors:colors,startPoint:.topLeading,endPoint:.bottomTrailing)}
        if pattern || choice>=30 && choice<100 && !(30..<34).contains(choice) && !pixelSpecialWallpaperIDs.contains(choice){Canvas{context,size in for y in stride(from:0.0,to:size.height,by:33){for x in stride(from:0.0,to:size.width,by:33){let p=Path(roundedRect:CGRect(x:x+5,y:y+8,width:15,height:10),cornerRadius:4);context.stroke(p,with:.color(.white.opacity(0.11)),lineWidth:1);context.stroke(Path(ellipseIn:CGRect(x:x+20,y:y+20,width:5,height:5)),with:.color(.white.opacity(0.11)),lineWidth:1)}}}}
        Color.black.opacity(brightness)
    }.clipped()}}
    @ViewBuilder private func wallpaperImage(_ image:UIImage,size:CGSize)->some View{
        if parallax{
            PixelWallpaperParallaxImage(image:image)
                .frame(width:size.width,height:size.height).clipped().allowsHitTesting(false)
        }else{
            Image(uiImage:image).resizable().scaledToFill().frame(width:size.width,height:size.height).clipped()
        }
    }
}
/// Real chat text layout, timestamp and tail shared by wallpaper and theme previews.
struct PixelThemePreviewBubble:View{
    let text:String
    let mine:Bool
    let fill:Color
    let ink:Color
    let metadata:Color
    let fontSize:CGFloat
    let fontDesign:String
    let radius:CGFloat
    let time:Date
    var maxContent:CGFloat=255
    var body:some View{
        ChatPeekTextLayout(text:text,font:fontSize,maxContent:maxContent,gap:10,fillsProposal:true,design:fontDesign){
            Text(text).font(.system(size:fontSize,design:PixelTheme.fontDesign(fontDesign))).lineSpacing(1.5).fixedSize(horizontal:false,vertical:true)
            HStack(spacing:3){
                Text(time,style:.time).font(.system(size:12))
                if mine{
                    PixelDoubleCheck().stroke(Color.blue,style:StrokeStyle(lineWidth:1.25,lineCap:.round,lineJoin:.round))
                        .frame(width:15,height:10)
                }
            }.foregroundStyle(metadata).fixedSize(horizontal:true,vertical:false)
        }
        .foregroundStyle(ink)
        .padding(.horizontal,12).padding(.vertical,8)
        .padding(mine ? .trailing:.leading,6)
        .background(fill,in:ChatBubbleShape(mine:mine,tail:true,cornerRadius:radius))
        .frame(maxWidth:.infinity,alignment:mine ? .trailing:.leading)
        .accessibilityLabel("Mensagem de exemplo. "+text)
    }
}

// Reuse the selector artwork at any scale. A stale stored index falls
// back safely to the default rather than indexing outside the app palette.
private struct PixelAppIconPreview:View{
    let index:Int
    let size:CGFloat
    static func safeIndex(_ index:Int)->Int{
        (0..<15).contains(index) ? index:0
    }
    var body:some View{
        RoundedRectangle(cornerRadius:size*18/80)
            .fill(appearanceColor(appPalette[Self.safeIndex(index)]))
            .frame(width:size,height:size)
            .overlay{
                Text("P").font(.system(size:size*48/80,weight:.black))
                    .foregroundStyle(.white)
            }
            .accessibilityHidden(true)
    }
}

struct AccountAppearanceView:View{
    @AppStorage("pixel.theme.wallpaper") private var wallpaper=0
    @AppStorage("pixel.theme.appColor") private var appColor=0x1FC25C
    @AppStorage("pixel.theme.icon") private var appIcon=0
    var body:some View{AccountPage("Aparência",keepTab:true,right:{EmptyView()}){
        NavigationLink{AccountChatThemeView()}label:{AccountCard{HStack{Text("Tema padrão das conversas").font(.system(size:17));Spacer();PixelWallpaper(choice:wallpaper).frame(width:21,height:26).clipShape(RoundedRectangle(cornerRadius:4));AccountGlyph(icon:.chevron,color:pixelMuted,size:17)}.padding(.horizontal,20).frame(height:51)}}.buttonStyle(.plain).padding(.top,35)
        NavigationLink{AccountAnimationsView()}label:{AccountCard{AccountRow(title:"Animações")}}.buttonStyle(.plain).padding(.top,35);AccountNote(text:"Defina se os elementos da conversa serão animados automaticamente")
        AccountSectionLabel(title:"Personalização").padding(.top,12);AccountCard{NavigationLink{PixelThemeCenter()}label:{AccountRow(title:"Temas",value:"Explorar e criar")}.buttonStyle(.plain);AccountDivider();NavigationLink{AccountAppAppearance(icons:true)}label:{
            HStack{
                Text("Ícone do app").font(.system(size:17))
                Spacer()
                PixelAppIconPreview(index:appIcon,size:24)
                AccountGlyph(icon:.chevron,color:pixelMuted,size:17)
            }.padding(.horizontal,20).frame(height:51).contentShape(Rectangle())
                .accessibilityElement(children:.combine)
                .accessibilityValue("Ícone \(PixelAppIconPreview.safeIndex(appIcon)+1) selecionado")
        }.buttonStyle(.plain);AccountDivider();NavigationLink{AccountAppAppearance(icons:false)}label:{HStack{Text("Tema do app").font(.system(size:17));Spacer();Circle().fill(appearanceColor(appColor)).frame(width:24,height:24);AccountGlyph(icon:.chevron,color:pixelMuted,size:17)}.padding(.horizontal,20).frame(height:51)}.buttonStyle(.plain)};AccountNote(text:"Personalize a aparência do aplicativo.")
    }}
}
struct AccountAnimationsView:View{
    @AppStorage("pixel.anim.messages") private var messages=true
    @AppStorage("pixel.anim.emoji") private var emoji=true
    @AppStorage("pixel.anim.stickers") private var stickers=true
    @AppStorage("pixel.anim.gifs") private var gifs=true
    var body:some View{AccountPage("Animações",keepTab:true,right:{EmptyView()}){AccountCard{AccountToggle(title:"Mensagens",value:$messages);AccountDivider();AccountToggle(title:"Emoji",value:$emoji);AccountDivider();AccountToggle(title:"Figurinhas",value:$stickers);AccountDivider();AccountToggle(title:"GIFs",value:$gifs)}.padding(.top,35);AccountNote(text:"Quando ativada, a preferência permite animações automáticas. Figurinhas e GIFs ainda não estão conectados.")}}
}
struct AccountAppAppearance: View {
    @State private var morphMenu = false
    var icons: Bool
    @AppStorage("pixel.theme.appColor") private var color = pixelDefaultAccent
    @AppStorage("pixel.theme.icon") private var icon = 0
    @AppStorage(PixelAppAppearanceMode.storageKey) private var appearance = PixelAppAppearanceMode.dark.rawValue
    @Environment(\.pixelAccent) private var accent
    private var mode: PixelAppAppearanceMode { PixelAppAppearanceMode(rawValue:appearance) ?? .dark }

    var body: some View {
        AccountPage(icons ? "Ícone do app" : "Tema do app",right:{PixelMorphMenuPlaceholder()}) {
            if !icons {
                AccountSectionLabel(title:"Aparência").padding(.top,24)
                AccountCard {
                    HStack(spacing:6) {
                        ForEach(PixelAppAppearanceMode.allCases) { option in
                            Button { appearance=option.rawValue } label: {
                                VStack(spacing:7) {
                                    Image(systemName:option.symbol)
                                        .font(.system(size:23,weight:.medium))
                                    Text(option.title).font(.subheadline.weight(.medium))
                                        .lineLimit(1).minimumScaleFactor(0.8)
                                    Image(systemName:mode==option ? "checkmark.circle.fill" : "circle")
                                        .font(.system(size:17,weight:.medium))
                                        .foregroundStyle(mode==option ? accent:pixelMuted)
                                }
                                .foregroundStyle(pixelInk)
                                .frame(maxWidth:.infinity,minHeight:88)
                                .contentShape(Rectangle())
                                .background(mode==option ? accent.opacity(0.10):Color.clear,in:RoundedRectangle(cornerRadius:16))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(option.title)
                            .accessibilityHint(option == .system ? "Acompanha a aparência do iPhone" : "")
                            .accessibilityAddTraits(mode==option ? .isSelected:[])
                        }
                    }.padding(7)
                }
                AccountSectionLabel(title:"Cor de destaque").padding(.top,26)
            }
            // Both kinds of choices reserve the selected footprint on
            // every row so changing selection cannot resize the grid.
            // Icon choices match the rounded-square silhouette; color
            // choices remain circular.
            LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:15),count:icons ? 3:4),spacing:icons ? 20:12) {
                ForEach(0..<(icons ? 15:appPalette.count),id:\.self) { i in
                    Button {
                        if icons { icon=i } else { color=appPalette[i] }
                    } label: {
                        ZStack {
                            if icons {
                                PixelAppIconPreview(index:i,size:80)
                            } else {
                                Circle().fill(appearanceColor(appPalette[i])).frame(width:56,height:56)
                            }
                            if icons ? icon==i : color==appPalette[i] {
                                if icons{
                                    RoundedRectangle(cornerRadius:21).strokeBorder(pixelInk,lineWidth:2)
                                        .frame(width:86,height:86)
                                }else{
                                    Circle().strokeBorder(pixelInk,lineWidth:2).frame(width:64,height:64)
                                }
                                AccountGlyph(icon:.check,color:.black,size:14).frame(width:20,height:20).background(.white,in:Circle())
                            }
                        }.frame(width:icons ? 86:64,height:icons ? 86:64)
                            .frame(minWidth:44,minHeight:44)
                            .contentShape(Rectangle())
                    }.buttonStyle(.plain)
                    .accessibilityLabel(icons ? "Ícone \(i+1)" : "Cor \(i+1)")
                    .accessibilityAddTraits((icons ? icon==i:color==appPalette[i]) ? .isSelected:[])
                }
            }.padding(.horizontal,16).padding(.vertical,icons ? 15:10)
            Spacer(minLength:icons ? 40:18)
            AccountNote(text:icons ? "Prévia do ícone do Pixel. A alteração do ícone do sistema ainda não está disponível." : "A aparência Sistema acompanha o iPhone. A cor de destaque é independente do modo escolhido. As preferências são salvas neste dispositivo.",centered:true)
        }.pixelAccountResetMenu(expanded:$morphMenu){PixelMorphMenuRow(title:"Redefinir"){
                morphMenu=false
                if icons { icon=0 } else { color=pixelDefaultAccent;appearance=PixelAppAppearanceMode.dark.rawValue }
            }
        }
    }
}
struct AccountChatThemeView:View{
    @State private var morphMenu=false
    @AppStorage("pixel.theme.wallpaper") private var wallpaper=0
    @AppStorage("pixel.theme.bubble") private var bubble=0x783c27
    @AppStorage("pixel.theme.photo") private var imageData=Data()
    @AppStorage("pixel.theme.brightness") private var brightness=0.15
    @AppStorage("pixel.theme.pattern") private var pattern=false
    @AppStorage("pixel.theme.parallax") private var parallax=true
    @State private var preview:Int?
    var body:some View{AccountPage("Tema da conversa",keepTab:true,right:{PixelMorphMenuPlaceholder()}){HStack(spacing:35){NavigationLink{AccountBubblePalette(selection:$bubble)}label:{VStack{AccountGlyph(icon:.chat,color:appearanceColor(bubble),size:35).frame(width:57,height:46).pixelGlass(Capsule());Text("Balão de conversa").font(.system(size:12))}}.buttonStyle(.plain);NavigationLink{AccountWallpaperView()}label:{VStack{PixelWallpaper(choice:wallpaper,imageData:imageData).frame(width:24,height:29).clipShape(RoundedRectangle(cornerRadius:4)).frame(width:57,height:46).pixelGlass(Capsule());Text("Papel de parede").font(.system(size:12))}}.buttonStyle(.plain)}.frame(maxWidth:.infinity).padding(.vertical,20);ForEach([("Em destaque",[0,1,2,3,4]),("Natureza",[5,6,8,0]),("Urbano",[7]),("Live",PixelLiveWallpaperCatalog.ids),("Mínimo",[20,21,22,23]),("Doodle",[30,31,32,33]),("Edições especiais",pixelSpecialWallpaperIDs)],id:\.0){title,items in VStack(spacing:0){AccountSectionLabel(title:title);AccountCard{ScrollView(.horizontal){HStack(spacing:12){ForEach(items,id:\.self){i in Button{preview=i}label:{ThemeTile(choice:i,bubble:i==0 ? bubble:bubblePalette[i%bubblePalette.count],selected:wallpaper==i,showBubble:true)}.buttonStyle(.plain)}}.padding(16)}.scrollIndicators(.hidden)}}.padding(.top,26)}}.pixelAccountResetMenu(expanded:$morphMenu){PixelMorphMenuRow(title:"Redefinir tema"){morphMenu=false;wallpaper=0;bubble=0x783c27;imageData=Data();brightness=0.15;pattern=false;parallax=true}}.sheet(isPresented:Binding(get:{preview != nil},set:{if !$0{preview=nil}})){if let preview{ThemePreview(initial:preview,chooseBubble:true){w,b,br,p,motion in wallpaper=w;bubble=b;brightness=br;pattern=p;parallax=motion;if w != -1{imageData=Data()}}}}}
}
struct ThemeTile:View{
    var choice:Int;var bubble:Int;var selected:Bool;var showBubble:Bool
    var body:some View{ZStack{PixelWallpaper(choice:choice);if showBubble{VStack(spacing:8){RoundedRectangle(cornerRadius:12).fill(Color(white:0.15)).frame(width:40,height:21).offset(x:-10);RoundedRectangle(cornerRadius:12).fill(appearanceColor(bubble)).frame(width:40,height:21).offset(x:10);Spacer()}.padding(.top,35)};if selected{VStack{Spacer();AccountGlyph(icon:.check,color:.black,size:13).frame(width:20,height:20).background(.white,in:Circle()).padding(.bottom,18)}}}.frame(width:89,height:158).clipShape(RoundedRectangle(cornerRadius:16)).overlay{RoundedRectangle(cornerRadius:16).strokeBorder(selected ? .white:.white.opacity(0.08),lineWidth:selected ? 2:1)}}
}
struct AccountBubblePalette:View{
    @State private var morphMenu=false
    @Binding var selection:Int
    var body:some View{AccountPage("Balão de conversa",keepTab:true,right:{PixelMorphMenuPlaceholder()}){BubbleColorGrid(selection:$selection)}.pixelAccountResetMenu(expanded:$morphMenu,multiline:true){PixelMorphMenuRow(title:"Redefinir balão da conversa"){morphMenu=false;selection=0x783c27}}}
}
struct BubbleColorGrid:View{
    @Binding var selection:Int
    var body:some View{LazyVGrid(columns:Array(repeating:GridItem(.flexible()),count:4),spacing:20){ForEach(Array(bubblePalette.enumerated()),id:\.offset){i,c in Button{selection=c}label:{Circle().fill(appearanceColor(c)).frame(width:56,height:56).overlay{if selection==c{Circle().strokeBorder(.white,lineWidth:2).padding(-4);AccountGlyph(icon:.check,color:.black,size:13).frame(width:20,height:20).background(.white,in:Circle())}}.accessibilityLabel("Cor \(i+1)")}.buttonStyle(.plain)}}.padding(22)}
}
struct AccountWallpaperView:View{
    @State private var morphMenu=false
    @Environment(\.pixelAccent) private var pixelGreen
    
    @AppStorage("pixel.theme.wallpaper") private var wallpaper=0
    @AppStorage("pixel.theme.bubble") private var bubble=0x783c27
    @AppStorage("pixel.theme.photo") private var imageData=Data()
    @AppStorage("pixel.theme.brightness") private var brightness=0.15
    @AppStorage("pixel.theme.pattern") private var pattern=false
    @AppStorage("pixel.theme.parallax") private var parallax=true
    @State private var picked=false
    @State private var draftImage=Data()
    @State private var preview:Int?
    var body:some View{AccountPage("Papel de parede",keepTab:true,right:{PixelMorphMenuPlaceholder()}){
        HStack(spacing:55){Button{picked=true}label:{VStack{Image(systemName:"photo.on.rectangle").font(.system(size:26)).foregroundStyle(pixelGreen).frame(width:57,height:46).pixelGlass(Capsule());Text("Fotos").font(.system(size:13))}}.buttonStyle(.plain);NavigationLink{SolidWallpaperView()}label:{VStack{Circle().fill(LinearGradient(colors:[.cyan,.blue],startPoint:.topTrailing,endPoint:.bottomLeading)).frame(width:28,height:28).frame(width:57,height:46).pixelGlass(Capsule());Text("Cor").font(.system(size:13))}}.buttonStyle(.plain)}.frame(maxWidth:.infinity).padding(.vertical,20)
        AccountSectionLabel(title:"Em destaque").padding(.top,20);AccountCard{LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:12),count:3),spacing:12){ForEach(0..<6){i in Button{preview=i}label:{ThemeTile(choice:i,bubble:bubble,selected:wallpaper==i,showBubble:false)}.buttonStyle(.plain)}}.padding(16)}
        ForEach([("Live",PixelLiveWallpaperCatalog.ids),("Natureza",[5,0,6,8]),("Urbano",[7]),("Vibrante",[4,8,3]),("Degradê",[4,5,1])],id:\.0){title,items in VStack(spacing:0){AccountSectionLabel(title:title);AccountCard{ScrollView(.horizontal){HStack(spacing:12){ForEach(items,id:\.self){i in Button{preview=i}label:{ThemeTile(choice:i,bubble:bubble,selected:wallpaper==i,showBubble:false)}.buttonStyle(.plain)}}.padding(16)}.scrollIndicators(.hidden)}}.padding(.top,26)}
    }.pixelAccountResetMenu(expanded:$morphMenu,multiline:true){PixelMorphMenuRow(title:"Redefinir papel de parede"){morphMenu=false;wallpaper=0;imageData=Data();pattern=false;brightness=0.15;parallax=true}}.sheet(isPresented:$picked){GroupPhotoLibrary(title:"Fotos",preserveAspect:true){data in draftImage=data;picked=false;DispatchQueue.main.asyncAfter(deadline:.now()+0.4){preview = -1}}}.sheet(isPresented:Binding(get:{preview != nil},set:{if !$0{preview=nil}})){if let preview{ThemePreview(initial:preview,chooseBubble:false,photo:draftImage,onPhotoCommit:{draftImage=$0}){w,b,br,p,motion in wallpaper=w;bubble=b;brightness=br;pattern=p;parallax=motion;imageData=w == -1 ? draftImage:Data()}}}}
}
struct SolidWallpaperView:View{
    @AppStorage("pixel.theme.wallpaper") private var wallpaper=0
    @AppStorage("pixel.theme.bubble") private var bubble=0x783c27
    @AppStorage("pixel.theme.brightness") private var brightness=0.15
    @AppStorage("pixel.theme.pattern") private var pattern=false
    @AppStorage("pixel.theme.parallax") private var parallax=true
    @State private var preview:Int?
    var body:some View{AccountPage("Cor sólida",right:{EmptyView()}){LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:12),count:3),spacing:12){ForEach(wallpaperPalette.indices,id:\.self){i in Button{preview=100+i}label:{RoundedRectangle(cornerRadius:16).fill(appearanceColor(wallpaperPalette[i])).aspectRatio(0.56,contentMode:.fit)}.buttonStyle(.plain)}}.padding(20)}.sheet(isPresented:Binding(get:{preview != nil},set:{if !$0{preview=nil}})){if let preview{ThemePreview(initial:preview,chooseBubble:false){w,b,br,p,motion in wallpaper=w;bubble=b;brightness=br;pattern=p;parallax=motion}}}}
}
struct ThemePreview:View{
    @Environment(\.pixelAccent) private var pixelGreen
    
    @Environment(\.dismiss) private var dismiss
    let initial:Int;let chooseBubble:Bool;var photo:Data=Data()
    // Optional values allow per-conversation previews without reading or changing
    // the wrong default theme; the existing account-wide callers retain their defaults.
    var startingBubble:Int?=nil
    var startingBrightness:Double?=nil
    var startingPattern:Bool?=nil
    var startingParallax:Bool?=nil
    var scopeNote:String?=nil
    var onPhotoCommit:((Data)->Void)?=nil
    var onSave:(Int,Int,Double,Bool,Bool)->Void
    @AppStorage("pixel.theme.bubble") private var storedBubble=0x783c27
    @AppStorage("pixel.theme.brightness") private var storedBrightness=0.15
    @AppStorage("pixel.theme.pattern") private var storedPattern=false
    @AppStorage("pixel.theme.parallax") private var storedParallax=true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("pixel.theme.received") private var themeReceived = -1
    @AppStorage("pixel.theme.radius") private var themeRadius = 20.0
    @AppStorage("pixel.theme.fontSize") private var themeFontSize = 17.0
    @AppStorage("pixel.theme.fontDesign") private var themeFontDesign = "standard"
    @State private var choice=0
    @State private var color=0x783c27
    @State private var brightness=0.15
    @State private var pattern=false
    @State private var parallax=true
    @State private var colorPicker=false
    @State private var shade=false
    @State private var previewTime=Date()
    @State private var crop=PixelWallpaperCropTransform()
    @State private var photoViewport:CGSize = .zero
    @State private var sourcePhoto:UIImage?
    @State private var cropError=false
    @State private var initialized=false
    private var photoMode:Bool{initial == -1 && !photo.isEmpty}
    // Photos and original static image assets can tilt. Solid colors and
    // cinematic Live wallpapers use no tilt effect, and keep their own playback.
    private var supportsParallax:Bool{
        photoMode || (0..<9).contains(choice) || (20..<24).contains(choice) ||
            (30..<34).contains(choice) || pixelSpecialWallpaperIDs.contains(choice)
    }
    var body:some View{
        VStack(spacing:0){
            previewHeader
            if photoMode{
                previewCanvas
            }else{
                previewCanvas.gesture(DragGesture(minimumDistance:35).onEnded{v in
                    guard abs(v.translation.width)>abs(v.translation.height) else{return}
                    let direction=v.translation.width<0 ? 1:-1
                    if PixelLiveWallpaperCatalog.entry(for:choice) != nil{
                        choice=PixelLiveWallpaperCatalog.adjacent(choice,direction:direction)
                    }
                    else if choice>=100{choice=100+(choice-100+direction+wallpaperPalette.count)%wallpaperPalette.count}
                    else if (0..<9).contains(choice){choice=(choice+direction+9)%9}
                    else if (20..<24).contains(choice){choice=20+(choice-20+direction+4)%4}
                    else if (30..<34).contains(choice){choice=30+(choice-30+direction+4)%4}
                    else if let index=pixelSpecialWallpaperIDs.firstIndex(of:choice){let count=pixelSpecialWallpaperIDs.count;choice=pixelSpecialWallpaperIDs[(index+direction+count)%count]}
                    else{choice=(max(0,choice)+direction+8)%8}
                    if chooseBubble{color=bubblePalette[max(0,choice)%bubblePalette.count]}
                })
            }
        }
        .background(accountSheetBackground)
        .allowsHitTesting(!colorPicker)
        .presentationCornerRadius(38)
        .onAppear{
            guard !initialized else{return}
            initialized=true
            choice=initial
            color=startingBubble ?? (chooseBubble && initial != 0 ? bubblePalette[max(0,initial)%bubblePalette.count]:storedBubble)
            brightness=startingBrightness ?? storedBrightness
            pattern=photoMode ? false:(startingPattern ?? storedPattern)
            parallax=startingParallax ?? storedParallax
            if photoMode{sourcePhoto=UIImage(data:photo);shade=true}
        }
        .pixelBottomSheet(isPresented:$colorPicker){
            PixelBubblePaletteSheet(selection:$color)
        }
        .alert("Não foi possível preparar o papel de parede",isPresented:$cropError){Button("OK",role:.cancel){}}
    }
    private var previewHeader:some View{
        let buttonColor=photoMode ? appearanceColor(ChatColors.accent(for:color)):pixelGreen
        return AccountHeader(title:"Prévia",left:.close,action:{dismiss()}){
            Button(action:commitPreview){
                Text("Definir").font(.system(size:17,weight:.semibold))
                    .foregroundStyle(.black).padding(.horizontal,20).frame(height:44)
                    .background(buttonColor,in:Capsule())
            }.buttonStyle(.plain)
        }.padding(.top,15).padding(.bottom,photoMode ? 10:0)
            .background{if photoMode{accountSheetBackground}else{PixelHeaderBackdropSurface()}}
    }
    private var previewCanvas:some View{
        ZStack{
            previewWallpaper
            VStack(spacing:12){
                VStack(spacing:12){
                    Text("Hoje").font(.system(size:13,weight:.semibold)).foregroundStyle(pixelInk)
                        .frame(minWidth:48).padding(.vertical,3).background(pixelCard,in:Capsule())
                    previewBubble(photoMode ? "🤏 Faça o gesto de pinça para aumentar ou diminuir o zoom. 🫳 Arraste para ajustar o papel de parede.":"Deslize para a esquerda ou direita para conferir outros temas. 🎨✨",mine:false)
                    previewBubble(scopeNote ?? "Essa ação substituirá o tema padrão das conversas. Os temas são exibidos somente para você.",mine:true)
                }.allowsHitTesting(false)
                Spacer(minLength:0)
                // The center switch stays just above the bottom action row,
                // even while the independently aligned brightness slider expands.
                ZStack(alignment:.bottom){
                    previewControls
                    if supportsParallax{
                        VStack(spacing:0){
                            parallaxControl.padding(.horizontal,54)
                            Color.clear.frame(height:60).allowsHitTesting(false)
                        }
                    }
                }
            }.padding(.horizontal,16).padding(.top,36).padding(.bottom,photoMode ? 0:34)
        }
    }
    private var parallaxControl:some View{
        VStack(spacing:4){
            Toggle(isOn:$parallax){
                Label("Paralaxe",systemImage:"square.on.square")
                    .font(.system(size:16,weight:.semibold)).foregroundStyle(.white)
                    .lineLimit(1).minimumScaleFactor(0.8)
            }
            .toggleStyle(.switch).tint(pixelGreen)
            .padding(.horizontal,12).frame(maxWidth:211,minHeight:46)
            .background(.black.opacity(0.44),in:Capsule())
            .background(.ultraThinMaterial,in:Capsule())
            .overlay{Capsule().strokeBorder(.white.opacity(0.24),lineWidth:0.7)}
            .environment(\.colorScheme,.dark)
            .accessibilityHint("Ative para movimentar apenas o fundo ao inclinar o iPhone")
            if reduceMotion{
                Text("Reduzir Movimento está ativado")
                    .font(.caption2).foregroundStyle(.white)
                    .padding(.horizontal,10).padding(.vertical,4)
                    .background(.black.opacity(0.65),in:Capsule())
            }
        }
    }
    private var previewControls:some View{
        HStack(alignment:.bottom){
            Button{if chooseBubble || photoMode{colorPicker=true}else{pattern.toggle()}}label:{
                if chooseBubble || photoMode{
                    Circle().fill(appearanceColor(color)).frame(width:40,height:40)
                        .padding(2).overlay{Circle().strokeBorder(.white,lineWidth:2)}
                }else{
                    Image(systemName:pattern ? "cloud.sun.fill":"cloud.sun").font(.system(size:22))
                        .foregroundStyle(.black).frame(width:44,height:44).background(.white,in:Circle())
                }
            }.buttonStyle(.plain).accessibilityLabel(chooseBubble || photoMode ? "Cor do balão":"Padrão do papel de parede")
            Spacer()
            if !photoMode{
                let liveIndex=PixelLiveWallpaperCatalog.ids.firstIndex(of:choice)
                let isMinimal=(20..<24).contains(choice)
                let isDoodle=(30..<34).contains(choice)
                let specialIndex=pixelSpecialWallpaperIDs.firstIndex(of:choice)
                let dotCount=liveIndex != nil ? PixelLiveWallpaperCatalog.ids.count:(specialIndex != nil ? pixelSpecialWallpaperIDs.count:((isMinimal || isDoodle) ? 4:((0..<9).contains(choice) ? 9:8)))
                let selectedDot=liveIndex ?? specialIndex ?? (isMinimal ? choice-20:(isDoodle ? choice-30:abs(choice)%max(1,dotCount)))
                HStack(spacing:8){ForEach(0..<dotCount){i in Circle().fill(i==selectedDot ? .black:.gray.opacity(0.5)).frame(width:7,height:7)}}
                    .padding(12).background(.white,in:Capsule())
                Spacer()
            }
            brightnessControl
        }.padding(.horizontal,photoMode ? 8:0)
    }
    private func commitPreview(){
        if photoMode{
            guard let image=sourcePhoto,let cropped=crop.render(image:image,viewport:photoViewport),let onPhotoCommit else{
                cropError=true;return
            }
            onPhotoCommit(cropped)
        }
        onSave(choice,color,brightness,pattern,parallax);dismiss()
    }
    private func previewBubble(_ text:String,mine:Bool)->some View{
        PixelThemePreviewBubble(text:text,mine:mine,fill:mine ? appearanceColor(color):themeReceived >= 0 ? appearanceColor(themeReceived):receivedColor,
            ink:mine ? ChatColors.foreground(for:color):themeReceived >= 0 ? ChatColors.foreground(for:themeReceived):pixelInk,
            metadata:mine ? ChatColors.metadata(for:color):themeReceived >= 0 ? ChatColors.metadata(for:themeReceived):receivedMetadataColor,
            fontSize:CGFloat(themeFontSize),fontDesign:themeFontDesign,radius:CGFloat(themeRadius),time:previewTime)
    }

    @ViewBuilder private var previewWallpaper:some View{
        if photoMode,let image=sourcePhoto{
            PixelPhotoWallpaperSurface(image:image,brightness:brightness,parallax:parallax,transform:$crop,viewport:$photoViewport)
                .ignoresSafeArea(.container,edges:.bottom)
        }else{
            PixelWallpaper(choice:choice,imageData:photo,brightness:brightness,pattern:pattern,parallax:parallax,animateLive:true)
                .ignoresSafeArea(.container,edges:.bottom)
                .allowsHitTesting(false)
        }
    }
    private var brightnessControl:some View {
        // Both components live in one fixed-width centered column. The
        // rotated slider therefore shares the exact center of the sun button.
        VStack(alignment:.center,spacing:12){
            if shade{
                if photoMode{PixelPhotoBrightnessSlider(brightness:$brightness)}
                else{
                    Slider(value:$brightness,in:0...0.8)
                        .tint(.white)
                        .frame(width:140)
                        .rotationEffect(.degrees(-90))
                        .frame(width:44,height:140,alignment:.center)
                        .accessibilityLabel("Brilho do papel de parede")
                }
            }
            Button{shade.toggle()}label:{
                Image(systemName:"sun.max").font(.system(size:23)).foregroundStyle(.black)
                    .frame(width:44,height:44).background(.white,in:Circle())
            }.buttonStyle(.plain).accessibilityLabel("Ajustar brilho")
        }.frame(width:photoMode ? 50:44,alignment:.center)
    }

}
