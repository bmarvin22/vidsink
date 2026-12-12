#!/usr/bin/env bash
# Build VidSink for Linux. Run this on Linux.
#   ./build.sh         builds the AppImage and the .deb
#   ./build.sh --run   starts the app instead

set -euo pipefail
cd "$(dirname "$0")"

if [[ "${1:-}" == "--run" ]]; then
  exec npm start
fi

printf '1/4  Packages\n'
if [[ -x node_modules/electron/dist/electron ]]; then
  printf '     already installed\n'
else
  npm install --no-audit --no-fund
  node node_modules/electron/install.js
fi

printf '2/4  Icons\n'
node scripts/make-icons.js

printf '3/4  Logic tests\n'
npm test

printf '4/4  Package\n'
npm run dist

printf '\nDone. Look in %s/dist\n' "$PWD"
ls -lh dist/*.AppImage dist/*.deb 2>/dev/null || true
