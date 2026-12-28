#!/bin/bash
# Builds Tesserae Desk for iPad with development signing and installs it on a paired iPad.
# Atelier's "Install on…" runs it; by hand: xcrun devicectl list devices, then
#
#   iPad/install-device.sh <device-udid>
set -euo pipefail
cd "$(dirname "$0")"
ASC_KEY_SCRIPT="../../../Claude-Codes/DeveloperID/asc-key.sh"
if [ -f "$ASC_KEY_SCRIPT" ]; then
  # shellcheck disable=SC1090
  source "$ASC_KEY_SCRIPT"
else
  XCODE_AUTH=()
fi
DEVICE=${1:?"usage: $0 <device-udid>"}
WORK="${TMPDIR:-/tmp}/tesseraedesk-ipad-device"
if [ -f project.yml ] && command -v xcodegen >/dev/null; then xcodegen generate >/dev/null; fi
echo "▸ Building TesseraeDeskPad for the device…"
xcodebuild -project TesseraeDeskPad.xcodeproj -scheme TesseraeDeskPad -configuration Release -destination "id=$DEVICE" \
  -derivedDataPath "$WORK" -allowProvisioningUpdates ${XCODE_AUTH[@]+"${XCODE_AUTH[@]}"} DEVELOPMENT_TEAM=ADA74ZS6AG build | { grep -E "error:|BUILD (SUCCEEDED|FAILED)" || true; }
APP=$(ls -d "$WORK"/Build/Products/Release-iphoneos/*.app | head -1)
echo "▸ Installing $(basename "$APP")…"
xcrun devicectl device install app --device "$DEVICE" "$APP" | { grep -E "App installed|bundleID|ERROR|error" || true; }
echo "▸ Done: installed on $DEVICE"
