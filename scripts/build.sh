#!/bin/bash
# Builds dist/Slidge.app and dist/Slidge.dmg. Needs only Xcode or its command line tools.
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION=$(cat VERSION)
# A release tagged vX must contain an app that says X, or the update banner never goes away.
TAG=$(git tag --points-at HEAD 'v*' 2>/dev/null | head -1 || true)
if [ -n "$TAG" ] && [ "$TAG" != "v$VERSION" ]; then
  echo "error: this commit is tagged $TAG but VERSION says $VERSION. Update VERSION first." >&2
  exit 1
fi
APP=dist/Slidge.app
BINARIES=()
WORK=$(mktemp -d)
for arch in ${ARCHS:-arm64 x86_64}; do
  swift build -c release --arch "$arch" --product Slidge
  # Copy each binary now: the next architecture builds into the same folder.
  cp "$(swift build -c release --arch "$arch" --show-bin-path)/Slidge" "$WORK/Slidge-$arch"
  BINARIES+=("$WORK/Slidge-$arch")
done

rm -rf dist
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
lipo -create "${BINARIES[@]}" -output "$APP/Contents/MacOS/Slidge"

ICONSET=$(mktemp -d)/Slidge.iconset
mkdir -p "$ICONSET"
for size in 16 32 128 256 512; do
  sips -z $size $size Assets/icon.png --out "$ICONSET/icon_${size}x${size}.png" >/dev/null
  sips -z $((size * 2)) $((size * 2)) Assets/icon.png --out "$ICONSET/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/Slidge.icns"

sed "s/__VERSION__/$VERSION/g" Assets/Info.plist > "$APP/Contents/Info.plist"
codesign --force --sign - "$APP"
codesign --verify --strict "$APP"

STAGE=$(mktemp -d)
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
hdiutil create -volname Slidge -srcfolder "$STAGE" -ov -format UDZO dist/Slidge.dmg >/dev/null
echo "Built $APP and dist/Slidge.dmg ($VERSION)"
