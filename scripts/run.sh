#!/usr/bin/env bash
# Music Spotlight: a Spotlight-style music panel for the macOS menu bar.
# Copyright (C) 2026 Joshua Tyree
#
# This program is free software: you can redistribute it and/or modify it under the terms of the GNU General
# Public License as published by the Free Software Foundation, either version 3 of the License, or (at your
# option) any later version.
#
# This program is distributed in the hope that it will be useful, but WITHOUT ANY WARRANTY; without even the
# implied warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the GNU General Public License
# for more details.
#
# You should have received a copy of the GNU General Public License along with this program. If not, see
# <https://www.gnu.org/licenses/>.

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
