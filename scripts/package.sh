#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

PROJECT="${PROJECT:-git-switch.xcodeproj}"
SCHEME="${SCHEME:-git-switch}"
CONFIGURATION="${CONFIGURATION:-Release}"
DERIVED_DATA_PATH="${DERIVED_DATA_PATH:-build}"
APP_NAME="${APP_NAME:-Git Switch}"
RELEASE_NAME="${RELEASE_NAME:-Git-Switch}"
DIST_DIR="${DIST_DIR:-$ROOT_DIR/dist}"

if [[ "$DERIVED_DATA_PATH" = /* ]]; then
  DERIVED_ROOT="$DERIVED_DATA_PATH"
else
  DERIVED_ROOT="$ROOT_DIR/$DERIVED_DATA_PATH"
fi

APP_PATH="${APP_PATH:-$DERIVED_ROOT/Build/Products/$CONFIGURATION/$APP_NAME.app}"

if [[ "${SKIP_BUILD:-0}" != "1" ]]; then
  xcodebuild \
    -project "$ROOT_DIR/$PROJECT" \
    -scheme "$SCHEME" \
    -configuration "$CONFIGURATION" \
    -derivedDataPath "$DERIVED_ROOT" \
    clean build
fi

if [[ ! -d "$APP_PATH" ]]; then
  echo "App bundle not found: $APP_PATH" >&2
  exit 1
fi

mkdir -p "$DIST_DIR"

ZIP_PATH="$DIST_DIR/$RELEASE_NAME.zip"
DMG_PATH="$DIST_DIR/$RELEASE_NAME.dmg"
DMG_STAGING_DIR="$(mktemp -d)"

rm -f "$ZIP_PATH" "$DMG_PATH"
trap 'rm -rf "$DMG_STAGING_DIR"' EXIT

ditto -c -k --keepParent "$APP_PATH" "$ZIP_PATH"

ditto "$APP_PATH" "$DMG_STAGING_DIR/$APP_NAME.app"
ln -s /Applications "$DMG_STAGING_DIR/Applications"
cat > "$DMG_STAGING_DIR/Install Guide.txt" <<EOF
Install Git Switch

Drag Git Switch.app into the Applications folder.
Then open Git Switch from Applications.

On first launch, macOS may ask for Accessibility permission so Git Switch can detect the active editor workspace.
EOF

hdiutil create \
  -volname "$APP_NAME" \
  -srcfolder "$DMG_STAGING_DIR" \
  -ov \
  -format UDZO \
  "$DMG_PATH"

echo "Created:"
echo "  $ZIP_PATH"
echo "  $DMG_PATH"
