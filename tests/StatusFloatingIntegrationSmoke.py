"""One viewer/player identity across the full-screen/floating status transition."""
from pathlib import Path
p=Path(__file__).resolve().parents[1]/"Pixel"
host=(p/"PixelStatusFloatingHost.swift").read_text()
viewer=(p/"UpdatesView.swift").read_text()
root=(p/"RootView.swift").read_text()
model=(p/"Model.swift").read_text()
app=(p/"PixelApp.swift").read_text()
assert "PixelStatusFloatingHost{RootView()}" in app and ".environmentObject(floatingStatus)" in app
assert host.count("StatusViewerDemo(initialStory:session.story")==1
assert "PixelStatusFloatingSurface(session:session).id(session.id)" in host
assert "floatingPaused:controller.phase.pauses" in host
assert "managedViewport:viewport" in host and "window?.bounds.size" in host
assert ".mask{PixelStatusFloatingMask(progress:controller.morph)}" in host
assert "controller.phase.transitioning && !reduceMotion ? 13:0" in host
assert ".allowsHitTesting(!blocksBackground)" in host and ".allowsHitTesting(controller.phase == .expanded)" in host
assert "Circle().fill(Color.clear).contentShape(Circle())" in host
assert "controller.move(to:geometry.normalized(point))" in host
assert ".onTapGesture{controller.expand(reduceMotion:reduceMotion)}" in host
assert "if locked{controller.close()}" in host
assert "managedViewport?.mediaFrame ?? statusViewport?.mediaFrame" in viewer
assert "scenePhase == .active && !floatingPaused" in viewer
assert "paused:scenePhase != .active || floatingPaused" in viewer
assert "if let onMinimize,!story.channel,!story.archived" in viewer
assert "case .collapseReply:collapseReply()" in viewer and "case .openReply:openReply()" in viewer
assert ".fullScreenCover(item:$archiveViewer)" in viewer and ".fullScreenCover(item:$viewer)" in viewer
assert "if story.channel{" in viewer and "floatingStatus.open(story,sequence:active" in viewer
assert "if contact.title.hasPrefix(\"Minhas notas\")" in model
assert "return ownStatuses.contains(where:{$0.isActive(at:now)})" in model
assert "entryFrame:statusAvatarFrames[chat.id]" in root
assert "detachedStatus:floatingStatus.session?.originChatID==chat.id && floatingStatus.phase.compact" in root
assert "PixelContactStatusAvatar(chat:chat,size:avatarSize,detached:detachedStatus)" in root
print("PASS: persistent status player/timer, visual mask, safe drag, root tabs, own avatar, native replies/archive/channel and lock handling.")
