#!/bin/bash
# Archive, sign, notarize and package VidSink. Requires a Developer ID identity.
# Usage: ./scripts/release.sh 1.0.0
set -euo pipefail

VERSION="${1:-}"
IDENTITY="${VIDSINK_SIGN_IDENTITY:-Developer ID Application}"
TEAM="${VIDSINK_TEAM_ID:-}"
NOTARY_PROFILE="${VIDSINK_NOTARY_PROFILE:-downy-notary}"

if [ -z "$VERSION" ]; then
  echo "Usage: ./scripts/release.sh <version>" >&2
  exit 1
fi
if [ -z "$TEAM" ]; then
  echo "VIDSINK_TEAM_ID is empty. Set your Apple team id first." >&2
  exit 1
fi

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

BUILD="$ROOT/build/release"
ARCHIVE="$BUILD/VidSink.xcarchive"
EXPORT="$BUILD/export"
APP="$EXPORT/VidSink.app"
DMG="$BUILD/VidSink-$VERSION.dmg"

echo "1/7  binaries"
./scripts/fetch-binaries.sh --release

echo "2/7  generate and archive"
xcodegen generate
rm -rf "$ARCHIVE" "$EXPORT"
mkdir -p "$BUILD"
xcodebuild -project VidSink.xcodeproj -scheme VidSink -configuration Release \
  -archivePath "$ARCHIVE" archive \
  CODE_SIGN_IDENTITY="$IDENTITY" \
  DEVELOPMENT_TEAM="$TEAM" \
  OTHER_CODE_SIGN_FLAGS="--options runtime"

echo "3/7  export with Developer ID"
cat > "$BUILD/ExportOptions.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>method</key><string>developer-id</string>
  <key>teamID</key><string>$TEAM</string>
  <key>signingStyle</key><string>manual</string>
</dict>
</plist>
PLIST
xcodebuild -exportArchive -archivePath "$ARCHIVE" \
  -exportPath "$EXPORT" -exportOptionsPlist "$BUILD/ExportOptions.plist"

echo "4/7  verify signature"
codesign --verify --deep --strict --verbose=2 "$APP"
codesign -dv --verbose=4 "$APP" 2>&1 | sed -n '1,8p'

echo "5/7  notarize"
ZIP="$BUILD/VidSink-$VERSION.zip"
ditto -c -k --keepParent "$APP" "$ZIP"
xcrun notarytool submit "$ZIP" --keychain-profile "$NOTARY_PROFILE" --wait
xcrun stapler staple "$APP"

echo "6/7  disk image"
rm -f "$DMG"
STAGE="$BUILD/dmg"
rm -rf "$STAGE" && mkdir -p "$STAGE"
cp -R "$APP" "$STAGE/VidSink.app"
ln -s /Applications "$STAGE/Applications"
hdiutil create -volname "VidSink $VERSION" -srcfolder "$STAGE" -ov -format UDZO "$DMG"
xcrun stapler staple "$DMG"

echo "7/7  done"
echo "  app: $APP"
echo "  dmg: $DMG"
echo "Next: generate the Sparkle appcast and upload both artifacts to the v$VERSION release."
