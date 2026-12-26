#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

TARGET="x86_64-apple-darwin"
APP="$ROOT/build/MacDosEmu.app"
CONTENTS="$APP/Contents"

command -v swiftc >/dev/null 2>&1 || { echo "error: swiftc is required (install Xcode Command Line Tools)." >&2; exit 1; }
command -v cargo >/dev/null 2>&1 || { echo "error: Rust/Cargo is required." >&2; exit 1; }
command -v sips >/dev/null 2>&1 || { echo "error: sips is required to create the .icns icon." >&2; exit 1; }

rustup target add "$TARGET"
cargo test --manifest-path core-rust/Cargo.toml
cargo build --manifest-path core-rust/Cargo.toml --release --target "$TARGET"

rm -rf "$APP"
mkdir -p "$CONTENTS/MacOS" "$CONTENTS/Resources"
cp Info.plist "$CONTENTS/Info.plist"

swift Sources/MacDosEmu/make-icon.swift "$ROOT/build/AppIcon.iconset"
iconutil -c icns "$ROOT/build/AppIcon.iconset" -o "$CONTENTS/Resources/AppIcon.icns"
plutil -replace CFBundleIconFile -string AppIcon "$CONTENTS/Info.plist"

swiftc -O -target x86_64-apple-macosx10.15 \
  -import-objc-header Sources/MacDosEmu/x8a7.h \
  Sources/MacDosEmu/main.swift \
  -L "core-rust/target/$TARGET/release" -lx8a7_core \
  -framework AppKit \
  -o "$CONTENTS/MacOS/MacDosEmu"

echo "Built: $APP"
