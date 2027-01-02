from pathlib import Path
p=Path(__file__).resolve().parents[1]/'Pixel'
member=(p/'GroupMemberExtras.swift').read_text()
group=(p/'GroupCreationDemo.swift').read_text()
contact=(p/'ContactDetailView.swift').read_text()
badge=(p/'PixelProfileRecadoBadge.swift').read_text()
poll=(p/'PixelChatAttachments.swift').read_text()
shake=(p/'PixelShakeFeedback.swift').read_text()
chat=(p/'ChatView.swift').read_text()
assert 'member.localVisibleRecado' in member and 'PixelProfileRecadoBadge(recado:recado)' in member
assert member.index('PixelProfileRecadoBadge(recado:recado)') < member.index('PixelContactStatusAvatar(chat:member,size:98)')
assert 'PixelDeadlineView(deadline:recado.expiresAt)' in member
assert 'PixelProfileRecadoBadge(recado:recado)' in contact and 'return chat?.localVisibleRecado' in contact
assert 'PixelMemberRecadoLine(recado:member.localVisibleRecado)' in group
assert 'PixelMemberRecadoLine(recado:PixelChatRecado.own' in group
assert 'isPerson,blocked != true,!isUnknownSender' in badge
assert 'contactRecado ?? (id==PixelStore.incomingDemoID ? .demo:nil)' in badge
assert '.lineLimit(4)' in badge and 'GlassEffectContainer(spacing:7)' in badge
assert badge.count('.pixelGlass(Circle(),tint:tint)')==2
assert 'PixelTextEditorFocusScope()' in member and 'PixelTextEditorFocusScope()' in poll
assert 'if !loadedTag{tag=savedTag;loadedTag=true}' in member and 'focused=true' in member
assert 'private enum Field:Hashable{case question,option(UUID)}' in poll
assert '.focused($focusedField,equals:.question)' in poll
assert '.focused($focusedField,equals:.option(option.id))' in poll
assert 'guard !Task.isCancelled,focusedField==nil,!closingMenuOpen' in poll
assert 'focusedField = .option(survivor)' in poll and 'options.removeAll{$0.id==id}' in poll
assert '!controller.textEditorVisible' in shake and 'setTextEditorVisible(token,visible:false)' in shake
assert 'case .poll:closeAttachments(animated:false);showPollAttachment=true' in chat
assert '.contentMargins(.top,creationMemberHeaderHeight,for:.scrollContent)' in group
assert 'PixelAccountScrollTracking(offset:$creationMemberScrollOffset)' in group
assert 'PixelScrollHeaderBackdrop(offset:creationMemberScrollOffset,base:accountSheetBackground)' in group
assert 'group-create-members' in group and 'reader.scrollTo(String(char),anchor:.top)' in group
assert 'AccountPrimaryButton(title:"Cancelar",dark:true)' not in group
assert 'Text("Cancelar").font(.body.weight(.semibold))' in group and 'pixelAdaptiveColor(dark:0xFF453A,light:0xC51E2D)' in group
assert '.pixelGlass(Capsule(),interactive:true)' in group and 'AccountPrimaryButton(title:"Descartar")' in group
print('PASS: profile/member recado and expiry, unified text focus with shake interlock, scroll-driven member header glass, red glass Cancelar.')
