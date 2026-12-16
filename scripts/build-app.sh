#!/bin/bash
# Builds and signs "dist/Stargazers.app".
#
# CONFIGURATION  release (default, universal) or debug (host architecture)
# SIGN_IDENTITY  codesign identity; defaults to Developer ID, then Apple
#                Development, then ad-hoc ("-")
set -euo pipefail
cd "$(dirname "$0")/.."

configuration="${CONFIGURATION:-release}"
version="$(<VERSION)"
app="dist/Stargazers.app"

flags=(-c "$configuration" --product Stargazers)
if [[ "$configuration" == release ]]; then
    flags+=(--arch arm64 --arch x86_64)
fi
swift build "${flags[@]}"
binary="$(swift build "${flags[@]}" --show-bin-path)/Stargazers"

rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$app/Contents/Frameworks"
cp "$binary" "$app/Contents/MacOS/"
cp -R Resources/AppIcon.icns Resources/*.lproj "$app/Contents/Resources/"
framework="$app/Contents/Frameworks/Sparkle.framework"
ditto .build/artifacts/sparkle/Sparkle/Sparkle.xcframework/macos-arm64_x86_64/Sparkle.framework "$framework"
# The XPC services and headers are only needed by sandboxed apps and at build time.
rm -rf "$framework"/{XPCServices,Headers,PrivateHeaders,Modules} \
    "$framework"/Versions/B/{XPCServices,Headers,PrivateHeaders,Modules}
sed "s/__VERSION__/$version/g" Resources/Info.plist > "$app/Contents/Info.plist"
if [[ "$configuration" == debug ]]; then
    # A separate identity keeps the installed app's login item and preferences untouched.
    plutil -replace CFBundleIdentifier -string com.rtulke.Stargazers.debug "$app/Contents/Info.plist"
fi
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
options=(--force "$timestamp" --sign "$identity")
# Library validation rejects ad-hoc signed frameworks, so the hardened runtime needs an identity.
[[ "$identity" != - ]] && options+=(--options runtime)
for code in "$framework/Versions/B/Autoupdate" "$framework/Versions/B/Updater.app" "$framework" "$app"; do
    codesign "${options[@]}" "$code"
done
codesign --verify --deep --strict "$app"
echo "Built $app ($version, signed with $identity)"
