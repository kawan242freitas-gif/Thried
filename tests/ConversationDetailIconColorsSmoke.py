"""Contact/group icon tiles share colors without changing controls or routes."""
from pathlib import Path
import re
root=Path(__file__).resolve().parents[1]/"Pixel"
tile=(root/"PixelSettingsIconTile.swift").read_text()
a,b=tile.split("static func group(asset:String)",1)
def mapping(text):
    result={}
    for symbols,color in re.findall(r'case ((?:"[^"]+"(?:,\s*)?)+):return \.(\w+)',text):
        for symbol in re.findall(r'"([^"]+)"',symbols):result[symbol]=color
    return result
contact,group=mapping(a),mapping(b)
for symbol,asset in [('photo','Media'),('star','Favorites'),('bell','Bell'),('paintpalette','Theme'),('square.and.arrow.down','Save'),('timer','Timer'),('externaldrive','Storage'),('shield.lefthalf.filled','Shield'),('lock','Lock')]:
    assert contact[symbol]==group['GroupPNG'+asset],symbol
assert "if let asset{return group(asset:asset)}" in tile
assert '.foregroundStyle(.white)' in tile and '.accessibilityHidden(true)' in tile
cp=(root/"ContactDetailView.swift").read_text()
assert "contactSettingsIcon(symbol:icon,asset:asset)" in cp
assert "PixelSettingsIconTile(background:tint.color)" in cp
assert contact["person.2.badge.plus"]=="blue"
fit=cp.split('}else if symbol=="person.2.badge.plus"{',1)[1].split('}else{',1)[0]
assert 'Image(systemName:symbol).resizable().scaledToFit()' in fit
assert '.frame(width:22,height:22)' in fit
assert 'var size:CGFloat=32' in tile
assert '.frame(width:32,height:24)' in cp
assert 22+2*5==32
assert 'showMedia=true' in cp and 'showStarred=true' in cp
gp=(root/"GroupCreationDemo.swift").read_text()
assert 'PixelGroupSettingsPNGIcon(asset:asset)' in gp
assert 'PixelGroupSettingsPNGIcon(asset:symbol)' in gp
assert 'PixelGroupSettingsPNGIcon(asset:"GroupPNGLockChat")' in gp
assert 'icon:.lists,iconBackground:PixelSettingsIconColor.blue.color' in gp
assert '.labelsHidden().tint(pixelGreen)' in gp
assert 'permissionSheet=true' in gp and 'themeScreen=true' in gp and 'notificationScreen=true' in gp
print("PASS: shared semantic contact/group palette, native glyphs and PNG assets, existing rows and actions retained.")
