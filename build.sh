#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

APP_VERSION="1.6.7"
APP_NAME="Tesserae Desk"
APP="build/new/${APP_NAME}.app"
FINAL="build/${APP_NAME}.app"
CONTENTS="$APP/Contents"

# Automatic updates (Sparkle). Publishing sets UPDATE_FEED_URL; without it the app never checks for updates.
# The public key matches the signing key in the login keychain: never change it.
FEED_URL="${UPDATE_FEED_URL:-}"
SU_PUBLIC_KEY="m/L6tPS7BhmlSdqiPNFFWtpDJ4tHtggrl4bPiC/UHbk="
UPDATE_KEYS=""
if [ -n "$FEED_URL" ]; then
  UPDATE_KEYS="<key>SUFeedURL</key><string>$FEED_URL</string><key>SUPublicEDKey</key><string>$SU_PUBLIC_KEY</string><key>SUEnableAutomaticChecks</key><true/><key>SUAutomaticallyUpdate</key><true/><key>SUScheduledCheckInterval</key><integer>21600</integer>"
fi

MACOS="$CONTENTS/MacOS"
RESOURCES="$CONTENTS/Resources"

echo "[1/4] Building TesseraeDesk (release)..."
swift build -c release --disable-sandbox

echo "[2/4] Generating AppIcon.icns..."
mkdir -p .build
swift Icon/generate_icon.swift .build/AppIcon.icns

echo "[3/4] Assembling ${APP_NAME}.app in build/new/..."
rm -rf "$APP"
mkdir -p "$MACOS" "$RESOURCES"
cp .build/release/TesseraeDesk "$MACOS/TesseraeDesk"
chmod +x "$MACOS/TesseraeDesk"
cp .build/AppIcon.icns "$RESOURCES/AppIcon.icns"
mkdir -p "$CONTENTS/Frameworks"
ditto .build/release/Sparkle.framework "$CONTENTS/Frameworks/Sparkle.framework"
install_name_tool -add_rpath @executable_path/../Frameworks "$MACOS/TesseraeDesk" 2>/dev/null || true

cat > "$CONTENTS/Info.plist" << EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleDisplayName</key>
    <string>Tesserae Desk</string>
    <key>CFBundleExecutable</key>
    <string>TesseraeDesk</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>com.franky.tesseraedesk</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>Tesserae Desk</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>${APP_VERSION}</string>
    <key>CFBundleVersion</key>
    <string>${APP_VERSION}</string>
    <key>LSApplicationCategoryType</key>
    <string>public.app-category.utilities</string>
    <key>LSMinimumSystemVersion</key>
    <string>26.0</string>
    <key>NSAppTransportSecurity</key>
    <dict>
        <key>NSAllowsLocalNetworking</key>
        <true/>
    </dict>
    <key>NSLocalNetworkUsageDescription</key>
    <string>Tesserae Desk scans your local network to help you discover your Tesserae server.</string>
    <key>NSBonjourServices</key>
    <array>
        <string>_http._tcp</string>
    </array>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSPrincipalClass</key>
    <string>NSApplication</string>
    ${UPDATE_KEYS}
</dict>
</plist>
EOF

echo "[4/4] Signing and installing ${FINAL}..."
SIGN_ID=$(security find-identity -v -p codesigning 2>/dev/null | awk '/Developer ID Application/ && !found++ {print $2}')
# Sparkle's helpers are signed first, inside out, then the app.
SPARKLE_B="$CONTENTS/Frameworks/Sparkle.framework/Versions/B"
if [ -n "$SIGN_ID" ]; then
  for part in "$SPARKLE_B"/XPCServices/*.xpc "$SPARKLE_B/Autoupdate" "$SPARKLE_B/Updater.app" "$CONTENTS/Frameworks/Sparkle.framework"; do
    codesign --force --options runtime --timestamp --preserve-metadata=entitlements --sign "$SIGN_ID" "$part"
  done
  codesign --force --options runtime --timestamp --sign "$SIGN_ID" "$APP"
else
  codesign --force --deep --sign - "$APP"
fi
mkdir -p build && rm -rf "$FINAL" && mv "$APP" "$FINAL"
