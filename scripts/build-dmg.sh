#!/bin/bash
# Builds the app and packs it into "dist/GitHubStarWatcher-<version>.dmg".
#
# NOTARY_PROFILE  optional notarytool keychain profile; notarizes and staples
#                 the image (requires a Developer ID signature)
set -euo pipefail
cd "$(dirname "$0")/.."

scripts/build-app.sh

dmg="dist/GitHubStarWatcher-$(<VERSION).dmg"
staging="$(mktemp -d)"
trap 'rm -rf "$staging"' EXIT

cp -R "dist/GitHub Star Watcher.app" "$staging/"
ln -s /Applications "$staging/Applications"
rm -f "$dmg"
hdiutil create -quiet -volname "GitHub Star Watcher" -srcfolder "$staging" \
    -fs HFS+ -format UDZO "$dmg"

if [[ -n "${NOTARY_PROFILE:-}" ]]; then
    xcrun notarytool submit "$dmg" --keychain-profile "$NOTARY_PROFILE" --wait
    xcrun stapler staple "$dmg"
fi
echo "Built $dmg"
