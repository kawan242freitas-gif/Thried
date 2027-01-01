#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ "$(uname -s)" != Darwin ]]; then echo 'Requer macOS com Xcode e SDK iOS.' >&2; exit 1; fi
command -v xcodegen >/dev/null || { echo 'Instale XcodeGen antes de continuar.' >&2; exit 1; }
command -v cargo >/dev/null || { echo 'Instale Rust/Cargo antes de continuar.' >&2; exit 1; }
xcodegen generate
xcodebuild -project PixelMessengerIOS.xcodeproj -scheme PixelMessenger -configuration Release -sdk iphoneos -destination 'generic/platform=iOS' -derivedDataPath build CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO ENABLE_USER_SCRIPT_SANDBOXING=NO build
app="build/Build/Products/Release-iphoneos/PixelMessenger.app"
[[ -f "$app/Info.plist" && -f "$app/PixelMessenger" ]]
mkdir -p dist/Payload
rm -rf dist/Payload/PixelMessenger.app
cp -R "$app" dist/Payload/
(cd dist && rm -f PixelMessenger-unsigned.ipa && /usr/bin/zip -qry PixelMessenger-unsigned.ipa Payload)
echo 'dist/PixelMessenger-unsigned.ipa — necessita assinatura/provisionamento antes da instalação.'
