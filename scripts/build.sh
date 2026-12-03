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

# Generates the Xcode project and builds the app.
# Usage: scripts/build.sh [Debug|Release]
set -euo pipefail
cd "$(dirname "$0")/.."

config="${1:-Debug}"

xcodegen generate --quiet
xcodebuild \
  -project MusicSpotlight.xcodeproj \
  -scheme MusicSpotlight \
  -configuration "$config" \
  -derivedDataPath build/DerivedData \
  -destination "platform=macOS,arch=$(uname -m)" \
  -quiet \
  build \
  2> >(grep -v "IDERunDestination: Supported platforms" >&2)
# ^ xcodebuild prints that internal log line on every build. It isn't a problem with the project.

echo "Built build/DerivedData/Build/Products/$config/Music Spotlight.app"
