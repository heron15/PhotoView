#!/bin/bash
# Publishes the version in Info.plist as a GitHub release with PhotoView.dmg.
# Raise CFBundleShortVersionString, describe the version in CHANGELOG.md, commit and push first.
# Afterwards it points the Homebrew cask at the new version and pushes that as its own commit.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root"
version="$(plutil -extract CFBundleShortVersionString raw Resources/Info.plist)"

notes="$(awk -v title="## $version" '$0 == title { found = 1; next } /^## / { found = 0 } found' CHANGELOG.md)"
[ -n "$notes" ] || { echo "Describe $version in CHANGELOG.md first." >&2; exit 1; }
[ -z "$(git status --porcelain)" ] || { echo "Commit your changes first." >&2; exit 1; }
git fetch --quiet origin
[ "$(git rev-parse HEAD)" = "$(git rev-parse origin/main)" ] || { echo "HEAD must match origin/main. Push or pull first." >&2; exit 1; }

scripts/test.sh

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
# Signed without a certificate, because a development certificate would publish your email address.
SIGN_IDENTITY=- OUTPUT_DIR="$work" scripts/make-dmg.sh
# The name stays the same so that the "latest" download link always works.
mv "$work/PhotoView-$version.dmg" "$work/PhotoView.dmg"
gh release create "v$version" "$work/PhotoView.dmg" --target "$(git rev-parse HEAD)" --title "PhotoView $version" --notes "$notes"

# Homebrew checks the disk image against this number, so the cask follows every release.
sum="$(shasum -a 256 "$work/PhotoView.dmg" | cut -d' ' -f1)"
sed -i '' -e "s/^  version \".*\"/  version \"$version\"/" -e "s/^  sha256 \".*\"/  sha256 \"$sum\"/" Casks/photoview.rb
if [ -n "$(git status --porcelain Casks/photoview.rb)" ]; then
    git commit --quiet -m "Update the Homebrew cask to $version" Casks/photoview.rb
    git push --quiet origin HEAD:main
fi
