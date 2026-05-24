#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

APP_PATH="${1:-$ROOT_DIR/build/Build/Products/Release/Git Switch.app}"
NOTARY_ARCHIVE_PATH="${2:-$ROOT_DIR/dist/Git-Switch-notary.zip}"

required_env=(
  APP_STORE_CONNECT_API_KEY_BASE64
  APP_STORE_CONNECT_ISSUER_ID
  APP_STORE_CONNECT_KEY_ID
)

for name in "${required_env[@]}"; do
  if [[ -z "${!name:-}" ]]; then
    echo "Missing required environment variable: $name" >&2
    exit 1
  fi
done

if [[ ! -d "$APP_PATH" ]]; then
  echo "App bundle not found: $APP_PATH" >&2
  exit 1
fi

mkdir -p "$(dirname "$NOTARY_ARCHIVE_PATH")"
rm -f "$NOTARY_ARCHIVE_PATH"

TEMP_DIR="${RUNNER_TEMP:-$(mktemp -d)}"
API_KEY_PATH="$TEMP_DIR/AuthKey_${APP_STORE_CONNECT_KEY_ID}.p8"
printf '%s' "$APP_STORE_CONNECT_API_KEY_BASE64" | base64 --decode > "$API_KEY_PATH" 2>/dev/null || \
  printf '%s' "$APP_STORE_CONNECT_API_KEY_BASE64" | base64 -D > "$API_KEY_PATH"

ditto -c -k --keepParent "$APP_PATH" "$NOTARY_ARCHIVE_PATH"

SUBMISSION_JSON="$TEMP_DIR/notary-submission.json"

set +e
xcrun notarytool submit "$NOTARY_ARCHIVE_PATH" \
  --key "$API_KEY_PATH" \
  --key-id "$APP_STORE_CONNECT_KEY_ID" \
  --issuer "$APP_STORE_CONNECT_ISSUER_ID" \
  --wait \
  --output-format json > "$SUBMISSION_JSON"
SUBMISSION_EXIT=$?
set -e

cat "$SUBMISSION_JSON"

SUBMISSION_ID="$(/usr/bin/python3 -c 'import json, sys; print(json.load(open(sys.argv[1])).get("id", ""))' "$SUBMISSION_JSON")"
SUBMISSION_STATUS="$(/usr/bin/python3 -c 'import json, sys; print(json.load(open(sys.argv[1])).get("status", ""))' "$SUBMISSION_JSON")"

if [[ "$SUBMISSION_EXIT" -ne 0 || "$SUBMISSION_STATUS" != "Accepted" ]]; then
  echo "Notarization failed with status: ${SUBMISSION_STATUS:-unknown}" >&2
  if [[ -n "$SUBMISSION_ID" ]]; then
    xcrun notarytool log "$SUBMISSION_ID" \
      --key "$API_KEY_PATH" \
      --key-id "$APP_STORE_CONNECT_KEY_ID" \
      --issuer "$APP_STORE_CONNECT_ISSUER_ID" \
      --output-format json || true
  fi
  exit 1
fi

xcrun stapler staple "$APP_PATH"
xcrun stapler validate "$APP_PATH"
