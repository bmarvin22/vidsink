#!/usr/bin/env bash
# The Windows folder is the source. This copies its app code into the Linux folder.
# Platform files stay put: package.json, build.sh, README.md, installer assets.

set -euo pipefail
cd "$(dirname "$0")/.."

if [[ ! -d windows/src || ! -d linux ]]; then
  echo "Run this from the repository root." >&2
  exit 1
fi

rsync -a --delete windows/src windows/test windows/scripts linux/
echo "Linux copy is up to date with windows/src."
