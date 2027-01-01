"""Static integration checks of root-only, selected-tab early-return hooks."""
from pathlib import Path
p=Path(__file__).resolve().parents[1]/"Pixel"
relay=(p/"PixelRootTabBarIntent.swift").read_text()
assert "transition.viewController(forKey:.to) === root" in relay
assert "PixelTabBarIntent.selected(nav:nav,tab:tab)" in relay
assert "finishReturn(id:id,nav:nav,tab:tab,cancelled:true)" in relay
assert "PixelTabBarIntent.setHidden(false,tab:tab)\n            publishReturn(true)" in relay
assert "self?.setDepth(ctx.isCancelled)" in relay
for file in ["AccountView.swift","CallsView.swift","UpdatesView.swift","PixelMarketplaceView.swift"]:
    source=(p/file).read_text()
    assert "PixelAccountTabBarAnchor(" in source and "rootReturning" in source, file
chat=(p/"PixelNavbarTransition.swift").read_text()
assert "let model,model.chatScreenVisible || openingChat" not in chat
assert "PixelTabBarIntent.setHidden(false,tab:tab)" in chat
assert "coordinator.notifyWhenInteractionChanges" in chat
market=(p/"PixelMarketplaceView.swift").read_text()
assert market.count("PixelScrollHeaderBackdrop(offset:")>=2
assert "PixelMarketplaceScrollState()" in market and "searchStripHeight" in market
print("PASS: selected-tab lifecycle, root depth, cancelled returns and two Marketplace blur surfaces.")
