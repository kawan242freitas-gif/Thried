import SwiftUI

// The palette in the preview contains the eleven rows from the visual
// reference. Nearly-identical shades keep distinct stored RGB identifiers.
private let previewBubblePalette:[Int] = [
    0x187046,0x134D37,0x433597,0x2C2A5B,
    0x713080,0x4C205B,0x833C20,0x4C2B24,
    0x035D54,0x0B3E3F,0x044690,0x06305A,
    0x0C4C7A,0x08344D,0x3C4F39,0x2B322A,
    0x7C112D,0x531323,0x4C4C4C,0x333333,
    0x04478E,0x06315A,0x434446,0x343434,
    0x06587D,0x08354D,0x5B3C28,0x35271E,
    0x7A664D,0x3C332A,0x0D7461,0x0F483F,
    0xB19A00,0x5C4F00,0x597D25,0x2C4214,
    0xBD2860,0x581E36,0xA71136,0x62182F,
    0x8A2010,0x57140B,0x9E7A2E,0x524123
]

// Roughly 426pt of safe content + the Home indicator on the reference iPhone.
// Smaller windows retain a usable native scroll view and a visible preview.
private struct PixelBubblePaletteDetent:CustomPresentationDetent{
    static func height(in context:Context)->CGFloat?{
        min(426,context.maxDetentValue*0.62)
    }
}

// Integral-row viewport: keep both the circle and its selection ring within
// the resting scroll bounds. Only the rows scroll; the header stays fixed.
struct PixelBubblePaletteLayout {
    let scale: CGFloat
    let cellSize: CGFloat
    let horizontalGap: CGFloat
    let verticalGap: CGFloat
    let topInset: CGFloat
    let bottomInset: CGFloat
    let visibleRows: Int
    let viewportHeight: CGFloat

    init(width: CGFloat, height: CGFloat, rowCount: Int) {
        topInset = min(16.5, max(0, height) * 0.15)
        bottomInset = min(18, max(0, height) * 0.15)
        let availableHeight = max(0, height - topInset - bottomInset)
        scale = max(0, min(1, (width - 32) / 295.4, availableHeight / 63.5))
        cellSize = 63.5 * scale
        horizontalGap = 13.8 * scale
        verticalGap = 12.5 * scale
        let pitch = cellSize + verticalGap
        if pitch > 0 && rowCount > 0 {
            visibleRows = min(rowCount, max(1, Int(((availableHeight + verticalGap) / pitch + 0.000001).rounded(.down))))
            viewportHeight = min(availableHeight, CGFloat(visibleRows) * cellSize + CGFloat(visibleRows - 1) * verticalGap)
        } else {
            visibleRows = 0
            viewportHeight = 0
        }
    }
    var diameter: CGFloat { 56.5 * scale }
}

struct PixelBubblePaletteSheet:View{
    @Binding var selection:Int
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    // If a previously saved Pixel theme uses an RGB absent from the reference
    // palette, retain that exact color in its nearest slot rather than
    // silently changing the conversation color on opening the sheet.
    private var colors:[Int]{
        guard !previewBubblePalette.contains(selection) else{return previewBubblePalette}
        var colors=previewBubblePalette
        if let closest=colors.indices.min(by:{distance(colors[$0],selection)<distance(colors[$1],selection)}){
            colors[closest]=selection
        }
        return colors
    }
    private func distance(_ a:Int,_ b:Int)->Int{
        [0,8,16].reduce(0){sum,shift in
            let delta=((a>>shift)&255)-((b>>shift)&255)
            return sum+delta*delta
        }
    }
    var body:some View{
        VStack(spacing:0){
            AccountHeader(title:"Balão de conversa",left:nil,action:{}) {
                AccountCircleButton(icon:.close,label:"Fechar"){dismiss()}
            }.padding(.top,15).padding(.bottom,5)
                .background(accountSheetBackground)
            GeometryReader{geo in
                let palette = colors
                let rowCount = (palette.count + 3) / 4
                let layout = PixelBubblePaletteLayout(width: geo.size.width, height: geo.size.height, rowCount: rowCount)
                if layout.visibleRows > 0 {
                    ScrollView{
                        LazyVStack(spacing:layout.verticalGap){
                            ForEach(0..<rowCount,id:\.self){row in
                                paletteRow(row, palette:palette, layout:layout)
                            }
                        }.scrollTargetLayout()
                    }
                    .scrollTargetBehavior(.viewAligned)
                    .scrollIndicators(.visible)
                    .frame(height:layout.viewportHeight)
                    .padding(.top,layout.topInset)
                    .frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.top)
                }
            }
        }.background(accountSheetBackground.ignoresSafeArea(.container,edges:.bottom))
            .presentationDetents([.custom(PixelBubblePaletteDetent.self)]).pixelBottomSheetLayout([.palette], grabber: false, dim: false)
            .presentationDragIndicator(.hidden)
            .presentationCornerRadius(38)
            .presentationContentInteraction(.scrolls)
            .presentationBackgroundInteraction(.enabled)
    }
    private func paletteRow(_ row:Int,palette:[Int],layout:PixelBubblePaletteLayout)->some View{
        HStack(spacing:layout.horizontalGap){
            ForEach(row*4..<min(row*4+4,palette.count),id:\.self){index in
                swatch(palette[index],index:index,layout:layout)
            }
        }
        .frame(maxWidth:.infinity)
        .frame(height:layout.cellSize)
    }

    private func swatch(_ hex:Int,index:Int,layout:PixelBubblePaletteLayout)->some View{
        Button{selection=hex}label:{
            ZStack{
                Circle().fill(appearanceColor(hex))
                    .frame(width:layout.diameter,height:layout.diameter)
                if selection==hex{
                    Circle().strokeBorder(colorScheme == .dark ? .white:.black,lineWidth:1.8)
                        .frame(width:layout.cellSize,height:layout.cellSize)
                    Image(systemName:"checkmark").font(.system(size:11,weight:.semibold))
                        .foregroundStyle(.black).frame(width:20,height:20).background(.white,in:Circle())
                }
            }
            .frame(width:layout.cellSize,height:layout.cellSize)
            .contentShape(Circle())
        }.buttonStyle(.plain)
            .accessibilityLabel("Cor \(index+1)")
            .accessibilityAddTraits(selection==hex ? .isSelected:[])
    }

}
