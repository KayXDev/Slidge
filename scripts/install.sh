#!/bin/bash
# Builds Slidge on this Mac, installs it in Applications and opens it.
set -uo pipefail
cd "$(dirname "$0")/.."

if ! xcode-select -p >/dev/null 2>&1; then
  echo "Apple's command line tools are needed. Accept the window that opens, wait for it to finish and run this again."
  xcode-select --install
  exit 1
fi

LOG=$(mktemp -t slidge-build)
echo "Building Slidge, this takes a minute or two..."
if ! ARCHS="$(uname -m)" ./scripts/build.sh >"$LOG" 2>&1; then
  { sw_vers; swift --version; grep -E 'error:' "$LOG" | sort -u | head -40; tail -25 "$LOG"; } 2>&1 | tee /dev/stderr | pbcopy
  echo
  echo "The build failed. The error is already on your clipboard."
  exit 1
fi

set -e
osascript -e 'quit app id "dev.kayx.slidge"' >/dev/null 2>&1 || true
sleep 1
ditto dist/Slidge.app /Applications/Slidge.app
open /Applications/Slidge.app
echo "Slidge is installed in Applications and running."
