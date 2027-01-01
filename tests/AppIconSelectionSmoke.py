from pathlib import Path
s=(Path(__file__).resolve().parents[1]/"Pixel"/"AccountAppearance.swift").read_text()
picker=s.split("struct AccountAppAppearance:",1)[1].split("struct AccountChatThemeView:",1)[0]
assert "PixelAppIconPreview(index:i,size:80)" in picker
assert "RoundedRectangle(cornerRadius:size*18/80)" in s
assert "appPalette[Self.safeIndex(index)]" in s
assert "(0..<15).contains(index) ? index:0" in s
assert '@AppStorage("pixel.theme.icon") private var appIcon=0' in s
assert "PixelAppIconPreview(index:appIcon,size:24)" in s
assert 'AccountRow(title:"Ícone do app",value:"P")' not in s
assert "RoundedRectangle(cornerRadius:21).strokeBorder(pixelInk,lineWidth:2)" in picker
assert ".frame(width:86,height:86)" in picker
assert "Circle().strokeBorder(pixelInk,lineWidth:2).frame(width:64,height:64)" in picker
assert ".frame(width:icons ? 86:64,height:icons ? 86:64)" in picker
assert "if icons { icon=i } else { color=appPalette[i] }" in picker
assert "AccountGlyph(icon:.check,color:.black,size:14)" in picker
print("PASS: app icon selection follows tile silhouette; circle swatches unchanged; stable grid sizing and reactive miniature.")
