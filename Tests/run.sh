#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
ditto build/WindowBadge.app "$tmp/Smoke.app"
sed '/^let app = NSApplication.shared/,$d' Sources/main.swift > "$tmp/main.swift"
cat Tests/Smoke.swift >> "$tmp/main.swift"
target=arm64-apple-macosx27.0
xcrun clang -target "$target" -fobjc-arc -O2 -c Sources/Markers.m -o "$tmp/Markers.o"
bin="$tmp/Smoke.app/Contents/MacOS/WindowBadge"
xcrun swiftc -swift-version 6 -target "$target" -module-cache-path "$tmp/cache" \
  -import-objc-header Sources/Markers.h "$tmp/Markers.o" "$tmp/main.swift" Sources/AXHelpers.swift -o "$bin"
codesign --force --sign - "$tmp/Smoke.app"
"$bin" -AppleLanguages '(en)'
"$bin" --zh -AppleLanguages '(zh-Hans)'
