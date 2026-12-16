# Stargazers

A small native macOS menu bar app that shows how the stars of your GitHub projects develop.
Stargazers is an independent project and not affiliated with GitHub.

![License](https://img.shields.io/badge/license-MIT-blue.svg)
![macOS](https://img.shields.io/badge/macOS-14%2B-lightgrey.svg)

<p>
  <img src="docs/projects-dark.png" width="32%" alt="Growth per project in the last week">
  <img src="docs/year-light.png" width="32%" alt="Growth per project in the last 12 months">
  <img src="docs/activity-dark.png" width="32%" alt="Activity feed">
</p>

## Features

- Growth per project in a scrollable list, for the last 24 hours, 7 days, 30 days or 12 months
- Growth is available right after the first refresh, since GitHub reports when each star was given
- Activity feed: who starred which project, and when stars were lost
- Notifications about new and lost stars
- Growth or total stars next to the menu bar icon
- Choose what counts: sources, forks, public, private and archived repositories
- Search projects by name or language, and the activity feed by user
- Watch repositories of other owners as well
- Automatic updates: downloaded in the background, installed with one click on *Relaunch*
- Light and dark mode, system accent color, launch at login
- English and German

## Installation

Download the disk image from the [latest release](https://github.com/rtulke/Stargazers/releases/latest),
open it and drag the app into the *Applications* folder.

The releases are not notarized yet, so Gatekeeper blocks the first launch. Allow the app once under
*System Settings → Privacy & Security → Open Anyway*.

## Signing In

- **GitHub CLI**: if `gh` is installed and logged in, the app can use that login. The token is read
  from `gh` for each refresh and not stored by the app.
- **Personal access token**: stored in your keychain. No scopes are needed for public repositories.

The app only talks to GitHub: the API, avatars and its own releases.

## How Growth Is Calculated

New stars are counted by the time they were given. GitHub does not report removed stars, so the app
compares the star count between refreshes. Losses are therefore only known from the first refresh on,
and are dated to the refresh that noticed them. A `≥` marks periods that are not fully covered, which
only happens for repositories with thousands of new stars.

The history is stored in `~/Library/Application Support/Stargazers/history.json`.

## Building

Requires Xcode 16 or later.

```bash
swift test               # run the tests
scripts/build-app.sh     # dist/Stargazers.app (universal)
scripts/build-dmg.sh     # dist/Stargazers-<version>.dmg
```

The scripts sign with a Developer ID or Apple Development certificate if there is one, and ad-hoc
otherwise. Set `SIGN_IDENTITY` to choose an identity and `NOTARY_PROFILE` to notarize the image with a
`notarytool` keychain profile. The version is read from the `VERSION` file.

## Releasing

Updates are delivered with [Sparkle](https://sparkle-project.org). Every image is signed with an EdDSA key
whose private half is in the maintainer's login keychain; installed apps reject anything else.

```bash
scripts/build-dmg.sh       # after raising VERSION
scripts/make-appcast.sh    # dist/appcast.xml
gh release create v<version> dist/Stargazers-<version>.dmg dist/appcast.xml
```

Both files have to be attached, as the app reads `appcast.xml` from the latest release.

## Author

Robert Tulke, rt@debian.sh

## License

[MIT](LICENSE)
