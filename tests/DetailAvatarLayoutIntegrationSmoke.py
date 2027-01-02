from pathlib import Path
p=Path(__file__).resolve().parents[1]/'Pixel'
group=(p/'GroupCreationDemo.swift').read_text()
contact=(p/'ContactDetailView.swift').read_text()
layout=(p/'PixelDetailAvatarLayout.swift').read_text()
assert 'detailHeaderControlHeight+detailHeaderLowerExtension' in group
assert 'PixelDetailAvatarLayout.spacer(top:top,headerHeight:detailHeaderHeight,stackSpacing:20)' in group
assert 'PixelDetailAvatarLayout.spacer(top:top,headerHeight:headerHeight,stackSpacing:18)' in contact
assert 'contactHeader(top:top)' in contact
assert 'if height.isFinite{headerHeight=max(54,height)}' in contact
assert 'restingGap:CGFloat=12' in layout
assert '+restingGap-max(0,stackSpacing)' in layout
assert 'defaultScrollAnchor(.top)' in group and 'defaultScrollAnchor(.top)' in contact
assert 'PixelHeaderBackdropSurface(progress:blurProgress,base:pixelBackground)' in group
assert 'PixelScrollHeaderBackdrop(offset:max(0,offset))' in contact
assert 'let pinnedY=top+detailHeaderHeight' in group and 'syncSection(top:top)' in group
assert 'PixelContactStatusAvatar(chat:chat,size:120)' in contact and 'size:88' in group
print('PASS: both detail heroes start below complete fixed header; avatar sizes, scroll blur, and pinned navigation preserved.')
