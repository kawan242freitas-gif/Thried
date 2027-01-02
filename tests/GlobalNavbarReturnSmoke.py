"""Selected root integration and the real Swift return callbacks on a test host."""
from pathlib import Path
import shutil
import subprocess
import tempfile

tests = Path(__file__).resolve().parent
p = tests.parent / "Pixel"
relay = (p / "PixelRootTabBarIntent.swift").read_text()
chat = (p / "PixelNavbarTransition.swift").read_text()
root = (p / "RootView.swift").read_text()
assert "transition.viewController(forKey:.to) === root" in relay
assert "PixelTabBarIntent.selected(nav:nav,tab:tab)" in relay
assert "coordinator.viewController(forKey:.to) === root" in chat
assert "routeActive:goTo != nil || showGlobalSearch || showLockedFolder" in root
assert "model.chatScreenVisible ||" not in chat
assert "animateAlongsideTransition(in:tab.view" in relay
assert "notifyWhenInteractionChanges" not in relay + chat
assert "PixelTabBarReturn.begin(" in relay and "PixelTabBarReturn.begin(" in chat
assert "UITabBar()" not in relay + chat
for file in ["AccountView.swift","CallsView.swift","UpdatesView.swift","PixelMarketplaceView.swift"]:
    source = (p / file).read_text()
    assert "PixelAccountTabBarAnchor(" in source and "rootReturning" in source, file
market = (p / "PixelMarketplaceView.swift").read_text()
assert market.count("PixelScrollHeaderBackdrop(offset:") >= 2
assert "PixelMarketplaceScrollState()" in market and "searchStripHeight" in market
print("PASS: five selected roots, global routes, native tab bar and Marketplace blur.")

# Compile the same production methods on macOS CI or any Swift 5.9+ host.
if shutil.which("swiftc"):
    body = relay[relay.index("@MainActor final class PixelTabBarIntent"):relay.index("// A nested destination")]
    depth = relay[relay.index("@MainActor private struct PixelRootDepthProbe"):]
    chats = chat[chat.index("@MainActor struct PixelNavbarTransition"):]
    with tempfile.TemporaryDirectory() as d:
        src = Path(d) / "Navbar.swift"
        exe = Path(d) / "NavbarTests"
        src.write_text((tests / "NavbarReturnHarness.swift").read_text() + "\n" + body + depth + chats)
        subprocess.run(["swiftc","-swift-version","5","-parse-as-library",str(src),"-o",str(exe)],check=True)
        subprocess.run([str(exe)],check=True)
else:
    print("Swift unavailable. Only static navbar checks ran.")

