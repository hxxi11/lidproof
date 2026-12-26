#!/bin/bash
# Builds build/Lidproof.app and build/Lidproof.zip. Needs macOS 13+ and the Xcode command line tools.
#   UNIVERSAL=1  build for both Apple silicon and Intel (needs full Xcode)
#   VERSION=1.2  set the version number
set -euo pipefail
cd "$(dirname "$0")/.."
flags=(-c release)
if [[ "${UNIVERSAL:-0}" == 1 ]]; then flags+=(--arch arm64 --arch x86_64); fi
swift build "${flags[@]}" --product Lidproof
binary="$(swift build "${flags[@]}" --show-bin-path)/Lidproof"

app=build/Lidproof.app
rm -rf build/Lidproof.app build/Lidproof.zip build/AppIcon.iconset
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" build/AppIcon.iconset
cp "$binary" "$app/Contents/MacOS/Lidproof"
cp scripts/lidproof "$app/Contents/Resources/lidproof"
sed "s/__VERSION__/${VERSION:-0.0.0}/" resources/Info.plist > "$app/Contents/Info.plist"
for size in 16 32 128 256 512; do
  sips -z $size $size resources/icon.png --out "build/AppIcon.iconset/icon_${size}x${size}.png" >/dev/null
  sips -z $((size * 2)) $((size * 2)) resources/icon.png --out "build/AppIcon.iconset/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns build/AppIcon.iconset -o "$app/Contents/Resources/AppIcon.icns"
codesign --force --sign "${SIGN_IDENTITY:--}" --options runtime "$app"
ditto -c -k --keepParent "$app" build/Lidproof.zip
echo "Built $app"
