#!/bin/bash
# Copies or downloads the helper binaries VidSink runs (yt-dlp, ffmpeg, ffprobe, deno).
# Usage: ./scripts/fetch-binaries.sh [--release]
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BIN="$ROOT/VidSink/Resources/bin"
mkdir -p "$BIN"

sign() {
  local path="$1"
  chmod 755 "$path"
  codesign --force -s - "$path" >/dev/null 2>&1 || true
}

echo "Engine binaries → $BIN"

# yt-dlp: the release build is a self-contained macOS binary.
if [ ! -x "$BIN/yt-dlp" ]; then
  if command -v yt-dlp >/dev/null 2>&1; then
    echo "  yt-dlp: copying $(command -v yt-dlp)"
    cp "$(command -v yt-dlp)" "$BIN/yt-dlp"
  else
    echo "  yt-dlp: downloading the latest release"
    curl -L --fail --silent --show-error \
      -o "$BIN/yt-dlp" \
      "https://github.com/yt-dlp/yt-dlp/releases/latest/download/yt-dlp_macos"
  fi
  sign "$BIN/yt-dlp"
else
  echo "  yt-dlp: already bundled"
fi

# ffmpeg and ffprobe: Homebrew builds link against shared libraries, so for a release
# replace these with the static builds from https://evermeet.cx/ffmpeg/ (see docs/HELP.md).
for tool in ffmpeg ffprobe; do
  if [ ! -x "$BIN/$tool" ] && command -v "$tool" >/dev/null 2>&1; then
    echo "  $tool: copying $(command -v "$tool")"
    cp "$(command -v "$tool")" "$BIN/$tool"
    sign "$BIN/$tool"
  elif [ -x "$BIN/$tool" ]; then
    echo "  $tool: already bundled"
  else
    echo "  $tool: not found — install with 'brew install ffmpeg' or copy a static build"
  fi
done

# deno helps YouTube solve its JavaScript challenges.
if [ ! -x "$BIN/deno" ] && command -v deno >/dev/null 2>&1; then
  echo "  deno: copying $(command -v deno)"
  cp "$(command -v deno)" "$BIN/deno"
  sign "$BIN/deno"
elif [ -x "$BIN/deno" ]; then
  echo "  deno: already bundled"
else
  echo "  deno: not found (optional) — install with 'brew install deno'"
fi

echo
for tool in yt-dlp ffmpeg ffprobe deno; do
  if [ -x "$BIN/$tool" ]; then
    printf '  %-8s %s\n' "$tool" "$("$BIN/$tool" --version 2>&1 | head -n 1)"
    codesign --verify --strict "$BIN/$tool" >/dev/null 2>&1 \
      && printf '  %-8s signature ok\n' "" \
      || printf '  %-8s not signed\n' ""
  fi
done
