#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
app=.build/Drawers.app
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" .build/Drawers.iconset
swift build -c release
cp .build/release/Drawers "$app/Contents/MacOS/"
cp Resources/Info.plist "$app/Contents/"
cp LICENSE NOTICE Resources/*-LICENSE.txt Resources/Tucson-Hampton-Grey.svg "$app/Contents/Resources/"
swift Resources/Icon.swift .build/Drawers.iconset
iconutil -c icns .build/Drawers.iconset -o "$app/Contents/Resources/Drawers.icns"
codesign --force --sign "${SIGN_IDENTITY:--}" --options runtime --timestamp=none "$app"
codesign --verify --strict --verbose=2 "$app"
