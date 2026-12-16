#!/bin/bash
# Builds and signs "dist/GitHub Star Watcher.app".
#
# CONFIGURATION  release (default, universal) or debug (host architecture)
# SIGN_IDENTITY  codesign identity; defaults to Developer ID, then Apple
#                Development, then ad-hoc ("-")
set -euo pipefail
cd "$(dirname "$0")/.."

configuration="${CONFIGURATION:-release}"
version="$(<VERSION)"
app="dist/GitHub Star Watcher.app"

flags=(-c "$configuration" --product GitHubStarWatcher)
if [[ "$configuration" == release ]]; then
    flags+=(--arch arm64 --arch x86_64)
fi
swift build "${flags[@]}"
binary="$(swift build "${flags[@]}" --show-bin-path)/GitHubStarWatcher"

rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$binary" "$app/Contents/MacOS/"
cp -R Resources/AppIcon.icns Resources/*.lproj "$app/Contents/Resources/"
sed "s/__VERSION__/$version/g" Resources/Info.plist > "$app/Contents/Info.plist"
plutil -lint -s "$app/Contents/Info.plist" "$app"/Contents/Resources/*.lproj/*.strings

identity="${SIGN_IDENTITY:-}"
if [[ -z "$identity" ]]; then
    identities="$(security find-identity -v -p codesigning)"
    for kind in "Developer ID Application" "Apple Development"; do
        identity="$(awk -v kind="\"$kind" 'index($0, kind) { print $2; exit }' <<< "$identities")"
        [[ -n "$identity" ]] && break
    done
fi
identity="${identity:--}"
timestamp=--timestamp=none
if security find-identity -v -p codesigning | grep -F -- "$identity" | grep -q "Developer ID"; then
    timestamp=--timestamp
fi
codesign --force --options runtime "$timestamp" --sign "$identity" "$app"
codesign --verify --strict "$app"
echo "Built $app ($version, signed with $identity)"
