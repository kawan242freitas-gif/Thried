"""Integration for local incoming message simulation and layered notification UI."""
from pathlib import Path
p=Path(__file__).resolve().parents[1]/"Pixel"
m=(p/"Model.swift").read_text();r=(p/"RootView.swift").read_text();b=(p/"PixelIncomingMessageBanner.swift").read_text();i=(p/"PixelUnreadIndicators.swift").read_text()
simulate=m.split("func scheduleIncomingDemoMessage()",1)[1].split("func receiveIncomingMessage",1)[0]
assert "guard !demoMessagePending" in simulate
assert "guard persistHistory(next)" in simulate
assert "PixelIncomingMessageMotion.typingDelay" in simulate and "self.typingConversationID=id" in simulate
assert "PixelIncomingMessageMotion.simulationDelay" in simulate and 'self.receiveIncomingMessage(Message(text:"Nova mensagem de demonstração.",mine:false),in:id)' in simulate
assert "self.typingConversationID=nil" in simulate and "self.demoMessagePending=false" in simulate
receipt=m.split("func receiveIncomingMessage",1)[1].split("func markRead",1)[0]
assert "guard !message.mine" in receipt and "!target.messages.contains(where:{$0.id==message.id})" in receipt
assert "guard change(id,{c in" in receipt and "c.messages.append(message)" in receipt
assert "c.unread=PixelIncomingMessageMotion.unreadAfterReceipt" in receipt
assert "c.lastActivityAt=message.date" in receipt
assert receipt.index("}) else{return false}") < receipt.index("latestIncomingMessage=PixelIncomingMessageEvent")
assert "PixelIncomingMessageMotion.canNotify" in receipt
assert "var unreadConversationCount:Int" in m and "private var unreadCount:Int { model.unreadConversationCount }" in r
assert "var unread: Int { model.unreadMessageCount }" in r and '"unread" && unreadCount>0' in r
assert "ConversationRow(chat:chat,statusZoomNamespace:statusZoomNamespace,mainListIcons:true,isTyping:model.typingConversationID==chat.id," in r
assert '.opacity(showTyping ? 0:1)' in r and '.opacity(showTyping ? 1:0)' in r and 'Text("digitando...").font(.subheadline.italic())' in r
assert 'reduceMotion || !showTyping ? nil:.easeInOut(duration:PixelIncomingMessageMotion.typingFade)' in r
assert 'foregroundStyle(chat.unread>0 && chat.muted != true ? pixelGreen:pixelMuted)' in r
assert 'Color.clear.frame(width:21,height:21)' in r
assert '.transition(.identity)' in r # unchanged row identity
assert '.background(accent,in:Capsule())' in i and 'hybridChats ? callBadgeInk:' in i
assert '.overlay(alignment:.top){incomingBanner}' in r and '.id(notice.id)' in r
assert 'scenePhase == .active,!appLock.locked,notificationStyle != "Nenhum"' in r
assert 'notificationPreview' in r and 'return "Nova mensagem"' in r
assert 'chat.group ? groupNotices:messageNotices' in r and 'notificationStyle=="Alertas"' in r
assert 'self.notice?.id==notice.id' in r and 'model.incomingNoticeOpenChatID=event.conversationID' in r
assert 'private var reduceMotion' in b and 'withAnimation(.easeOut(duration:PixelIncomingMessageMotion.surfaceDuration))' in b
assert 'PixelIncomingMessageMotion.contentsDelay' in b and '.spring(response:PixelIncomingMessageMotion.contentsResponse,dampingFraction:PixelIncomingMessageMotion.contentsDamping)' in b
assert 'contentsVisible || reduceMotion ? 0:-94' in b
assert '.pixelGlass(shape,' in b and 'shape.strokeBorder' in b
assert 'bannerLifetime' in b and 'startDismissal()' in b and 'value.predictedEndTranslation.height < -55' in b
print("PASS: seven receipt effects, single durable source, typing crossfade, stable rows and badges, layered foreground glass banner, controls, privacy and Reduce Motion.")
