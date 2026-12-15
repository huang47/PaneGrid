#!/bin/bash
set -eu
cd "$(dirname "$0")"
app=build/PaneGrid.app
mkdir -p "$app/Contents/MacOS"
icons=build/PaneGrid.iconset
mkdir -p "$app/Contents/Resources" "$icons"
cp Editor.html "$app/Contents/Resources/"
for size in 16 32 128 256 512; do
  sips -z "$size" "$size" assets/PaneGrid.png --out "$icons/icon_${size}x${size}.png" >/dev/null
  pixels=$((size * 2))
  sips -z "$pixels" "$pixels" assets/PaneGrid.png --out "$icons/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "$icons" -o "$app/Contents/Resources/PaneGrid.icns"
cp Info.plist "$app/Contents/"
xcrun swiftc -target arm64-apple-macos14.0 -O main.swift -o "$app/Contents/MacOS/PaneGrid"
codesign --force "${TIMESTAMP:---timestamp=none}" --options runtime --sign "${SIGN_ID:--}" "$app"
codesign --verify --strict "$app"
"$app/Contents/MacOS/PaneGrid" --test
