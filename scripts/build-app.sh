#!/bin/bash
# Builds PhotoView.app. Does not install or launch it.
#
#   OUTPUT_DIR     where the app is written (default: dist)
#   SCRATCH_DIR    Swift build folder (default: .build)
#   SIGN_IDENTITY  codesign identity. Default: the release certificate in ~/.config/photoview/signing.p12
#                  (or the file named by PHOTOVIEW_CERTIFICATE), else your first Apple Development
#                  certificate, or "-" (no certificate) if you have none. With "-", macOS asks for
#                  folder permissions again after every rebuild.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
output="${OUTPUT_DIR:-$root/dist}"
scratch="${SCRATCH_DIR:-$root/.build}"
app="$output/PhotoView.app"

identity="${SIGN_IDENTITY:-}"
certificate="${PHOTOVIEW_CERTIFICATE:-$HOME/.config/photoview/signing.p12}"
sign=(codesign --force --options runtime)
if [ -z "$identity" ] && [ -f "$certificate" ]; then
    # A keychain that only exists while this runs, so your own ones stay as they are and nothing asks for a password.
    keys="$(mktemp -d)"
    keychain="$keys/signing.keychain-db"
    trap 'security delete-keychain "$keychain" 2>/dev/null || true; rm -rf "$keys"' EXIT
    security create-keychain -p photoview "$keychain"
    security set-keychain-settings "$keychain"
    security unlock-keychain -p photoview "$keychain"
    security import "$certificate" -k "$keychain" -P "${PHOTOVIEW_CERTIFICATE_PASSWORD:-maccare}" -T /usr/bin/codesign > /dev/null
    security set-key-partition-list -S apple-tool:,apple: -s -k photoview "$keychain" > /dev/null
    identity="$(security find-identity -p codesigning "$keychain" | awk '/"/ { print $2; exit }')"
    [ -n "$identity" ] || { echo "$certificate holds no certificate for signing." >&2; exit 1; }
    sign+=(--keychain "$keychain")
elif [ -z "$identity" ]; then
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

"${sign[@]}" --sign "${identity:--}" "$app"
codesign --verify --strict "$app"
echo "Built $app"
