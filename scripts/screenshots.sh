#!/bin/bash
# Renders the README screenshots with demo data into docs/.
set -euo pipefail
cd "$(dirname "$0")/.."

CONFIGURATION=debug scripts/build-app.sh
GSW_SCREENSHOT="$PWD/docs" "dist/GitHub Star Watcher.app/Contents/MacOS/GitHubStarWatcher" \
    -AppleLanguages "(${SCREENSHOT_LANGUAGE:-en})" -AppleLocale "${SCREENSHOT_LOCALE:-en_US}"
rm -f docs/settings.png docs/connect.png  # Offscreen rendering garbles the window toolbar.
