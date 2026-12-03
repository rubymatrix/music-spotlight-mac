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

# Removes build output and the generated Xcode project.
set -euo pipefail
cd "$(dirname "$0")/.."
rm -rf build MusicSpotlight.xcodeproj
echo "Cleaned."
