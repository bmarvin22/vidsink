#!/bin/bash
# Draws the Windows and Linux icons from the Mac icon source, so all three apps share one logo.
# Needs a Mac with Swift. Uses scripts/make-icon.swift, the same drawing as the Mac app icon.
# Usage: ./scripts/make-port-icons.sh
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

swift "$ROOT/scripts/make-icon.swift" "$TMP" >/dev/null

for port in windows linux; do
  ASSETS="$ROOT/$port/src/assets"
  mkdir -p "$ASSETS" "$ROOT/$port/installer"
  # The window and taskbar icon.
  cp "$TMP/icon_512x512.png" "$ASSETS/icon.png"
  # The tray icon, at two densities.
  cp "$TMP/icon_32x32.png" "$ASSETS/tray.png"
  cp "$TMP/icon_32x32@2x.png" "$ASSETS/tray@2x.png"
  # What electron-builder puts on the installer and the package.
  cp "$TMP/icon_512x512@2x.png" "$ROOT/$port/installer/icon.png"
  echo "$port: icon.png, tray.png, tray@2x.png, installer/icon.png"
done
