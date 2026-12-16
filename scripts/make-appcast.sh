#!/bin/bash
# Signs the disk image of the current version and writes "dist/appcast.xml".
# Attach both files to the GitHub release "v<version>"; installed apps read the
# appcast of the latest release.
#
# The private key is read from the login keychain (see Sparkle's generate_keys).
set -euo pipefail
cd "$(dirname "$0")/.."

version="$(<VERSION)"
staging="$(mktemp -d)"
trap 'rm -rf "$staging"' EXIT

cp "dist/Stargazers-$version.dmg" "$staging/"
.build/artifacts/sparkle/Sparkle/bin/generate_appcast \
    --download-url-prefix "${DOWNLOAD_URL_PREFIX:-https://github.com/rtulke/Stargazers/releases/download/v$version/}" \
    --link https://github.com/rtulke/Stargazers -o dist/appcast.xml "$staging"
grep -q "sparkle:edSignature" dist/appcast.xml
echo "Built dist/appcast.xml ($version)"
