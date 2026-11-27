#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
cd "$SCRIPT_DIR"

BUILD_DIR="$SCRIPT_DIR/build"
RELEASE_DIR="$BUILD_DIR/release"
APP_DIR="$BUILD_DIR/AlbumWall.app"
CONTENTS_DIR="$APP_DIR/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"

echo "Building AlbumWall (release)..."
MODULE_CACHE="/tmp/albumwall-module-cache"
mkdir -p "$MODULE_CACHE" "$RELEASE_DIR"

swiftc -O \
    -module-cache-path "$MODULE_CACHE" \
    -framework AppKit \
    -framework QuartzCore \
    -framework AVFoundation \
    -framework iTunesLibrary \
    -o "$RELEASE_DIR/AlbumWall" \
    "$SCRIPT_DIR/Sources/AlbumWall/"*.swift

rm -rf "$APP_DIR"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"

cp "$RELEASE_DIR/AlbumWall" "$MACOS_DIR/AlbumWall"

echo "Generating AppIcon.icns..."
swift -module-cache-path "$MODULE_CACHE" "$SCRIPT_DIR/generate_icon.swift" "$RESOURCES_DIR/AppIcon.icns" "$BUILD_DIR/AppIcon_1024.png"

cat > "$CONTENTS_DIR/Info.plist" << 'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>zh_CN</string>
    <key>CFBundleExecutable</key>
    <string>AlbumWall</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>com.playground.AlbumWall</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>AlbumWall</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0.0</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSMinimumSystemVersion</key>
    <string>13.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSAppleMusicUsageDescription</key>
    <string>AlbumWall 需要读取您的 Apple Music 曲库以展示专辑封面作为动态桌面背景。</string>
</dict>
</plist>
EOF

codesign --force --deep --sign - "$APP_DIR"

echo "Done! App bundle created at: $APP_DIR"
echo "Run with: open \"$APP_DIR\""
