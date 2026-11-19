#!/bin/bash
set -e

echo "🔨 Building Otence Arc (Universal Binary: Apple Silicon + Intel)..."
swift build -c release --product DiskSweepApp --arch arm64 --arch x86_64

APP_DIR="build/Otence Arc.app"
CONTENTS_DIR="$APP_DIR/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"

echo "📦 Assembling $APP_DIR..."
rm -rf "$APP_DIR"
mkdir -p "$MACOS_DIR"
mkdir -p "$RESOURCES_DIR"

# Copy universal binary (supports both Intel x86_64 and Apple Silicon arm64)
if [ -f ".build/out/Products/Release/DiskSweepApp" ]; then
    cp ".build/out/Products/Release/DiskSweepApp" "$MACOS_DIR/OtenceArc"
elif [ -f ".build/apple/Products/Release/DiskSweepApp" ]; then
    cp ".build/apple/Products/Release/DiskSweepApp" "$MACOS_DIR/OtenceArc"
else
    cp ".build/release/DiskSweepApp" "$MACOS_DIR/OtenceArc"
fi
chmod +x "$MACOS_DIR/OtenceArc"

# Copy icons & logo assets
if [ -f "assets/AppIcon.icns" ]; then
    cp "assets/AppIcon.icns" "$RESOURCES_DIR/AppIcon.icns"
fi
if [ -f "assets/logo.png" ]; then
    cp "assets/logo.png" "$RESOURCES_DIR/AppLogo.png"
fi

# Generate Info.plist
cat <<EOF > "$CONTENTS_DIR/Info.plist"
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key>
    <string>OtenceArc</string>
    <key>CFBundleIdentifier</key>
    <string>com.otence.arc</string>
    <key>CFBundleName</key>
    <string>Otence Arc</string>
    <key>CFBundleDisplayName</key>
    <string>Otence Arc</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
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

# Maintain DiskSweep.app symlink for backwards compatibility
rm -rf "build/DiskSweep.app"
ln -sf "Otence Arc.app" "build/DiskSweep.app"

echo "✅ Otence Arc successfully built at $APP_DIR!"
echo "   To launch: open \"$APP_DIR\""
