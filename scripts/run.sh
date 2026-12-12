#!/bin/bash
# Generates the project and opens a debug build.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

if ! command -v xcodegen >/dev/null 2>&1; then
  echo "xcodegen is missing. Install it with: brew install xcodegen" >&2
  exit 1
fi

xcodegen generate

DERIVED="$ROOT/build"
xcodebuild \
  -project VidSink.xcodeproj \
  -scheme VidSink \
  -configuration Debug \
  -derivedDataPath "$DERIVED" \
  build

APP="$DERIVED/Build/Products/Debug/VidSink.app"
if [ ! -d "$APP" ]; then
  echo "Build finished but $APP is missing" >&2
  exit 1
fi

open "$APP"
