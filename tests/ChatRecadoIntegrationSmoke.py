from pathlib import Path
r=Path(__file__).resolve().parents[1]
p=r/'Pixel'
chat=(p/'ChatView.swift').read_text()
model=(p/'Model.swift').read_text()
bubble=(p/'PixelChatRecadoBubble.swift').read_text()
policy=(p/'PixelChatRecado.swift').read_text()
assert 'var contactRecado:PixelChatRecado?=nil' in model
assert 'chat.isPerson,chat.blocked != true,!chat.isUnknownSender' in chat
assert 'chat.contactRecado ?? (chat.id==PixelStore.incomingDemoID ? .demo:nil)' in chat
assert 'PixelChatRecado.own(text:model.profile.bio,emoji:moodEmoji,expiry:moodExpiry)' in chat
assert 'PixelDeadlineView(deadline:recado.expiresAt)' in chat and 'recado.isActive(at:now)' in chat
assert '.anchorPreference(key:PixelChatRecadoAvatarKey.self,value:.bounds)' in chat
assert '.overlayPreferenceValue(PixelChatRecadoAvatarKey.self)' in chat
assert 'avatar:proxy[anchor]' in chat and 'viewportWidth:proxy.size.width' in chat
assert 'GlassEffectContainer(spacing:8)' in bubble
assert bubble.count('.pixelGlass(Circle(),tint:tint)')==2
assert '.pixelGlass(Capsule(),tint:tint,interactive:true)' in bubble
assert '.position(p.dot)' in bubble and '.position(p.middle)' in bubble and '.position(p.capsuleCenter)' in bubble
assert 'anchor:UnitPoint(x:p.expansionAnchor,y:0.5)' in bubble and '.offset(' not in bubble
assert 'small=true' in bubble and 'medium=true' in bubble and 'capsule=true' in bubble
assert 'accessibilityReduceMotion' in bubble and 'Task.isCancelled' in bubble
assert '.allowsHitTesting(label)' in bubble and 'accessibilityHint("Responder ao recado")' in bubble
assert 'reply=Message(text:recado.display,mine:ownRecado,kind:"recado")' in chat
assert 'composerFocused=true' in chat and 'quotedText: replyingTo.map { chatReplySnippet($0) }' in model
assert model.count('replyingTo?.kind=="recado" ? nil:replyingTo?.id')==2
assert 'GlassEffectContainer' in bubble and 'expiresAt.map{$0>now}' in policy
assert 'PixelChatRecadoBubble' not in (p/'AccountView.swift').read_text()
assert 'PixelChatRecadoBubble' not in (p/'RootView.swift').read_text()
print('PASS: native glass anchored to avatar, separate three-stage expansion, deadline and privacy, reply quote without fake history IDs.')
