#!/bin/zsh
# Builds Parrot.app. Usage: ./build.sh [release|debug]   (default: release)
set -euo pipefail
cd "${0:A:h}"
CONFIG=${1:-release}
APP=build/$CONFIG/Parrot.app
M=vendor/tinyasr/models

(cd vendor/tinyasr && MACOSX_DEPLOYMENT_TARGET=14.0 cargo build --release --features c-api --quiet)
swift build -c $CONFIG --product Parrot

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" Resources/Models
for f in silero_vad.onnx tinypar.tpar tinylid.bin en-es-it-pt.tzf; do
  [[ -f Resources/Models/$f ]] || gunzip -kc $M/$f.gz > Resources/Models/$f
done
if [[ ! -f Resources/AppIcon.icns ]]; then
  mkdir -p build
  swiftc -parse-as-library Sources/Parrot/ParrotArt.swift scripts/make_icon.swift -o build/make_icon
  build/make_icon build/AppIcon.iconset
  iconutil -c icns build/AppIcon.iconset -o Resources/AppIcon.icns
fi
cp ".build/$CONFIG/Parrot" "$APP/Contents/MacOS/"
cp -R Resources/Models Resources/Fonts Resources/packs.json Resources/AppIcon.icns "$APP/Contents/Resources/"
cp vendor/tinyasr/LICENSE "$APP/Contents/Resources/TinyASR-LICENSE.txt"
cp Resources/Silero-LICENSE.txt "$APP/Contents/Resources/"
cp Resources/Info.plist "$APP/Contents/Info.plist"

# The test build has its own identity, so it never disturbs the real app's permissions.
[[ $CONFIG == debug ]] && plutil -replace CFBundleIdentifier -string dev.parrot.dictation.debug "$APP/Contents/Info.plist"

# Signed for this Mac only. Set SIGN_ID to a certificate name to use your own key;
# macOS then remembers permissions across rebuilds, but may ask you for the key.
codesign --force --options runtime --entitlements Resources/Parrot.entitlements --sign "${SIGN_ID:--}" "$APP"
echo "Built $PWD/$APP"
