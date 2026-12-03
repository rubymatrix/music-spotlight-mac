#!/usr/bin/env bash
# Builds the app, quits any running copy, and opens the new build.
# Usage: scripts/run.sh [Debug|Release]
set -euo pipefail
cd "$(dirname "$0")/.."

config="${1:-Debug}"
app="build/DerivedData/Build/Products/$config/Music Spotlight.app"

scripts/build.sh "$config"

# Only one copy can hold the global shortcut, so stop the old one first.
pkill -x "Music Spotlight" 2>/dev/null && sleep 0.5 || true
open "$app"

# Wait for the process so a debugger can attach straight after this script.
for _ in $(seq 1 50); do
  pgrep -x "Music Spotlight" >/dev/null && break
  sleep 0.1
done
echo "Running $app. It lives in the menu bar. Use scripts/logs.sh to watch its logs."
