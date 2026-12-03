#!/usr/bin/env bash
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
