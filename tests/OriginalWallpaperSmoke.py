"""Default theme artwork is the approved original landscape, not a demo attachment."""
from pathlib import Path
import hashlib,json
root=Path(__file__).resolve().parents[1]/"Pixel"
asset=root/"Assets.xcassets"/"DesertWallpaper.imageset"
manifest=json.loads((asset/"Contents.json").read_text())
assert manifest["images"][0]["filename"]=="desert.jpg"
photo=(asset/"desert.jpg").read_bytes()
assert hashlib.sha256(photo).hexdigest()=="d0c08066c63de936cf1039b3d7a0cdda47cb61b78087c432aa93c89e64439b36"
assert photo[:2]==b"\xff\xd8" and photo[-2:]==b"\xff\xd9"
assert 'UIImage(named:"DesertWallpaper")' in (root/"AccountAppearance.swift").read_text()
assert 'Image("DemoDesertThumbnail")' in (root/"DemoMediaThumbnail.swift").read_text()
assert (root/"Assets.xcassets"/"DemoDesertThumbnail.imageset"/"desert.jpg").is_file()
print("PASS: approved desert artwork bundled in default wallpaper; demo attachment image kept independent.")

ocean=root/"Assets.xcassets"/"OceanGlassWallpaper.imageset"
assert json.loads((ocean/"Contents.json").read_text())["images"][0]["filename"]=="ocean-glass.jpg"
assert hashlib.sha256((ocean/"ocean-glass.jpg").read_bytes()).hexdigest()=="89e85bd48187ba001030822e92c1ea02f11823fbdfab0f9b1b5b6a6c50a6302d"
assert 'choice == 1,let image=UIImage(named:"OceanGlassWallpaper")' in (root/"AccountAppearance.swift").read_text()
print("PASS: original Ocean Glass wallpaper mapped to choice 1.")

night=root/"Assets.xcassets"/"SilverNightWallpaper.imageset"
assert json.loads((night/"Contents.json").read_text())["images"][0]["filename"]=="silver-night.jpg"
assert hashlib.sha256((night/"silver-night.jpg").read_bytes()).hexdigest()=="5614cc5db66f2f960a87c615626b3e83732288dc66e2eb32d1b43209e9c64c90"
assert 'choice == 2,let image=UIImage(named:"SilverNightWallpaper")' in (root/"AccountAppearance.swift").read_text()
print("PASS: original Silver Night wallpaper mapped to choice 2.")

wallpaper_3=root/"Assets.xcassets"/"EmeraldForestWallpaper.imageset"
assert json.loads((wallpaper_3/"Contents.json").read_text())["images"][0]["filename"]=="emerald-forest.jpg"
assert hashlib.sha256((wallpaper_3/"emerald-forest.jpg").read_bytes()).hexdigest()=="f29c13c2dc9fbaccd179de3f0781525720ba551b16105e8601768571aca0c5c9"
assert 'choice == 3,let image=UIImage(named:"EmeraldForestWallpaper")' in (root/"AccountAppearance.swift").read_text()
print("PASS: original Floresta Esmeralda mapped to choice 3.")

wallpaper_4=root/"Assets.xcassets"/"AmethystWallpaper.imageset"
assert json.loads((wallpaper_4/"Contents.json").read_text())["images"][0]["filename"]=="amethyst.jpg"
assert hashlib.sha256((wallpaper_4/"amethyst.jpg").read_bytes()).hexdigest()=="ebebf69cceefb6651d3a713193600f4246addd21ab693aabba2293f0f6b8f82d"
assert 'choice == 4,let image=UIImage(named:"AmethystWallpaper")' in (root/"AccountAppearance.swift").read_text()
print("PASS: original Ametista mapped to choice 4.")

wallpaper_5=root/"Assets.xcassets"/"CopperTideWallpaper.imageset"
assert json.loads((wallpaper_5/"Contents.json").read_text())["images"][0]["filename"]=="copper-tide.jpg"
assert hashlib.sha256((wallpaper_5/"copper-tide.jpg").read_bytes()).hexdigest()=="b0180468fac2b8d6c7e022e7d8ece5bfd0ece1c9e66086041cb95b12b291044f"
assert 'choice == 5,let image=UIImage(named:"CopperTideWallpaper")' in (root/"AccountAppearance.swift").read_text()
print("PASS: original Maré de Cobre mapped to choice 5.")

wallpaper_6=root/"Assets.xcassets"/"BlueAbyssWallpaper.imageset"
assert json.loads((wallpaper_6/"Contents.json").read_text())["images"][0]["filename"]=="blue-abyss.jpg"
assert hashlib.sha256((wallpaper_6/"blue-abyss.jpg").read_bytes()).hexdigest()=="55ed3100466563848ef359ac5ef42c7f02108619e028011668f42cfc4447df33"
assert 'choice == 6,let image=UIImage(named:"BlueAbyssWallpaper")' in (root/"AccountAppearance.swift").read_text()
print("PASS: original Abismo Azul mapped to choice 6.")

wallpaper_7=root/"Assets.xcassets"/"RainCityWallpaper.imageset"
assert json.loads((wallpaper_7/"Contents.json").read_text())["images"][0]["filename"]=="rain-city.jpg"
assert hashlib.sha256((wallpaper_7/"rain-city.jpg").read_bytes()).hexdigest()=="ffca94e072601efe589bc42c1792bfc1a5bc8210a86f1fbaf71aea4d3305b910"
assert 'choice == 7,let image=UIImage(named:"RainCityWallpaper")' in (root/"AccountAppearance.swift").read_text()
print("PASS: original Cidade de Chuva mapped to choice 7.")

wallpaper_8=root/"Assets.xcassets"/"GoldenValleyWallpaper.imageset"
assert json.loads((wallpaper_8/"Contents.json").read_text())["images"][0]["filename"]=="golden-valley.jpg"
assert hashlib.sha256((wallpaper_8/"golden-valley.jpg").read_bytes()).hexdigest()=="9dfb1d5d290ba1f7bb9f5ae0194147c3a9b47c0bf4eafaf130e0af2cd5e19d9f"
assert 'choice == 8,let image=UIImage(named:"GoldenValleyWallpaper")' in (root/"AccountAppearance.swift").read_text()
print("PASS: original Vale Dourado mapped to choice 8.")

wallpaper_20=root/"Assets.xcassets"/"GraphiteWallpaper.imageset"
assert json.loads((wallpaper_20/"Contents.json").read_text())["images"][0]["filename"]=="graphite.jpg"
assert hashlib.sha256((wallpaper_20/"graphite.jpg").read_bytes()).hexdigest()=="b2fc4a6685e4ee069eece1eec13662f2b43244fdc1c18cb121ab990d80a2dd74"
assert 'choice == 20,let image=UIImage(named:"GraphiteWallpaper")' in (root/"AccountAppearance.swift").read_text()
print("PASS: original Grafite mapped to choice 20.")

wallpaper_21=root/"Assets.xcassets"/"LinenWallpaper.imageset"
assert json.loads((wallpaper_21/"Contents.json").read_text())["images"][0]["filename"]=="linen.jpg"
assert hashlib.sha256((wallpaper_21/"linen.jpg").read_bytes()).hexdigest()=="2ec05697343fd2668b3a02587a4f9f6ff614177b9306ad5016e94e33dae41240"
assert 'choice == 21,let image=UIImage(named:"LinenWallpaper")' in (root/"AccountAppearance.swift").read_text()
print("PASS: original Linho Natural mapped to choice 21.")

wallpaper_22=root/"Assets.xcassets"/"BrumaWallpaper.imageset"
assert json.loads((wallpaper_22/"Contents.json").read_text())["images"][0]["filename"]=="bruma.jpg"
assert hashlib.sha256((wallpaper_22/"bruma.jpg").read_bytes()).hexdigest()=="9fe503d4a401c75a04fe8cf9e45b93570c37dfef31c3a872448734855fd0a9ec"
assert 'choice == 22,let image=UIImage(named:"BrumaWallpaper")' in (root/"AccountAppearance.swift").read_text()
print("PASS: original Bruma mapped to choice 22.")

wallpaper_23=root/"Assets.xcassets"/"RoseClayWallpaper.imageset"
assert json.loads((wallpaper_23/"Contents.json").read_text())["images"][0]["filename"]=="rose-clay.jpg"
assert hashlib.sha256((wallpaper_23/"rose-clay.jpg").read_bytes()).hexdigest()=="dd4ac8b8696e37b73c49bddb25047c16f4625b5ac5265565c2f2952ade80412f"
assert 'choice == 23,let image=UIImage(named:"RoseClayWallpaper")' in (root/"AccountAppearance.swift").read_text()
print("PASS: original Argila Rosa mapped to choice 23.")

a=(root/"AccountAppearance.swift").read_text()
assert "choice>=30 && choice<100 && !(30..<34).contains(choice)" in a
assert "choice=30+(choice-30+direction+4)%4" in a
assert "isDoodle ? choice-30" in a
print("PASS: Doodle carousel stays in category and approved art has no duplicate generic overlay.")

wallpaper_30=root/"Assets.xcassets"/"ThriedDoodleWallpaper.imageset"
assert json.loads((wallpaper_30/"Contents.json").read_text())["images"][0]["filename"]=="thried-doodle.jpg"
assert hashlib.sha256((wallpaper_30/"thried-doodle.jpg").read_bytes()).hexdigest()=="bb20b254c4b1d1951606a599474bde12ea9c07f6d8c25ab8348929d159397bd0"
assert 'choice == 30,let image=UIImage(named:"ThriedDoodleWallpaper")' in (root/"AccountAppearance.swift").read_text()
print("PASS: original Rabiscos Thried mapped to choice 30.")

wallpaper_31=root/"Assets.xcassets"/"ConfetePastelWallpaper.imageset"
assert json.loads((wallpaper_31/"Contents.json").read_text())["images"][0]["filename"]=="confete-pastel.jpg"
assert hashlib.sha256((wallpaper_31/"confete-pastel.jpg").read_bytes()).hexdigest()=="1b658afb99fb89a2cbeb41be4e3856084c4cd92b8c103e3c8aee40a62decc085"
assert 'choice == 31,let image=UIImage(named:"ConfetePastelWallpaper")' in (root/"AccountAppearance.swift").read_text()
print("PASS: original Confete Pastel mapped to choice 31.")

wallpaper_32=root/"Assets.xcassets"/"CosmosDoodleWallpaper.imageset"
assert json.loads((wallpaper_32/"Contents.json").read_text())["images"][0]["filename"]=="cosmos-doodle.jpg"
assert hashlib.sha256((wallpaper_32/"cosmos-doodle.jpg").read_bytes()).hexdigest()=="13fdcf66c84eb54d7e21adb058dd02edd4122b629cb29d651cf31e929d00c8b0"
assert 'choice == 32,let image=UIImage(named:"CosmosDoodleWallpaper")' in (root/"AccountAppearance.swift").read_text()
print("PASS: original Cosmos de Bolso mapped to choice 32.")

wallpaper_33=root/"Assets.xcassets"/"JardimDoodleWallpaper.imageset"
assert json.loads((wallpaper_33/"Contents.json").read_text())["images"][0]["filename"]=="jardim-doodle.jpg"
assert hashlib.sha256((wallpaper_33/"jardim-doodle.jpg").read_bytes()).hexdigest()=="fcdec7e864a0e56dce475aeb6577900d882dcad38955226ccb7c403e4f63a7c9"
assert 'choice == 33,let image=UIImage(named:"JardimDoodleWallpaper")' in (root/"AccountAppearance.swift").read_text()
print("PASS: original Jardim Encantado mapped to choice 33.")

assert "let pixelSpecialWallpaperIDs=[40,41,42]" in (root/"AccountAppearance.swift").read_text()
for source in ("AccountAppearance.swift","GroupStorageTheme.swift"):
    assert '("Edições especiais",pixelSpecialWallpaperIDs)' in (root/source).read_text()
assert "!pixelSpecialWallpaperIDs.contains(choice){Canvas" in (root/"AccountAppearance.swift").read_text()
print("PASS: special editions use independent approved IDs; no duplicate generic art.")

wallpaper_40=root/"Assets.xcassets"/"HorizonteEspecialWallpaper.imageset"
assert json.loads((wallpaper_40/"Contents.json").read_text())["images"][0]["filename"]=="horizonte-especial.jpg"
assert hashlib.sha256((wallpaper_40/"horizonte-especial.jpg").read_bytes()).hexdigest()=="f1d86e63b766929debafc79fa772c38d0c182a2e0b97420d827ac6706dba671e"
assert 'choice == 40,let image=UIImage(named:"HorizonteEspecialWallpaper")' in (root/"AccountAppearance.swift").read_text()
print("PASS: original Horizonte Impossível mapped to choice 40.")

wallpaper_41=root/"Assets.xcassets"/"OrbitaEspecialWallpaper.imageset"
assert json.loads((wallpaper_41/"Contents.json").read_text())["images"][0]["filename"]=="orbita-especial.jpg"
assert hashlib.sha256((wallpaper_41/"orbita-especial.jpg").read_bytes()).hexdigest()=="469d51d9f6d897fe682057118a36390cf1aaa5b5568a3dc09b02715756211c5d"
assert 'choice == 41,let image=UIImage(named:"OrbitaEspecialWallpaper")' in (root/"AccountAppearance.swift").read_text()
print("PASS: original Órbita de Vidro mapped to choice 41.")

wallpaper_42=root/"Assets.xcassets"/"PetalaEspecialWallpaper.imageset"
assert json.loads((wallpaper_42/"Contents.json").read_text())["images"][0]["filename"]=="petala-especial.jpg"
assert hashlib.sha256((wallpaper_42/"petala-especial.jpg").read_bytes()).hexdigest()=="1ab0fbafb649799fbe2684a5ee07f5a220619d452561047e54da2a46647f4556"
assert 'choice == 42,let image=UIImage(named:"PetalaEspecialWallpaper")' in (root/"AccountAppearance.swift").read_text()
print("PASS: original Pérola de Pétalas mapped to choice 42.")
