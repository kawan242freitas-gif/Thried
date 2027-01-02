"""Static integration check; native keyboard/material needs an iPhone test."""
from pathlib import Path
p=Path(__file__).resolve().parents[1]/"Pixel/UpdatesView.swift"
s=p.read_text().split("struct StatusViewerDemo: View {",1)[1]
for expected in [
    "if canReply {\n                        replyComposer(foreground)",
    "if !story.isText && !story.caption.isEmpty",
    ".opacity(replyExpanded ? 0:1)",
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
# Keep one real field across both states. No in/out transitions or extra
# keyboard-height offset may be applied to the native keyboard-owned composer.
composer=s.split("private func replyComposer(",1)[1].split("private var canSendReply:",1)[0]
open_reply=s.split("private func openReply()",1)[1].split("private func restoreReplyFocus()",1)[0]
collapse=s.split("private func collapseReply()",1)[1].split("private func sendReply()",1)[0]
panel=s.split("private var replyPanel:",1)[1].split("private func replyModeButton(",1)[0]
assert s.count("TextField(\"\",text:$reply")==1
assert ".focused($replyFocused)" in composer
assert "expandedReplyComposer" not in s
assert "TextField(" not in panel
assert "replyComposer" not in panel
assert ".smooth(duration:0.32,extraBounce:0)" in open_reply and "replyFocused=true" in open_reply
assert ".smooth(duration:0.28,extraBounce:0)" in collapse and "replyFocused=false" in collapse
assert "reduceMotion ? nil:" in open_reply and "reduceMotion ? nil:" in collapse
assert "replyFocusToken==token" in s
assert "replyChromeTransitioning=true" in collapse and "replyChromeTransitioning=false" in collapse
assert "managedViewport?.windowSize ?? statusViewport?.windowSize" in panel
assert "!replyChromeTransitioning" in s
assert ".allowsHitTesting(replyExpanded)" in s
assert ".ignoresSafeArea(.keyboard" not in composer
assert "fixedMediaLayer(for:story" in s and "floatingPaused" in s
assert "|| replyAttachment != nil || !notice.isEmpty)" in s
print("PASS: reply overlay, hidden caption, native glass, local attachments, reaction selectors and gesture policy.")
