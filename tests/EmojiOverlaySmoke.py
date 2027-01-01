"""Ensure the emoji menu no longer presents on top of an opaque native sheet."""
from pathlib import Path
root = Path(__file__).resolve().parents[1] / "Pixel"
viewer=(root/"PixelChatPhotoViewer.swift").read_text()
preview=(root/"PixelAttachmentPreview.swift").read_text()
mood=(root/"AccountMoodSheet.swift").read_text()
picker=(root/"PixelEmojiPicker.swift").read_text()
theme=(root/"PixelThemeCenter.swift").read_text()
assert ".sheet(isPresented:$showEmoji)" not in viewer
assert ".sheet(isPresented:$showEmoji)" not in preview
assert ".fullScreenCover(isPresented:$emojiSheet)" not in mood
for source in (viewer,preview,mood): assert "PixelEmojiInlineOverlay(current:" in source
assert "Color.clear.contentShape(Rectangle()).ignoresSafeArea()" in picker
assert "Color.black.opacity(0.48)" not in picker
assert "keyboardWillChangeFrameNotification" in picker
assert 'AccountPage("Criar tema",headerTopPadding:14,right:' in theme
print("PASS: inline transparent picker in all independent callers; theme header inset.")
