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

hdiutil create -quiet \
  -volname "Music Spotlight" \
  -srcfolder "$staging" \
  -fs HFS+ \
  -format UDZO \
  -ov "$dmg"
rm -rf "$staging"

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
