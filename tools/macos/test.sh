#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
out=build/macos
mkdir -p "$out/cache" "$out/tests"
python3 -I tools/macos/prepare.py "$out/Resources"
xcrun swiftc -swift-version 5 -target "$(uname -m)-apple-macosx13.0" \
  -module-cache-path "$out/cache" tools/macos/Core/*.swift tools/macos/App/LensReview.swift \
  tools/macos/Tests/*.swift -o "$out/tests/EA9Tests"
"$out/tests/EA9Tests" "$out/Resources" "$out/tests"
python3 -I tools/macos/Tests/compare.py "$out/Resources" "$out/tests"
