#!/bin/bash
# Builds TypeVoice.app next to this script. Apple Silicon only: Apple's on-device models need it.
set -euo pipefail
cd "$(dirname "$0")"

swift build -c release --arch arm64

APP=TypeVoice.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp "$(swift build -c release --arch arm64 --show-bin-path)/TypeVoice" "$APP/Contents/MacOS/"
cp Info.plist "$APP/Contents/"
mkdir -p "$APP/Contents/Resources"
cp AppIcon.icns "$APP/Contents/Resources/"
IDENTITY="TypeVoice Local Signing"
if security find-certificate -c "$IDENTITY" >/dev/null 2>&1; then
    # Stable identity: macOS keeps TypeVoice's permissions across rebuilds.
    codesign --force --options runtime --entitlements TypeVoice.entitlements --sign "$IDENTITY" "$APP"
else
    # Ad-hoc fallback: every rebuild loses the permissions. Run ./setup-signing.sh once to fix.
    codesign --force --options runtime --entitlements TypeVoice.entitlements --sign - "$APP"
fi

echo "Built: $(pwd)/$APP"
