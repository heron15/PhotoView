#!/bin/bash
# Builds PhotoView.app. Does not install or launch it.
#
#   OUTPUT_DIR     where the app is written (default: dist)
#   SCRATCH_DIR    Swift build folder (default: .build)
#   SIGN_IDENTITY  codesign identity. Default: your first Apple Development certificate, or "-"
#                  (signed for this Mac only) if you have none. With "-", macOS asks for folder
#                  permissions again after every rebuild.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
output="${OUTPUT_DIR:-$root/dist}"
scratch="${SCRATCH_DIR:-$root/.build}"
app="$output/PhotoView.app"

identity="${SIGN_IDENTITY:-}"
if [ -z "$identity" ]; then
    identity="$(security find-identity -v -p codesigning | awk '/Apple Development/ { print $2; exit }')"
fi

build=(swift build --package-path "$root" --scratch-path "$scratch" --configuration release --product PhotoView)
"${build[@]}"
binary="$("${build[@]}" --show-bin-path)/PhotoView"

rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$binary" "$app/Contents/MacOS/PhotoView"
cp "$root/Resources/Info.plist" "$app/Contents/Info.plist"
cp "$root/Resources/AppIcon.icns" "$app/Contents/Resources/AppIcon.icns"
cp "$root/Resources/Credits.html" "$app/Contents/Resources/Credits.html"
cp "$root/LICENSE" "$app/Contents/Resources/LICENSE.txt"
cp "$root/NOTICE.md" "$app/Contents/Resources/"
strip -x "$app/Contents/MacOS/PhotoView"

codesign --force --options runtime --sign "${identity:--}" "$app"
codesign --verify --strict "$app"
echo "Built $app"
