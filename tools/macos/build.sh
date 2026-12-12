#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
out=build/macos
app="$out/EA9 Updater.app"
resources="$app/Contents/Resources"
arch=$(uname -m)
mkdir -p "$out/cache" "$app/Contents/MacOS" "$resources" "$out/EA9.iconset"
python3 -I tools/macos/prepare.py "$resources"
cp tools/macos/Info.plist "$app/Contents/Info.plist"
xcrun swift -module-cache-path "$out/cache" tools/macos/Icon.swift "$out/EA9.iconset"
iconutil -c icns "$out/EA9.iconset" -o "$resources/EA9.icns"
xcrun swiftc -O -swift-version 5 -target "$arch-apple-macosx13.0" \
  -module-cache-path "$out/cache" tools/macos/Core/*.swift tools/macos/App/*.swift \
  -o "$app/Contents/MacOS/EA9Updater"
codesign --force --sign - "$app"
codesign --verify --strict --verbose=2 "$app"
ditto -c -k --keepParent "$app" "$out/EA9-Updater-$arch.zip"
echo "Built $app and $out/EA9-Updater-$arch.zip"
