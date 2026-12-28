#!/bin/bash
# 打包 Brew Services:构建 release -> 组装 .app -> 生成图标 -> 签名 -> 制作 DMG
set -euo pipefail
cd "$(dirname "$0")/.."

APP_NAME="BrewServices"
DISPLAY_NAME="Brew Services"
BUNDLE_ID="com.muke.brewservices"
VERSION="1.0.0"
BIN=".build/arm64-apple-macosx/release/BrewServicesApp"
APP_DIR="dist/${APP_NAME}.app"
PYTHON="${PYTHON:-python3}"

echo "==> 构建 release"
swift build -c release
test -f "$BIN" || { echo "未找到构建产物 $BIN"; exit 1; }

echo "==> 组装 .app"
rm -rf dist
mkdir -p "$APP_DIR/Contents/MacOS" "$APP_DIR/Contents/Resources"
cp "$BIN" "$APP_DIR/Contents/MacOS/"

cat > "$APP_DIR/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>${DISPLAY_NAME}</string>
    <key>CFBundleDisplayName</key><string>${DISPLAY_NAME}</string>
    <key>CFBundleIdentifier</key><string>${BUNDLE_ID}</string>
    <key>CFBundleExecutable</key><string>BrewServicesApp</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>${VERSION}</string>
    <key>CFBundleVersion</key><string>1</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>LSUIElement</key><true/>
    <key>LSMinimumSystemVersion</key><string>13.0</string>
    <key>NSHighResolutionCapable</key><true/>
    <key>NSHumanReadableCopyright</key><string>© 2026 muke</string>
</dict>
</plist>
PLIST

echo "==> 生成图标"
"$PYTHON" scripts/make_icon.py dist/AppIcon.iconset
iconutil -c icns dist/AppIcon.iconset -o "$APP_DIR/Contents/Resources/AppIcon.icns"
rm -rf dist/AppIcon.iconset

echo "==> 签名(Ad-Hoc)"
codesign --force --sign - "$APP_DIR"

echo "==> 制作 DMG"
mkdir -p dist/dmg
cp -R "$APP_DIR" dist/dmg/
ln -sf /Applications dist/dmg/Applications
hdiutil create -volname "$DISPLAY_NAME" -srcfolder dist/dmg -ov -format UDZO "dist/${APP_NAME}-${VERSION}.dmg"
rm -rf dist/dmg

echo "==> 完成: dist/${APP_NAME}-${VERSION}.dmg"