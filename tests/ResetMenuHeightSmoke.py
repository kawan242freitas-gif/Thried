"""Reset morph menus are compact without changing their original width."""
from pathlib import Path
import re
root=Path(__file__).resolve().parents[1]/"Pixel"
shared=(root/"GlassMorphMenu.swift").read_text()
assert "menuWidth:min(260,availableWidth)" in shared
assert "menuHeight: multiline ? 70 : 58" in shared
assert "menuVerticalPadding: 3" in shared
assert ".frame(minHeight:51)" in shared
count=0
for p in root.glob("*.swift"):
 s=p.read_text()
 for m in re.finditer(r'PixelMorphMenuRow\(title:\s*"(Redefinir[^"]*)"',s):
  preceding=s[max(0,m.start()-140):m.start()]
  assert ".pixelAccountResetMenu(" in preceding, (p.name,m.group(1))
  if "papel de parede" in m.group(1) or "balão da conversa" in m.group(1):
   assert "multiline:true" in preceding, (p.name,m.group(1))
  count+=1
assert count==7,count
print(f"PASS: {count} reset menus use compact height; width unchanged.")
