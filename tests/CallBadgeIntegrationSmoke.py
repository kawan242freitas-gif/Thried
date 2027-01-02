from pathlib import Path
p=Path(__file__).resolve().parents[1]/"Pixel"
r=(p/"RootView.swift").read_text()
for x in ["@AppStorage(PixelCallBadgeLedger.historyKey)","@AppStorage(PixelCallBadgeLedger.seenKey)","PixelCallBadgeLedger.count(history:callHistoryData,seen:seenMissedCallData)","tab == .calls && count>0","if tab == .calls{acknowledgeMissedCalls()}","if selected == .calls{acknowledgeMissedCalls()}","ligações perdidas não vistas","badgeInk:tab == .calls ? ChatColors.foreground"]:
    assert x in r,x
assert 'pixel.calls.history.demo' in (p/"CallsView.swift").read_text()
assert 'hybridChats ? callBadgeInk:(badgeInk ?? Color.black)' in (p/"PixelUnreadIndicators.swift").read_text()
print("PASS: local history badge, native icon, adaptive tint and reset on tab open.")

assert "separatedCallBadge:tab == .calls" in r
assert "PixelCallBadgeGeometry(count:count)" in (p/"PixelUnreadIndicators.swift").read_text()
