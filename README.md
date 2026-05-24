# Git Switch

Git Switch is a macOS menu bar app for switching Git `user.name` and
`user.email` between saved identity profiles. It detects the repository focused
in supported editors and can update either the local repo config or the global
Git config.

## Features

- Switch global Git identity from the menu bar.
- Switch local repository identity for the focused workspace.
- Detect focused workspaces in VS Code and Cursor.
- Add custom editor bundle identifiers.
- Manually pick a repository when automatic detection is not available.

## Requirements

- macOS 13.0 or later
- Xcode 16 or later
- Git available at `/opt/homebrew/bin/git`, `/usr/local/bin/git`, `/usr/bin/git`,
  or through `xcrun -f git`

## Accessibility Permission

Git Switch asks for Accessibility permission so it can read the focused editor
window and resolve the active workspace. Without this permission, automatic
workspace detection is disabled and the menu shows an affordance to open System
Settings.

Git Switch runs locally. It does not upload repository paths, profile data, or
Git config values.

## Build

```bash
xcodebuild \
  -project git-switch.xcodeproj \
  -scheme git-switch \
  -configuration Debug \
  -derivedDataPath build \
  CODE_SIGNING_ALLOWED=NO \
  build
```

The built app is generated at:

```text
build/Build/Products/Debug/Git Switch.app
```

## Local Packaging

For a local release build:

```bash
scripts/package.sh
```

This creates:

```text
dist/Git-Switch.zip
dist/Git-Switch.dmg
```

The DMG includes `Git Switch.app`, an `Applications` shortcut, and a short
install guide.

If you want to sign locally, configure your Team in Xcode or pass signing values
to `xcodebuild`. Do not commit personal signing settings to the project.

## GitHub Release

The release workflow runs when a version tag is pushed:

```bash
git tag -a v1.0.1 -m "Git Switch 1.0.1"
git push origin v1.0.1
```

The workflow expects these repository secrets:

```text
DEVELOPER_TEAM_ID
DEVELOPER_ID_CERTIFICATE_BASE64
DEVELOPER_ID_CERTIFICATE_PASSWORD
KEYCHAIN_PASSWORD
APP_STORE_CONNECT_KEY_ID
APP_STORE_CONNECT_ISSUER_ID
APP_STORE_CONNECT_API_KEY_BASE64
```

The workflow builds a Developer ID signed app, submits it to Apple notarization,
staples the notarization ticket, packages `.zip` and `.dmg` artifacts, and
creates a draft GitHub Release.

## Project Structure

```text
.github/workflows/      GitHub Actions CI and release workflows
config/                 Signing configuration examples
scripts/                Packaging and notarization scripts
git-switch.xcodeproj/   Xcode project and shared scheme
git-switch/             App source, assets, and entitlements
```

Commit `git-switch.xcodeproj/xcshareddata/xcschemes/` so command-line builds work
after cloning. Do not commit `xcuserdata/`, `*.xcuserstate`, `build/`, or `dist/`.

## License

MIT
