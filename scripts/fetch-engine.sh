#!/bin/bash
# Downloads the engine for the three release packages into
#   VidSink/Resources/bin     (macOS, arm64)
#   windows/resources/bin   (Windows, x64)
#   linux/resources/bin     (Linux, x64)
# The builds are static, so a package works on a machine that has no yt-dlp and no ffmpeg.
# Usage: ./scripts/fetch-engine.sh
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

YTDLP="https://github.com/yt-dlp/yt-dlp/releases/latest/download"
FFMPEG="https://ffmpeg.martin-riedl.de/redirect/latest"
FFMPEG_WIN="https://github.com/BtbN/FFmpeg-Builds/releases/download/latest/ffmpeg-master-latest-win64-gpl.zip"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

get() {
  printf '  %s\n' "$2"
  curl -L --fail --silent --show-error -o "$2" "$1"
}

# Pull one program out of an archive, whatever folder it sits in.
grab() {
  local archive="$1" name="$2" dest="$3"
  rm -rf "$TMP/unpack"
  mkdir -p "$TMP/unpack"
  case "$archive" in
    *.zip) unzip -q -o "$archive" -d "$TMP/unpack" ;;
    *) tar -xf "$archive" -C "$TMP/unpack" ;;
  esac
  local found
  found="$(find "$TMP/unpack" -type f -name "$name" | head -n 1)"
  [ -n "$found" ] || { echo "  $name is not in $archive" >&2; exit 1; }
  cp "$found" "$dest"
  chmod 755 "$dest"
}

echo "macOS arm64"
MAC="$ROOT/VidSink/Resources/bin"
mkdir -p "$MAC"
get "$YTDLP/yt-dlp_macos" "$MAC/yt-dlp"
get "$FFMPEG/macos/arm64/snapshot/ffmpeg.zip" "$TMP/ffmpeg-mac.zip"
get "$FFMPEG/macos/arm64/snapshot/ffprobe.zip" "$TMP/ffprobe-mac.zip"
grab "$TMP/ffmpeg-mac.zip" ffmpeg "$MAC/ffmpeg"
grab "$TMP/ffprobe-mac.zip" ffprobe "$MAC/ffprobe"
chmod 755 "$MAC/yt-dlp"
for tool in yt-dlp ffmpeg ffprobe; do
  codesign --force -s - "$MAC/$tool" >/dev/null 2>&1 || true
done

echo "Windows x64"
WIN="$ROOT/windows/resources/bin"
mkdir -p "$WIN"
get "$YTDLP/yt-dlp.exe" "$WIN/yt-dlp.exe"
get "$FFMPEG_WIN" "$TMP/ffmpeg-win.zip"
grab "$TMP/ffmpeg-win.zip" ffmpeg.exe "$WIN/ffmpeg.exe"
grab "$TMP/ffmpeg-win.zip" ffprobe.exe "$WIN/ffprobe.exe"

echo "Linux x64"
LIN="$ROOT/linux/resources/bin"
mkdir -p "$LIN"
get "$YTDLP/yt-dlp_linux" "$LIN/yt-dlp"
get "$FFMPEG/linux/amd64/snapshot/ffmpeg.zip" "$TMP/ffmpeg-linux.zip"
get "$FFMPEG/linux/amd64/snapshot/ffprobe.zip" "$TMP/ffprobe-linux.zip"
grab "$TMP/ffmpeg-linux.zip" ffmpeg "$LIN/ffmpeg"
grab "$TMP/ffprobe-linux.zip" ffprobe "$LIN/ffprobe"
chmod 755 "$LIN/yt-dlp" "$LIN/ffmpeg" "$LIN/ffprobe"

echo
echo "Version of each program"
"$MAC/yt-dlp" --version | sed 's/^/  mac yt-dlp   /'
"$MAC/ffmpeg" -version | head -n 1 | sed 's/^/  mac ffmpeg   /'
file "$WIN/yt-dlp.exe" "$WIN/ffmpeg.exe" | sed 's/.*: /  win  /'
file "$LIN/yt-dlp" "$LIN/ffmpeg" | sed 's/.*: /  linux /'
echo
du -sh "$MAC" "$WIN" "$LIN"
