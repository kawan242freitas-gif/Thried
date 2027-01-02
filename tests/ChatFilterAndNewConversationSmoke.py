"""Integration contract: stabilize the chat list and pin a live-blur sheet header."""
from pathlib import Path
root=Path(__file__).resolve().parents[1]/"Pixel"
chat=(root/"RootView.swift").read_text()
reveal=chat.split("private var filterReveal:some View{",1)[1].split("private var expandedFilterList:",1)[0]
assert "PixelChatFilterRevealLayout(progress:expanded ? 1:0)" in reveal
assert ".clipped()" in reveal and ".allowsHitTesting(expanded)" in reveal
assert ".accessibilityHidden(!expanded)" in reveal and ".animation(" in reveal
layout=chat.split("private struct PixelChatFilterRevealLayout:",1)[1].split("struct ChatsView: View {",1)[0]
assert "var animatableData:CGFloat" in layout
assert "size.height*min(1,max(0,progress))" in layout
assert "height:size.height" in layout
rows=chat.split("private var chatListRows:",1)[1].split("private func selectableRow",1)[0]
assert "ForEach(chats.prefix(24))" in rows and "ForEach(chats.dropFirst(24))" in rows
assert "VStack(spacing:0)" in rows and ".transition(.identity)" in rows
for a,b in [("private func selectFilter", "private var selectedFilterName"),("private var titleFilterButton","private var filterReveal")]:
    assert "withAnimation" not in chat.split(a,1)[1].split(b,1)[0]
assert "if expanded && offset>1" in chat
assert 'withTransaction(transaction){reader.scrollTo("full",anchor:.top)}' in chat
assert 'PixelCollapsingSearchBar(offset:filtersExpanded ? 0:offset)' in chat
sheet=(root/"NewConversationView.swift").read_text()
assert 'Color.clear.frame(height:0)' in sheet
assert 'Color.clear.frame(height:headerHeight)' not in sheet
assert '.safeAreaInset(edge:.top,spacing:headerGap)' in sheet
assert 'private let headerGap:CGFloat=12' in sheet
assert 'PixelAccountScrollTracking(offset:$scrollOffset)' in sheet
assert 'fixedHeader\n                            .background{PixelScrollHeaderBackdrop(offset:scrollOffset,base:pixelSurface(0.09))}' in sheet
assert '.onGeometryChange(for:CGFloat.self)' in sheet and '.padding(.top,headerHeight+headerGap)' in sheet
assert 'PixelNewConversationHeaderHeightKey' not in sheet
assert 'reader.scrollTo(c.id,anchor:.top)' in sheet
for action in ['Novo grupo','Novo contato','Nova transmissão','Novo evento']:
    assert action in sheet
assert 'onChoose(c.id);dismiss()' in sheet and 'PixelSearchField(text:$search' in sheet
print("PASS: isolated filter reveal, stable row identities, pinned scroll-reactive sheet header and alphabet navigation.")
