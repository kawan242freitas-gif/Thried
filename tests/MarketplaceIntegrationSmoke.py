"""Static checks of removed community features and local seller route."""
from pathlib import Path
p=Path(__file__).resolve().parents[1]/"Pixel"
assert not (p/"CommunityViews.swift").exists()
all_swift="\n".join(f.read_text() for f in p.glob("*.swift"))
for needle in ["CommunitiesView()", "GroupAddToCommunityFlow(", "CommunitiesCreationEntry()", 'Nova comunidade', 'Adicionar grupo a comunidade', 'NavCommunities']:
    assert needle not in all_swift, needle
root=(p/"RootView.swift").read_text()
assert 'tabLabel("Marketplace", .marketplace' in root
assert 'PixelMarketplaceView()' in root
model=(p/"Model.swift").read_text()
assert 'saved.filter { !($0.standard && $0.id == "communities") }' in model
assert "func marketplaceSellerConversation(id: UUID, name: String)" in model
assert "blockedDeletedContacts" in model
route=(p/"PixelMarketplaceView.swift").read_text()
assert "ChatView(id: id)" in route
assert "marketplaceSellerConversation" in route
assert "Conversar com vendedor" in route
assert "Publicar anúncio" in route
assert "store.publish(" in route and "store.edit(" in route
assert all((p/"Assets.xcassets"/f"MarketplaceDemo{i}.imageset"/"photo.jpg").exists() for i in range(4))
assert "não processa pagamentos" in route
print("PASS: marketplace tab, former community actions removed, local seller DM, listing editor and sample assets.")
