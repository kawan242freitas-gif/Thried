"""Verify the global icon-only contrast rule and neutral button exceptions."""
from pathlib import Path
import re

root = Path(__file__).resolve().parents[1] / "Pixel"
shared = (root / "GlassComponents.swift").read_text()
account = (root / "AccountView.swift").read_text()
events = (root / "AccountEvents.swift").read_text()
assert "let pixelAccentActionIconInk: Color = .white" in shared
assert "tint != nil && useAccentIconInk ? pixelAccentActionIconInk : color" in shared
assert "tint != nil && useAccentIconInk ? pixelAccentActionIconInk : foreground" in account
assert 'label:"Criar evento",tint:pixelGreen,foreground:pixelAccentActionIconInk' in events
assert "tint:.white,foreground:.black,useAccentIconInk:false" in (root / "AccountListsView.swift").read_text()
assert "tint:picked.isEmpty ? .gray:pixelGreen,useAccentIconInk:!picked.isEmpty" in (root / "CallsView.swift").read_text()
seen = 0
for path in root.glob("*.swift"):
    source = path.read_text()
    for match in re.finditer(r"\b(?:PixelRoundButton|AccountCircleButton)\(", source):
        end, depth = match.end(), 1
        while depth and end < len(source):
            char = source[end]
            if char == "(": depth += 1
            elif char == ")": depth -= 1
            end += 1
        call = source[match.start():end]
        if re.search(r"\btint:\s*(?:pixelGreen|accent|\.red)(?=[,)])", call):
            assert "useAccentIconInk:false" not in call, (path.name, call)
            assert not re.search(r"\b(?:color|foreground):\s*\.black(?=[,)])", call), (path.name, call)
            seen += 1
assert seen >= 20
print(f"PASS: {seen} shared colored actions and neutral exceptions; icon foreground is white in both appearances.")
