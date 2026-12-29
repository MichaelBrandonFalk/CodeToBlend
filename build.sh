#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
version=$(cat VERSION)
app="dist/Code To Blend.app"
bundle="$app/Contents"
mkdir -p .build/AppIcon.iconset dist "$bundle/MacOS" "$bundle/Resources"
export CLANG_MODULE_CACHE_PATH="$PWD/.build/cache"
swift -module-cache-path "$CLANG_MODULE_CACHE_PATH" Icon.swift .build/icon.png
for size in 16 32 128 256 512; do
  sips -z "$size" "$size" .build/icon.png --out ".build/AppIcon.iconset/icon_${size}x${size}.png" >/dev/null
  sips -z "$((size*2))" "$((size*2))" .build/icon.png --out ".build/AppIcon.iconset/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns .build/AppIcon.iconset -o "$bundle/Resources/AppIcon.icns"
mkdir -p .build/extension
cp Resources/Connect.py .build/extension/__init__.py
cp blender_manifest.toml .build/extension/
extension="Code-To-Blend-Connector-$version.zip"
(cd .build/extension && zip -q -X "../../dist/$extension" blender_manifest.toml __init__.py)
cp "dist/$extension" "$bundle/Resources/Connector.zip"
cp Resources/*.py Resources/*.png "$bundle/Resources/"
cp Info.plist "$bundle/"
plutil -replace CFBundleShortVersionString -string "$version" "$bundle/Info.plist"
for arch in arm64 x86_64; do
  swiftc -O -swift-version 5 -parse-as-library -module-cache-path "$CLANG_MODULE_CACHE_PATH" -target "$arch-apple-macos14.0" Sources/*.swift -o ".build/$arch"
done
lipo -create .build/arm64 .build/x86_64 -output "$bundle/MacOS/code-to-blend"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
archive="Code-To-Blend-$version-macOS-universal.zip"
ditto -c -k --keepParent --norsrc "$app" "dist/$archive"
(cd dist && shasum -a 256 "$archive" "$extension" > SHA256SUMS.txt)
