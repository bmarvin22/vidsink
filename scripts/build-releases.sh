#!/bin/bash
# Build the three release packages into releases/.
#   mac    VidSink-<version>-mac-<arch>.dmg
#   win    VidSink-<version>-win-x64.exe   (NSIS installer)
#   linux  VidSink-<version>-linux-x64.deb
# Usage: ./scripts/build-releases.sh [mac|win|linux|all]
# The Windows and Linux packages are cross-built on a Mac: electron-builder writes both without a
# Windows or Linux machine. Nothing here is signed or notarized. For that, use scripts/release.sh.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

WHAT="${1:-all}"
OUT="$ROOT/releases"
VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' VidSink/App/Info.plist)"
mkdir -p "$OUT"

export CSC_IDENTITY_AUTO_DISCOVERY=false

# The engine goes inside each package, so a fresh system can download.
if [ ! -x VidSink/Resources/bin/yt-dlp ] \
  || [ ! -x windows/resources/bin/yt-dlp.exe ] \
  || [ ! -x linux/resources/bin/yt-dlp ]; then
  echo "engine fetching yt-dlp, ffmpeg and ffprobe"
  ./scripts/fetch-engine.sh >/dev/null
fi

# One logo in all three apps: the ports take theirs from the Mac drawing.
if command -v swift >/dev/null 2>&1; then
  ./scripts/make-port-icons.sh >/dev/null
fi

mac() {
  echo "mac  Release app"
  xcodegen generate >/dev/null
  xcodebuild -project VidSink.xcodeproj -scheme VidSink -configuration Release \
    -derivedDataPath build/release-dd build >/dev/null
  rm -rf build/VidSink.app
  cp -R build/release-dd/Build/Products/Release/VidSink.app build/VidSink.app
  codesign --force --deep -s - build/VidSink.app 2>/dev/null
  codesign --verify --deep --strict build/VidSink.app

  echo "mac  disk image"
  local stage; stage="$(mktemp -d)"
  cp -R build/VidSink.app "$stage/VidSink.app"
  ln -s /Applications "$stage/Applications"
  rm -f "$OUT/VidSink-$VERSION-mac-$(uname -m).dmg"
  hdiutil create -quiet -volname "VidSink $VERSION" -srcfolder "$stage" -ov -format UDZO \
    "$OUT/VidSink-$VERSION-mac-$(uname -m).dmg"
  rm -rf "$stage"
}

win() {
  cd "$ROOT/windows"
  echo "win  packages and icons"
  [ -d node_modules/electron-builder ] || npm install --no-audit --no-fund
  node scripts/make-icons.js
  echo "win  logic tests"
  npm test >/dev/null
  echo "win  installer"
  rm -f dist/*.exe dist/*.blockmap dist/*.yml
  npx electron-builder --win nsis --x64 >"$OUT/build-win.log" 2>&1 || {
    tail -20 "$OUT/build-win.log"; exit 1; }
  cp "dist/VidSink-$VERSION-win-x64.exe" "$OUT/"
  cd "$ROOT"
}

linux() {
  cd "$ROOT/linux"
  echo "linux packages and icons"
  [ -d node_modules/electron-builder ] || npm install --no-audit --no-fund
  node scripts/make-icons.js
  echo "linux logic tests"
  npm test >/dev/null
  echo "linux package"
  rm -f dist/*.deb dist/*.yml
  npx electron-builder --linux deb --x64 >"$OUT/build-linux.log" 2>&1 || {
    tail -20 "$OUT/build-linux.log"; exit 1; }
  cp "dist/vidsink_${VERSION}_amd64.deb" "$OUT/VidSink-$VERSION-linux-x64.deb"
  cd "$ROOT"
}

case "$WHAT" in
  mac)   mac ;;
  win)   win ;;
  linux) linux ;;
  all)   mac; win; linux ;;
  *)     echo "Usage: $0 [mac|win|linux|all]" >&2; exit 1 ;;
esac

echo ""
echo "releases/"
ls -lh "$OUT" | tail -n +2
