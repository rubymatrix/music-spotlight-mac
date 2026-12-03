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

# Builds a Release copy of the app and packages it in a .dmg for distribution.
#
# Usage: scripts/package.sh
#
# Optional settings (environment variables):
#   SIGN_IDENTITY   Developer ID certificate to sign with, for example
#                   "Developer ID Application: Your Name (TEAMID)".
#                   Without it the app is only ad-hoc signed, and Gatekeeper
#                   will block it on other Macs.
#   NOTARY_PROFILE  notarytool keychain profile to notarize with. Needs SIGN_IDENTITY.
#                   Create one with: xcrun notarytool store-credentials <name>
#
# Notarizing: https://developer.apple.com/documentation/security/customizing-the-notarization-workflow
set -euo pipefail
cd "$(dirname "$0")/.."

sign_identity="${SIGN_IDENTITY:-}"
notary_profile="${NOTARY_PROFILE:-}"

if [[ -n "$notary_profile" && -z "$sign_identity" ]]; then
  echo "NOTARY_PROFILE needs SIGN_IDENTITY. Apple only notarizes Developer ID signed apps." >&2
  exit 1
fi

scripts/build.sh Release

app="build/DerivedData/Build/Products/Release/Music Spotlight.app"
version=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$app/Contents/Info.plist")
dist="build/dist"
staging="$dist/staging"
dmg="$dist/Music-Spotlight-$version.dmg"

rm -rf "$staging" "$dmg"
mkdir -p "$staging"
cp -R "$app" "$staging/"

if [[ -n "$sign_identity" ]]; then
  # Notarization requires the hardened runtime and a secure timestamp.
  codesign --force --options runtime --timestamp \
    --entitlements Sources/MusicSpotlight.entitlements \
    --sign "$sign_identity" \
    "$staging/Music Spotlight.app"
  codesign --verify --strict --verbose=2 "$staging/Music Spotlight.app"
fi

# Lets users drag the app into Applications from the opened disk image.
ln -s /Applications "$staging/Applications"

# Background with an arrow and a hint. The TIFF holds both sizes so it stays sharp on Retina screens.
mkdir -p "$staging/.background"
swift scripts/dmg-background.swift "$dist/background.png" 1
swift scripts/dmg-background.swift "$dist/background@2x.png" 2
tiffutil -cathidpicheck "$dist/background.png" "$dist/background@2x.png" \
  -out "$staging/.background/background.tiff" 2>/dev/null
rm "$dist/background.png" "$dist/background@2x.png"

# Build a writable image first so Finder can save the window layout into it, then compress it.
rw_dmg="$dist/rw.dmg"
rm -f "$rw_dmg"
hdiutil create -quiet \
  -volname "Music Spotlight" \
  -srcfolder "$staging" \
  -fs HFS+ \
  -format UDRW \
  -ov "$rw_dmg"
rm -rf "$staging"

# The volume may not mount at /Volumes/Music Spotlight if another disk already has that name.
mount_point=$(hdiutil attach "$rw_dmg" -readwrite -noverify -noautoopen | grep -o '/Volumes/.*$')
volume=$(basename "$mount_point")

# Window size, icon positions and background must match scripts/dmg-background.swift.
# The first run asks for permission to control Finder.
osascript <<APPLESCRIPT
tell application "Finder"
  tell disk "$volume"
    open
    set current view of container window to icon view
    set toolbar visible of container window to false
    set statusbar visible of container window to false
    set the bounds of container window to {200, 120, 800, 548}
    set viewOptions to the icon view options of container window
    set arrangement of viewOptions to not arranged
    set icon size of viewOptions to 128
    set text size of viewOptions to 13
    set background picture of viewOptions to file ".background:background.tiff"
    set position of item "Music Spotlight.app" of container window to {150, 190}
    set position of item "Applications" of container window to {450, 190}
    update without registering applications
    delay 1
    close
  end tell
end tell
APPLESCRIPT

sync
hdiutil detach -quiet "$mount_point"
hdiutil convert -quiet "$rw_dmg" -format UDZO -imagekey zlib-level=9 -o "$dmg"
rm -f "$rw_dmg"

if [[ -n "$sign_identity" ]]; then
  codesign --sign "$sign_identity" --timestamp "$dmg"
fi

if [[ -n "$notary_profile" ]]; then
  xcrun notarytool submit "$dmg" --keychain-profile "$notary_profile" --wait
  xcrun stapler staple "$dmg"
  spctl --assess --type open --context context:primary-signature --verbose "$dmg"
fi

echo "Packaged $dmg"
if [[ -z "$sign_identity" ]]; then
  echo "Not signed with a Developer ID. Fine for testing, but other Macs will block it." >&2
elif [[ -z "$notary_profile" ]]; then
  echo "Signed but not notarized. Other Macs will warn before opening it." >&2
fi
