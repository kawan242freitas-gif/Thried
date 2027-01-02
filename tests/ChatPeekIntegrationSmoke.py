"""Check the two menu entry points and run pure app logic without an iOS SDK."""
from pathlib import Path
from shutil import which
from tempfile import TemporaryDirectory
import subprocess

root=Path(__file__).resolve().parents[1]
def read(name):
    return (root/"Pixel"/(name+".swift")).read_text()
def section(text,start,end):
    a=text.index(start)
    return text[a:text.index(end,a)]

peek=read("ChatPeekDemo")
chat=read("ChatView")
model=read("Model")
root_view=read("RootView")
assert root_view.count("PixelChatPeekMenu(")==2 and root_view.count("PixelChatPeekSource()")==1
for row in ("chat","c"):
    assert ".modifier(PixelChatPeekMenu(id:"+row+".id){" in root_view
assert root_view.count('Label("Trancar conversa"')>=2
source=section(peek,"struct PixelChatPeekSource:","struct PixelChatPeekMenu<")
menu=section(peek,"struct PixelChatPeekMenu<","private struct ChatPeekDemo:")
wrapper=section(peek,"private struct ChatPeekDemo:","// Lay out the message")
assert r"@Environment(\.scenePhase)" in source and ".onChange(of:phase,initial:true)" in source
assert "UIScene.willDeactivateNotification" in source and "UIScene.didActivateNotification" in source
assert "UIScene.didEnterBackgroundNotification" in source and "UIScene.didDisconnectNotification" in source
assert source.count("scene === origin.scene")==2 and ".onDisappear{origin.state.active=false}" in source
assert "probe?.window" in peek and "window.bounds.size" in peek and "window.safeAreaInsets" in peek
assert "connectedScenes" not in peek and "UIScreen.main" not in peek
assert menu.index("let preview=ChatPeekDemo(id:id,origin:origin,model:model,appLock:appLock)") < menu.index(".contextMenu(")
assert ".environmentObject(model)" in menu and ".environmentObject(shakeFeedback)" in menu
assert ".contextMenu(menuItems:menuItems,preview:{preview})" in menu
assert "@Environment" not in wrapper and "scenePhase" not in wrapper and "pixelChatWindow" not in peek
for obj in ("origin","model","appLock"):
    assert "@ObservedObject var "+obj+":" in wrapper
for check in ("origin.state.presentation(id:id,chat:model.chat(id),appLocked:appLock.locked",
              "sourceSceneActive:origin.scene.map", "window:origin.windowGeometry","case .ready(let chat,let g):"):
    assert wrapper.index(check)<wrapper.index("ChatSession(id:id,initialMessageID:nil,peek:g)")
assert 'Image(systemName:"lock.fill")' in section(wrapper,"case .locked:","case .hidden:")
assert wrapper.count("lock.fill")==1 and 'accessibilityIdentifier("chat.peek.layout")' in wrapper
for required in (".id(id)",".allowsHitTesting(false)",".accessibilityElement(children:.ignore)",
                 ".privacySensitive()",r".environment(\.pixelChatPassive,true)",".scaleEffect(g.scale)"):
    assert required in wrapper
assert wrapper.count(".scaleEffect(")==1
for forbidden in ("UIScreen.main","connectedScenes","ChatPeekHistoryLayout","ViewThatFits","previewCanvas",
                  "PixelChatPeekHistoryPlan","messageHistory(","messageRow(","messageBubble(",".messages",
                  "markRead","activeChatID","chatScreenVisible","PixelLockGate"):
    assert forbidden not in wrapper
body=section(chat,"struct ChatContentView:","    private var baseChatBody")
assert "if let peek{" in body and "chatSurface(width:peek.viewport.width,height:peek.viewport.height" in body
assert "}else{\n            messageActionPresentations(" in body
assert "ChatContentView(id:id,initialMessageID:initialMessageID,peek:peek)" in chat
session=section(chat,"struct ChatSession:View","private struct ChatFooterHeightKey")
assert ".environmentObject(attachmentLibrary)" in session and ".environmentObject(stickerLibrary)" in session
assert "StatusPhotoLibrary(passive:peek != nil)" in session and "PixelStickerLibrary(loadIndex:peek == nil)" in session
assert "init(passive:Bool=false){status=passive ? .notDetermined" in read("StatusPhotoLibrary")
assert "init(loadIndex:Bool=true){if loadIndex" in read("PixelStickers")
assert ".environmentObject(appLock)" in menu
surface=section(chat,"private func chatSurface(","private func interactiveSurface")
assert "messageScroll(" in surface and "topHeader" in surface and "pinnedBanner(" in surface
assert "measuredChatFooter(" in surface and "PixelChatRecadoBubble(" in surface
assert "parallax:!isPeek && wallpaperParallax,animateLive:!isPeek" in surface
for forbidden in ("model.markRead","keyboardWill","keyboardDid","showCamera=true","scheduleHistoryFollow("):
    assert forbidden not in surface
history=section(chat,"private func messageHistory(","private func openSharedContact")
assert "PixelChatHistory(chat?.messages ?? [],excluding:pendingDeletion," in chat
assert "LazyVStack" in history
assert history.index("ForEach(history[..<split]") < history.index("PixelUnreadMessageBand(") < history.index("ForEach(history[split...]")
for forbidden in (".prefix(",".suffix(",".dropFirst(","ViewThatFits"):
    assert forbidden not in history
for required in ("PixelEmptyConversationNotice(","PixelUnreadMessageBand(","messageRow(","chat?.isBroadcast"):
    assert required in history
assert chat.count("private func messageHistory(")==1 and chat.count("private func messageBubbleVisual(")==1
assert "if !isPeek && (empty || inlineVoice.isActive)" in chat and 'if isPeek{\n                        Text(" ")' in chat
assert "c.shouldShowSafetyReview" in chat and "UnknownSenderPanel(" in chat and "BlockedSenderBar" in chat
assert "if !isPeek{loadLocationPreview(m)}" in chat and "passive:isPeek" in chat
assert "if passive{frameArt(phase:0)}" in read("DemoMediaThumbnail")
assert "if passive{glass}" in read("PixelChatRecadoBubble")
assert "if passive{content(Date())}" in read("PixelDeadlineView")
assert "guard !passive else{return}" in read("PixelVoiceMessageContent")
print("PASS: shared renderer, two native menus, privacy and effect isolation",flush=True)

if not which("swiftc"):
    print("SKIP: swiftc unavailable for model and viewport scenarios")
else:
    # Extract production declarations. Only unrelated attachment payloads and
    # the UIKit-backed group preferences use inert stand-ins in this Linux test.
    source="\n".join([
        "import Foundation",
        "#if canImport(CoreGraphics)\nimport CoreGraphics\n#endif",
        section(peek,"enum PixelChatPresentationGeometry","private struct PixelChatPassiveKey"),
        section(chat,"struct PixelChatHistory","struct ChatContentView:"),
        section(model,"struct Message:","func pixelProfileInitials("),
        section(read("PixelUnreadMessageBand"),"extension Conversation","/// The divider"),
        "struct Store { var conversations:[Conversation]",
        next(line for line in model.splitlines() if "func chat(_ id: UUID)" in line),"}",
        "struct DemoGroupPreferences:Codable,Equatable{var savePhotos:String?}",
        "struct PixelAlbumMedia:Codable,Equatable{var allVideoMedia:[PixelVideoMedia]=[]}",
        *["struct "+name+":Codable,Equatable{}" for name in
          ("PixelChatRecado","PixelLinkMetadata","PixelDocumentMetadata","PixelSharedContactCard","PixelVideoMedia")]
    ])
    with TemporaryDirectory() as tmp:
        src=Path(tmp)/"Peek.swift"
        exe=Path(tmp)/"Peek"
        src.write_text(source)
        subprocess.run(["swiftc",src,root/"Pixel/PixelUnreadBoundary.swift",
                        root/"tests/ChatPeekLayoutSmoke.swift","-o",exe],check=True)
        subprocess.run([exe],check=True)
