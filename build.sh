#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
export CLANG_MODULE_CACHE_PATH="$PWD/.build/modules"
swift build -c release --cache-path .build/cache
mkdir -p dist
stage=$(mktemp -d "$PWD/.build/package.XXXXXXXX")
trap 'rm -rf -- "$stage"' EXIT
app="$stage/Snapper.app"
icons="$stage/AppIcon.iconset"
mkdir -p "$icons" "$app/Contents/MacOS" "$app/Contents/Resources"
swift Tools/Icon.swift "$icons"
iconutil -c icns "$icons" -o "$app/Contents/Resources/AppIcon.icns"
cp Tools/Info.plist "$app/Contents/Info.plist"
cp LICENSE "$app/Contents/Resources/LICENSE"
# SwiftPM's local debug symbols include absolute paths to the build machine.
strip -S -x -o "$app/Contents/MacOS/Snapper" .build/release/Snapper
plutil -lint "$app/Contents/Info.plist"
codesign --force --sign - "$app"
codesign --verify --strict --verbose=2 "$app"
ditto -c -k --norsrc --noextattr --noqtn --keepParent "$app" "$stage/Snapper.zip"
if [[ -e dist/Snapper.app ]]; then
    mv dist/Snapper.app "$stage/previous.app"
fi
mv "$app" "$stage/Snapper.zip" dist/
echo "Built $PWD/dist/Snapper.app and $PWD/dist/Snapper.zip"
