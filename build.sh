#!/bin/bash
# Builds "FM-1 Emulator.app" next to the firmware folder.
#   ./build.sh [path/to/fm1-live]   (default: the patched engine built from engine/, see README)
set -euo pipefail
cd "$(dirname "$0")"
ROOT="$(cd .. && pwd)"
OUT="$ROOT/FM-1 Emulator.app"
ENGINE="${1:-engine-bin/fm1-live}"
[ -x "$ENGINE" ] || { echo "engine binary not found: $ENGINE (build it first: see README.md)"; exit 1; }

rm -rf "$OUT"
mkdir -p "$OUT/Contents/MacOS" "$OUT/Contents/Helpers" "$OUT/Contents/Resources"
swiftc -O -target arm64-apple-macos12.0 -o "$OUT/Contents/MacOS/FM-1 Emulator" Sources/main.swift -framework Cocoa
cp "$ENGINE" "$OUT/Contents/Helpers/fm1-live"
cp Info.plist "$OUT/Contents/Info.plist"
cp Resources/AppIcon.icns "$OUT/Contents/Resources/AppIcon.icns"
cp ../source/fm1-emu-master/LICENSE "$OUT/Contents/Resources/LICENSE-fm1-emu.txt" 2>/dev/null || true
xattr -cr "$OUT"
codesign --force --deep -s - "$OUT/Contents/Helpers/fm1-live"
codesign --force --deep -s - "$OUT"
echo "built: $OUT"
