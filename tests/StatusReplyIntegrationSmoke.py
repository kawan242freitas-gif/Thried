"""Static integration check; native keyboard/material needs an iPhone test."""
from pathlib import Path
p=Path(__file__).resolve().parents[1]/"Pixel/UpdatesView.swift"
s=p.read_text().split("struct StatusViewerDemo: View {",1)[1]
for expected in [
    "if !replyExpanded { footer(foreground) }",
    "if !replyExpanded && !story.isText && !story.caption.isEmpty",
    "PixelStatusReplyGesturePolicy.vertical(",
    "case .openReply:openReply()",
    "case .collapseReply:collapseReply()",
    "replyStickers.assets.prefix(6)",
    'quickReplyEmoji=["😍","😂","😮","😢","🙏","👏","🎉","💯"]',
    ".background(.ultraThinMaterial,in:Capsule())",
    "PixelCameraCapture { data in",
    "PixelVoiceRecorderSheet { data,seconds in",
    "!replyExpanded &&",
    "if swipeAxis == .horizontal && !replyExpanded",
    "replyAttachment = .photo",
    "replyAttachment = .voice",
]:
    assert expected in s, expected
print("PASS: reply overlay, hidden caption, native glass, local attachments, reaction selectors and gesture policy.")
