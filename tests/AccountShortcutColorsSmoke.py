"""Approved six-account-shortcut palette, shared tile and opt-in scope."""
from pathlib import Path
import re
root=Path(__file__).resolve().parents[1]/"Pixel"
source=(root/"AccountView.swift").read_text()
tile=(root/"PixelSettingsIconTile.swift").read_text()
palette=dict(re.findall(r'case (\w+)=0x([0-9A-F]{6})',tile))
assert palette=={"blue":"3071BE","purple":"8054C4","red":"C44D50","amber":"B77A16","teal":"278C99","green":"278A57","orange":"B76A28","documentBlue":"3869A2","gray":"64748B"}
assert dict(re.findall(r'case \.(\w+):tint = \.(\w+)',source))=={"lists":"blue","broadcast":"purple","calendar":"red","star":"amber","laptop":"teal","money":"green"}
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
assert '.frame(width:32,height:32)' in tile
assert '.background(background,in:RoundedRectangle(cornerRadius:8))' in tile
assert 'section(first,coloredIcons:true)' in source
assert 'section(second)' in source
assert 'iconBackground:coloredIcons ? pair.1.shortcutBackground:nil' in source
assert 'AccountDivider(leading:coloredIcons ? 68:64)' in source
print("PASS: six approved account tiles, exact colors in both appearances, white glyph contrast, preserved unrelated icons.")
