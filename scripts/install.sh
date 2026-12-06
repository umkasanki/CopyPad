#!/bin/sh
# Builds CopyPad in Release, signs it ad hoc and copies it to /Applications
# (SPEC 5: local install, no App Store, no notarization).
#     scripts/install.sh            # installs to /Applications
#     DEST=~/Applications scripts/install.sh
set -eu
cd "$(dirname "$0")/.."
dest=${DEST:-/Applications}

xcodegen generate >/dev/null
xcodebuild -project CopyPad.xcodeproj -scheme CopyPad -configuration Release \
    -destination 'generic/platform=macOS' -derivedDataPath build/release \
    build -quiet
app=build/release/Build/Products/Release/CopyPad.app

# Ad hoc signature over the whole bundle, framework included.
codesign --force --deep --sign - "$app"
codesign --verify --deep --strict "$app"

# A running copy keeps the old files open: quit it first (it saves its page).
osascript -e 'tell application id "local.copypad.CopyPad" to quit' 2>/dev/null || true
sleep 1

rm -rf "$dest/CopyPad.app"
ditto "$app" "$dest/CopyPad.app"
echo "Installed $dest/CopyPad.app"
