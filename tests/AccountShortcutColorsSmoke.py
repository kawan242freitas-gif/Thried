"""Approved full account palette, shared tile and root-only scope."""
from pathlib import Path
import re
root=Path(__file__).resolve().parents[1]/"Pixel"
source=(root/"AccountView.swift").read_text()
tile=(root/"PixelSettingsIconTile.swift").read_text()
palette=dict(re.findall(r'case (\w+)=0x([0-9A-F]{6})',tile))
assert palette=={"blue":"3071BE","purple":"8054C4","red":"C44D50","amber":"B77A16","teal":"278C99","green":"278A57","orange":"B76A28","documentBlue":"3869A2","gray":"64748B"}
assert dict(re.findall(r'case \.(\w+):tint = \.(\w+)',source))=={"lists":"blue","broadcast":"purple","calendar":"red","star":"amber","laptop":"teal","money":"green","diamond":"amber","key":"blue","lock":"green","chat":"blue","palette":"purple","notification":"red","data":"teal","family":"purple","hand":"orange","help":"documentBlue","infinity":"blue"}
def linear(v):
    v=v/255
    return v/12.92 if v<=.04045 else ((v+.055)/1.055)**2.4
for icon,rgb in palette.items():
    channels=[linear(int(rgb[i:i+2],16)) for i in (0,2,4)]
    luminance=sum(c*w for c,w in zip(channels,(.2126,.7152,.0722)))
    assert 1.05/(luminance+.05)>=3,icon
assert 'pixelAdaptiveColor(dark:rawValue,light:rawValue)' in tile
assert 'AccountGlyph(icon:icon,color:.white,size:20)' in source
assert 'PixelSettingsIconTile(background:iconBackground)' in source
assert 'var size:CGFloat=32' in tile and 'var cornerRadius:CGFloat=8' in tile
assert '.frame(width:size,height:size)' in tile
assert '.background(background,in:RoundedRectangle(cornerRadius:cornerRadius))' in tile
assert 'section(first)' in source
assert 'section([("Pixel Plus",.diamond)])' in source
assert 'section([("Convidar amigos",.hand)])' in source
assert 'section([("Ajuda e feedback",.help)])' in source
assert 'section(second)' in source
assert 'iconBackground:pair.1.shortcutBackground' in source
assert 'iconBackground:AccountIcon.infinity.shortcutBackground' in source
assert 'PixelSettingsIconTile(background:item.1.shortcutBackground ?? PixelSettingsIconColor.gray.color,size:46,cornerRadius:11)' in source
assert 'AccountGlyph(icon:item.1,color:.white,size:24)' in source
assert '[("Conversas",AccountIcon.chat),("Eventos",.calendar),("Perfil",.lists)]' in source
assert 'notificationCount:pair.0 == "Conversas"' in source
assert 'Button{hideForAccountRoute();accountRoute=pair.0}' in source
assert 'AccountGlyph(icon:icon,color:color,size:24)' in source
assert 'AccountDivider(leading:68)' in source
print("PASS: all 17 approved account icon colors, Pixel Plus and all three shortcuts, both appearances, white glyph contrast, preserved unrelated icons.")
