#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
app="build/WindowBadge.app"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
out="$tmp/WindowBadge.app/Contents"
mkdir -p "$out/MacOS" "$out/Resources" build
cp Resources/Info.plist "$out/"
cp -R Resources/{AppIcon.icns,en.lproj,zh-Hans.lproj} LICENSE THIRD-PARTY-NOTICES "$out/Resources/"
target=arm64-apple-macosx27.0
xcrun clang -target "$target" -fobjc-arc -O2 -c Sources/Markers.m -o "$tmp/Markers.o"
xcrun swiftc -O -swift-version 6 -target "$target" -module-cache-path "$tmp/cache" \
  -import-objc-header Sources/Markers.h "$tmp/Markers.o" Sources/main.swift Sources/AXHelpers.swift \
  -o "$out/MacOS/WindowBadge"
codesign --force --sign - "$tmp/WindowBadge.app"
codesign --verify --strict "$tmp/WindowBadge.app"
if [[ -e "$app" ]]; then mv "$app" "$tmp/previous.app"; fi
mv "$tmp/WindowBadge.app" "$app"
echo "$app"
