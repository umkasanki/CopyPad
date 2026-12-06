#!/bin/sh
# Renders the app icon and writes every size into the asset catalog.
#     scripts/build-app-icon.sh
set -eu
cd "$(dirname "$0")/.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
swiftc scripts/make-app-icon.swift -o "$work/make-app-icon"
"$work/make-app-icon" "$work/icon_1024.png"
set_dir=Sources/CopyPad/Assets.xcassets/AppIcon.appiconset
for size in 16 32 64 128 256 512 1024; do
    sips -z "$size" "$size" "$work/icon_1024.png" --out "$set_dir/AppIcon$size.png" >/dev/null
done
echo "Icon written to $set_dir"
