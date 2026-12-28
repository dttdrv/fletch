#!/bin/bash
# Builds dist/Fletch.app, and Fletch.zip and Fletch.dmg for a release. Pass "debug" for a debug build of this Mac's architecture only.
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/env.sh

version=$(cat VERSION)
flags=(-c release --arch arm64 --arch x86_64)
[[ "${1:-}" == debug ]] && flags=(-c debug)
scripts/build.sh "${flags[@]}"
bin=$(swift build "${flags[@]}" --show-bin-path 2>/dev/null)

app=dist/Fletch.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$bin/Fletch" "$app/Contents/MacOS/"
cp -R packs "$app/Contents/Resources/"
cp gallery/index.json "$app/Contents/Resources/gallery.json"
if [[ ! dist/Fletch.icns -nt design/icon.svg ]]; then
  swift scripts/icon.swift design/icon.svg dist/Fletch.iconset
  iconutil -c icns dist/Fletch.iconset -o dist/Fletch.icns
fi
cp dist/Fletch.icns "$app/Contents/Resources/"
sed "s/@VERSION@/$version/g" scripts/Info.plist > "$app/Contents/Info.plist"
plutil -lint -s "$app/Contents/Info.plist"

# macOS draws the old controls for apps marked with an old SDK, and SwiftPM writes the minimum version there
binary="$app/Contents/MacOS/Fletch"
vtool -set-build-version macos 15.0 "$(xcrun --show-sdk-version)" -replace -output "$binary.new" "$binary" 2> /dev/null
mv "$binary.new" "$binary"

# "-" signs for this Mac only. Set SIGN_IDENTITY to an Apple developer certificate for a normal first launch elsewhere.
codesign --force --sign "${SIGN_IDENTITY:--}" ${SIGN_IDENTITY:+--options runtime --timestamp} "$app"
codesign --verify --strict "$app"
if [[ "${1:-}" != debug ]]; then
  ditto -c -k --keepParent "$app" dist/Fletch.zip
  # the window of the disk image: its size, the places of the icons and the background are in DS_Store
  disk=$(mktemp -d)
  cp -R "$app" "$disk/"
  ln -s /Applications "$disk/Applications"
  cp scripts/disk/DS_Store "$disk/.DS_Store"
  cp scripts/disk/background.tiff "$disk/.background.tiff"
  hdiutil create -quiet -ov -volname Fletch -srcfolder "$disk" -fs HFS+ -format UDZO dist/Fletch.dmg
  rm -r "$disk"
fi
echo "$app $version"
