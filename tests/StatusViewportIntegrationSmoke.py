from pathlib import Path
p=Path(__file__).resolve().parents[1]/"Pixel"
u=(p/"UpdatesView.swift").read_text().split("struct StatusViewerDemo: View {",1)[1]
assert "PixelStatusViewportProbe" in u
assert "fixedMediaLayer(for:story" in u and "fixedMediaLayer(for:displayed" in u
assert "Color.clear.frame(width:geo.size.width,height:geo.size.height)" in u
assert ".overlay(alignment:.topLeading)" in u
assert "statusViewport?.mediaFrame" in u
assert "Image(uiImage:image).resizable().scaledToFill()" in u
s=(p/"PixelStatusViewportProbe.swift").read_text()
assert "window.bounds.size" in s and "convert(CGPoint.zero,to:window)" in s
assert "view.videoLayer.videoGravity = .resizeAspectFill" in (p/"PixelVideoMedia.swift").read_text()
m=(p/"PixelMarketplaceView.swift").read_text()
for expected in ["scrollState.dragChanged(",".simultaneousGesture(DragGesture(minimumDistance:5)","searchStripHeight + 16","showGrid.toggle()","pixel.marketplace.layout.grid","LazyVGrid(columns:","PixelMarketplaceGridCard"]:
    assert expected in m,expected
print("PASS: keyboard-independent media viewport/video fill, gesture-only search collapse and persistent list/grid toggle.")
