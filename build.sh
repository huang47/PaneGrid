#!/bin/bash
set -eu
cd "$(dirname "$0")"
app=build/PaneGrid.app
mkdir -p "$app/Contents/MacOS"
cp Info.plist "$app/Contents/"
xcrun swiftc -target arm64-apple-macos14.0 -O main.swift -o "$app/Contents/MacOS/PaneGrid"
codesign --force --timestamp=none --options runtime --sign "${SIGN_ID:--}" "$app"
codesign --verify --strict "$app"
"$app/Contents/MacOS/PaneGrid" --test
