#!/bin/bash
# ビルドして、build/WiFiPriority.app を作る（署名はこの Mac だけで使うアドホック署名）
set -euo pipefail
cd "$(dirname "$0")"
swift build -c release
APP=build/WiFiPriority.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp .build/release/WiFiPriority "$APP/Contents/MacOS/"
cp Info.plist "$APP/Contents/"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"   # 元の絵は Resources/icon.svg
codesign --force --sign - "$APP"
echo "built: $PWD/$APP"
