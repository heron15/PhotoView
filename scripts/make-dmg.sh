#!/bin/bash
# Builds PhotoView.app and packs it into dist/PhotoView-<version>.dmg. Does not install anything.
# Accepts the same settings as build-app.sh, and:
#   ARCHIVE  also write the same app as a zip file to this path
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
output="${OUTPUT_DIR:-$root/dist}"
version="$(plutil -extract CFBundleShortVersionString raw "$root/Resources/Info.plist")"
image="$output/PhotoView-$version.dmg"

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

OUTPUT_DIR="$work" "$root/scripts/build-app.sh"
if [ -n "${ARCHIVE:-}" ]; then ditto -c -k --sequesterRsrc --keepParent "$work/PhotoView.app" "$ARCHIVE"; fi
ln -s /Applications "$work/Applications"

mkdir -p "$output"
hdiutil create -quiet -ov -volname PhotoView -srcfolder "$work" -fs HFS+ -format UDZO "$image"
hdiutil verify -quiet "$image"
echo "Created $image"
