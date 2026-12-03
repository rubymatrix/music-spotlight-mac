#!/usr/bin/env bash
# Removes build output and the generated Xcode project.
set -euo pipefail
cd "$(dirname "$0")/.."
rm -rf build MusicSpotlight.xcodeproj
echo "Cleaned."
