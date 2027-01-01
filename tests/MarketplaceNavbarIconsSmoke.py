"""Static completeness and geometry checks for both Marketplace icon states."""
from pathlib import Path
import json,struct,zlib
p=Path(__file__).resolve().parents[1]/"Pixel"
root=(p/"RootView.swift").read_text()
assert 'tabLabel("Marketplace", .marketplace, "Marketplace")' in root
assert 'let asset="Nav"+icon+(selected==tab ? "Selected":"Outline")' in root
assert 'themeIconStyle == "system" ? (tab == .marketplace ? (selected==tab ? "bag.fill":"bag")' in root
for state in ("Outline","Selected"):
    folder=p/"Assets.xcassets"/f"NavMarketplace{state}.imageset"
    manifest=json.loads((folder/"Contents.json").read_text())
    assert manifest["properties"]["template-rendering-intent"]=="template"
    for entry,n in zip(manifest["images"],(1,2,3)):
        data=(folder/entry["filename"]).read_bytes()
        assert data[:8]==b"\x89PNG\r\n\x1a\n"
        assert struct.unpack(">II",data[16:24])==(32*n,28*n)
        assert data[25]==6 # RGBA with an alpha mask.
assert (p/"Assets.xcassets/NavMarketplaceOutline.imageset/NavMarketplaceOutline@3x.png").read_bytes()!=(p/"Assets.xcassets/NavMarketplaceSelected.imageset/NavMarketplaceSelected@3x.png").read_bytes()
print("PASS: matched three-scale outline and selected assets, native template tint and system fallback.")
