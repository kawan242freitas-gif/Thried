#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
export PATH="$HOME/.cargo/bin:$PATH"
platform="${PLATFORM_NAME:-iphoneos}"
case "$platform" in
  iphoneos) target=aarch64-apple-ios ;;
  iphonesimulator) case "${CURRENT_ARCH:-$(uname -m)}" in x86_64) target=x86_64-apple-ios ;; *) target=aarch64-apple-ios-sim ;; esac ;;
  *) echo "Unsupported platform: $platform" >&2; exit 1 ;;
esac
rustup target add "$target"
export SDKROOT="$(xcrun --sdk "$platform" --show-sdk-path)"
export IPHONEOS_DEPLOYMENT_TARGET="${IPHONEOS_DEPLOYMENT_TARGET:-17.0}"
cargo build --manifest-path core-rust/Cargo.toml --release --target "$target"
mkdir -p "Native/$platform"
cp "core-rust/target/$target/release/libpixel_core.a" "Native/$platform/libpixel_core.a"
