#!/bin/bash
# Draws the Windows and Linux icons from the Mac icon source, so all three apps share one logo.
# Needs a Mac with Swift. Uses scripts/make-icon.swift, the same drawing as the Mac app icon.
# Usage: ./scripts/make-port-icons.sh
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# 24 and 48 px are for the ports: Windows and Linux ask for those sizes by name.
swift "$ROOT/scripts/make-icon.swift" "$TMP" ports >/dev/null

for port in windows linux; do
  ASSETS="$ROOT/$port/src/assets"
  ICONS="$ROOT/$port/installer/icons"
  mkdir -p "$ASSETS" "$ICONS" "$ROOT/$port/installer"
  # The window and taskbar icon.
  cp "$TMP/icon_512x512.png" "$ASSETS/icon.png"
  # The tray icon, at two densities.
  cp "$TMP/icon_32x32.png" "$ASSETS/tray.png"
  cp "$TMP/icon_32x32@2x.png" "$ASSETS/tray@2x.png"
  # What electron-builder puts on the installer and the package.
  cp "$TMP/icon_512x512@2x.png" "$ROOT/$port/installer/icon.png"
  # One drawing per size, so a 16 px taskbar icon is not a 1024 px image squeezed down.
  for pair in 16:icon_16x16.png 24:icon_24x24.png 32:icon_32x32.png 48:icon_48x48.png \
    64:icon_32x32@2x.png 128:icon_128x128.png 256:icon_256x256.png \
    512:icon_512x512.png 1024:icon_512x512@2x.png; do
    size="${pair%%:*}"
    source="${pair#*:}"
    cp "$TMP/$source" "$ICONS/${size}x${size}.png"
  done
  echo "$port: icon.png, tray.png, tray@2x.png, installer/icon.png, installer/icons (9 sizes)"
done

# The Windows .ico carries the small drawings too, up to the 256 px entry the shell asks for.
node "$ROOT/scripts/make-ico.mjs" "$ROOT/windows/installer/icon.ico" \
  "$TMP/icon_16x16.png" "$TMP/icon_24x24.png" "$TMP/icon_32x32.png" \
  "$TMP/icon_48x48.png" "$TMP/icon_32x32@2x.png" "$TMP/icon_128x128.png" \
  "$TMP/icon_256x256.png"
