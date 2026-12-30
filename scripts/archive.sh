#!/bin/bash
# Builds the app for iPhone without signing it. The build number is the first argument.
# It also ends the version, so that AltStore and SideStore notice every new build.
# Leaves build/AirRemote.xcarchive and build/AirRemote.ipa.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build

xcodebuild archive -project AirRemote.xcodeproj -scheme AirRemote \
  -destination 'generic/platform=iOS' -archivePath build/AirRemote.xcarchive \
  MARKETING_VERSION="1.0.$1" CURRENT_PROJECT_VERSION="$1" CODE_SIGNING_ALLOWED=NO > build/archive.log \
  || { grep -E 'error:' build/archive.log || tail -60 build/archive.log; exit 1; }
grep -E '\.swift:.*warning:' build/archive.log | sort -u || true

# An IPA is a zip file with the app in a folder called Payload.
rm -rf build/Payload build/AirRemote.ipa
mkdir build/Payload
cp -R build/AirRemote.xcarchive/Products/Applications/AirRemote.app build/Payload/
(cd build && zip -qry AirRemote.ipa Payload)
ls -l build/AirRemote.ipa
