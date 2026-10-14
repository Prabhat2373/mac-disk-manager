#!/bin/bash
set -e

echo "🔨 Building DiskSweep (Release)..."
swift build -c release --product DiskSweepApp

APP_DIR="build/DiskSweep.app"
CONTENTS_DIR="$APP_DIR/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"

echo "📦 Assembling $APP_DIR..."
rm -rf "$APP_DIR"
mkdir -p "$MACOS_DIR"
mkdir -p "$RESOURCES_DIR"

# Copy binary
cp ".build/release/DiskSweepApp" "$MACOS_DIR/DiskSweep"
chmod +x "$MACOS_DIR/DiskSweep"

# Generate Info.plist
cat <<EOF > "$CONTENTS_DIR/Info.plist"
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key>
    <string>DiskSweep</string>
    <key>CFBundleIdentifier</key>
    <string>com.disksweep.app</string>
    <key>CFBundleName</key>
    <string>DiskSweep</string>
    <key>CFBundleDisplayName</key>
    <string>DiskSweep</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0.0</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSMinimumSystemVersion</key>
    <string>13.0</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSSupportsAutomaticGraphicsSwitching</key>
    <true/>
</dict>
</plist>
EOF

echo "✅ DiskSweep.app successfully built at $APP_DIR!"
echo "   To launch: open $APP_DIR"
