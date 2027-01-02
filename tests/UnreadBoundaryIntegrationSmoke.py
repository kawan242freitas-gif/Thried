from pathlib import Path
p=Path(__file__).resolve().parents[1]/"Pixel"
c=(p/"ChatView.swift").read_text();peek=(p/"ChatPeekDemo.swift").read_text();band=(p/"PixelUnreadMessageBand.swift").read_text();policy=(p/"PixelUnreadBoundary.swift").read_text()
assert "messages.reversed().lazy.filter{!$0.mine}.prefix(unread).map(\\.id)" in band
assert "guard unread>0,manuallyUnread != true" in band
assert 'Rectangle().fill(.black.opacity(0.24))' in band and '.pixelGlass(Rectangle(),tint:.black.opacity(0.28))' in band
assert '.frame(maxWidth:.infinity,minHeight:30)' in band
assert 'PixelUnreadBoundary.label(count:count)' in band and '.accessibilityAddTraits(.isHeader)' in band
assert 'captureUnreadBoundary();model.activeChatID=id;model.chatScreenVisible=true;model.markRead(id)' in c
assert 'unreadBoundaryOwner==id ? openingUnreadBoundary:chat?.unreadBoundary' in c
assert 'guard unreadBoundaryOwner != id else{return}' in c
assert 'if let target=validInitialHistoryTarget{return .message(target)}' in c and 'if let first=rows.unreadAnchor{return .unread(first)}' in c
assert 'reader.scrollTo("chat.unread.divider",anchor:.center)' in c and '.id("chat.unread.divider")' in c
assert 'anchor=boundary.firstVisible(in:visibleIDs)' in c
assert 'unreadQuantity=boundary.countRemaining(in:visibleIDs)' in c
assert 'if let first=history.unreadIndex{' in c and 'PixelUnreadMessageBand(count:history.unreadQuantity)' in c
assert 'index+1==history.unreadIndex' in c
assert 'ChatSession(id:id,initialMessageID:nil,peek:g)' in peek and 'chat.unreadBoundary' in peek
assert 'PixelUnreadMessageBand(' not in peek and 'PixelChatPeekHistoryPlan' not in peek
assert 'let history=anchoredHistory(scroll,target:target)' in c and 'history.task(id:target)' in c
assert c.count('positionOpening(target,reader:reader)')==2
assert 'markRead' not in peek
assert 'Mensagem não lida: 1' in policy and 'Mensagens não lidas:' in policy
print("PASS: shared full-width glass divider, pre-read snapshot, first incoming anchor, actual counts, long peeks, no read side effect.")
