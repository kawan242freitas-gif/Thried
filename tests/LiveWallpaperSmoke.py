"""Approved Live catalog, packaged silent video, poster fallback and lifecycle."""
from pathlib import Path
import json,re,struct,hashlib
base=Path(__file__).resolve().parents[1]
p=base/"Pixel"
live=(p/"PixelLiveWallpaper.swift").read_text()
appearance=(p/"AccountAppearance.swift").read_text()
group=(p/"GroupStorageTheme.swift").read_text()
chat=(p/"ChatView.swift").read_text()
entries=re.findall(r'\.init\(id:(\d+),poster:"([^"]+)",resource:"([^"]+)"\)',live)
assert entries and all(10<=int(i)<=19 for i,_,_ in entries)
assert len({i for i,_,_ in entries})==len(entries)
for i,poster,resource in entries:
    asset=p/"Assets.xcassets"/(poster+".imageset")
    manifest=json.loads((asset/"Contents.json").read_text())
    assert (asset/manifest["images"][0]["filename"]).is_file()
    video=(p/"LiveWallpapers"/(resource+".mp4")).read_bytes()
    assert video[4:8]==b"ftyp" and b"moov" in video and b"mdat" in video
    assert b"avc1" in video and b"soun" not in video
    assert len(video)<5_000_000
assert 'buildPhase: resources' in (base/"project.yml").read_text()
assert 'path: Pixel/LiveWallpapers' in (base/"project.yml").read_text()
assert 'AVPlayerLooper(player:queue,templateItem:AVPlayerItem(url:url))' in live
assert 'queue.isMuted=true' in live and 'queue.volume=0' in live
assert 'scenePhase == .active' in live and '!reduceMotion' in live
assert 'window == nil{player?.pause()}' in live and 'view.releasePlayer()' in live
assert 'Image(entry.poster)' in live and 'animate && !reduceMotion && visible' in live
assert 'var animateLive:Bool=false' in appearance and 'entry(for:choice)' in appearance
assert 'parallax:!isPeek && wallpaperParallax,animateLive:!isPeek)' in chat and 'parallax:parallax,animateLive:true)' in appearance
assert appearance.count('("Live",PixelLiveWallpaperCatalog.ids)')==2
assert group.count('("Live",PixelLiveWallpaperCatalog.ids)')==2
assert 'PixelLiveWallpaperCatalog.adjacent(choice,direction:direction)' in appearance
print(f"PASS: {len(entries)} approved silent Live loop(s), valid distinct IDs, posters, resources and playback lifecycle.")
