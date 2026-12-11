#!/bin/bash
# Cut a notarized tester build of LocalBook for Mac (Developer ID, outside the App Store).
#
#   scripts/mac/tester-build.sh            # archive, export, notarize, staple, zip  →  dist/mac/
#   scripts/mac/tester-build.sh --no-notarize   # just archive + export (a quick local check)
#
# Run it on a Mac with Xcode and xcodegen, from the repository root, on the commit you are shipping.
# Once-only setup is in mac/LocalBook/RELEASE.md: a team id in LOCALBOOK_TEAM_ID (or ~/.localbook-team) and a
# notarytool keychain profile named "LocalBook".
#
# The build number is the commit count of HEAD, so every later commit gives a higher number without editing
# project.yml. The version is MARKETING_VERSION in project.yml.
set -euo pipefail

cd "$(dirname "$0")/../.."
ROOT=$(pwd)
APP_DIR="$ROOT/mac/LocalBook"
OUT="$ROOT/dist/mac"
NOTARIZE=1
PROFILE="${LOCALBOOK_NOTARY_PROFILE:-LocalBook}"
for a in "$@"; do
  case "$a" in
    --no-notarize) NOTARIZE=0 ;;
    *) echo "unknown argument $a" >&2; exit 2 ;;
  esac
done

TEAM="${LOCALBOOK_TEAM_ID:-}"
if [ -z "$TEAM" ] && [ -f "$HOME/.localbook-team" ]; then TEAM=$(tr -d '[:space:]' < "$HOME/.localbook-team"); fi
if [ -z "$TEAM" ]; then
  echo "Set LOCALBOOK_TEAM_ID to your Apple team id (or write it to ~/.localbook-team)." >&2
  exit 2
fi

if [ -n "$(git status --porcelain -- mac swift ios/LocalBookLab/Models 2>/dev/null | grep -v project.yml)" ]; then
  echo "note: uncommitted changes under mac/ or swift/ will be in this build" >&2
fi

VERSION=$(sed -n 's/^ *MARKETING_VERSION: *"\(.*\)"/\1/p' "$APP_DIR/project.yml" | head -1)
BUILD=$(git rev-list --count HEAD)
SHA=$(git rev-parse --short HEAD)
STAMP="LocalBook-$VERSION-$BUILD"
mkdir -p "$OUT"
ARCHIVE="$OUT/$STAMP.xcarchive"
EXPORT="$OUT/$STAMP-export"
ZIP="$OUT/$STAMP.zip"
rm -rf "$ARCHIVE" "$EXPORT" "$ZIP"

echo "== LocalBook $VERSION ($BUILD, $SHA), team $TEAM"

echo "== xcodegen"
( cd "$APP_DIR" && xcodegen generate >/dev/null )

echo "== archive"
xcodebuild archive \
  -project "$APP_DIR/LocalBook.xcodeproj" -scheme LocalBook -configuration Release \
  -destination 'generic/platform=macOS' -archivePath "$ARCHIVE" \
  DEVELOPMENT_TEAM="$TEAM" CURRENT_PROJECT_VERSION="$BUILD" \
  -quiet

echo "== export (Developer ID, automatic signing)"
PLIST="$OUT/$STAMP-export-options.plist"
cat > "$PLIST" <<PL
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>method</key><string>developer-id</string>
  <key>signingStyle</key><string>automatic</string>
  <key>teamID</key><string>$TEAM</string>
  <key>destination</key><string>export</string>
</dict></plist>
PL
xcodebuild -exportArchive -archivePath "$ARCHIVE" -exportPath "$EXPORT" -exportOptionsPlist "$PLIST" \
  -allowProvisioningUpdates -quiet
APP="$EXPORT/LocalBook.app"
[ -d "$APP" ] || { echo "export produced no LocalBook.app" >&2; exit 1; }

echo "== signature"
codesign --verify --deep --strict --verbose=1 "$APP"
codesign -d --entitlements - "$APP" 2>/dev/null | grep -q 'com.apple.security.app-sandbox' || echo "warning: sandbox entitlement missing" >&2

echo "== zip"
ditto -c -k --keepParent "$APP" "$ZIP"

if [ "$NOTARIZE" = 1 ]; then
  echo "== notarize (profile $PROFILE; Apple usually answers in a few minutes)"
  xcrun notarytool submit "$ZIP" --keychain-profile "$PROFILE" --wait
  echo "== staple"
  xcrun stapler staple "$APP"
  rm -f "$ZIP"
  ditto -c -k --keepParent "$APP" "$ZIP"
  echo "== Gatekeeper check"
  spctl -a -vv -t exec "$APP" 2>&1 | sed 's/^/   /'
fi

shasum -a 256 "$ZIP" | tee "$ZIP.sha256"
echo
echo "Done: $ZIP"
echo "Attach it (and the .sha256) to a GitHub release tagged mac-v$VERSION-$BUILD."
