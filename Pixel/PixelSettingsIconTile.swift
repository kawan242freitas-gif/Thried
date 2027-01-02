import SwiftUI

// Shared semantic palette for the approved settings tiles. White artwork
// and the same background hue in both appearances preserve contrast.
enum PixelSettingsIconColor:UInt32 {
    case blue=0x3071BE
    case purple=0x8054C4
    case red=0xC44D50
    case amber=0xB77A16
    case teal=0x278C99
    case green=0x278A57
    case orange=0xB76A28
    case documentBlue=0x3869A2
    case gray=0x64748B

    var color:Color{pixelAdaptiveColor(dark:rawValue,light:rawValue)}

    static func contact(symbol:String,asset:String?)->Self?{
        if let asset{return group(asset:asset)}
        switch symbol{
        case "photo","person.crop.circle","plus.circle","person.2.badge.plus":return .blue
        case "star":return .amber
        case "bell":return .red
        case "paintpalette","shield.lefthalf.filled":return .purple
        case "square.and.arrow.down","externaldrive":return .teal
        case "timer":return .orange
        case "doc.text":return .documentBlue
        case "lock","checkmark.shield":return .green
        default:return nil
        }
    }

    static func group(asset:String)->Self?{
        switch asset{
        case "GroupPNGMedia","GroupPNGSimilar":return .blue
        case "GroupPNGFavorites","GroupPNGReactions":return .amber
        case "GroupPNGBell":return .red
        case "GroupPNGTheme","GroupPNGShield":return .purple
        case "GroupPNGSave","GroupPNGStorage":return .teal
        case "GroupPNGTimer":return .orange
        case "GroupPNGLockChat","GroupPNGLock":return .green
        case "GroupPNGGear","GroupPNGPermissions":return .gray
        default:return nil
        }
    }
}

struct PixelSettingsIconTile<Glyph:View>:View{
    let background:Color
    var size:CGFloat=32
    var cornerRadius:CGFloat=8
    @ViewBuilder var glyph:()->Glyph
    var body:some View{
        glyph()
            .foregroundStyle(.white)
            .frame(width:size,height:size)
            .background(background,in:RoundedRectangle(cornerRadius:cornerRadius))
            .accessibilityHidden(true)
    }
}

struct PixelGroupSettingsPNGIcon:View{
    let asset:String
    var body:some View{
        if let tint=PixelSettingsIconColor.group(asset:asset){
            PixelSettingsIconTile(background:tint.color){
                Image(asset).renderingMode(.template).resizable().scaledToFit()
                    .frame(width:24,height:24)
            }
            .frame(width:32,height:28)
        }else{
            Image(asset).renderingMode(.template).foregroundStyle(pixelInk)
                .frame(width:28,height:28).accessibilityHidden(true)
        }
    }
}
