#!/usr/bin/env bash
set -euo pipefail

# Run from the repository root. Keep the mobile signing environments separate.
tag=${1:?Pass a published version tag}
[[ "$tag" =~ ^v[0-9]+\.[0-9]+\.[0-9]+(-[a-zA-Z0-9.-]+)?$ ]] || exit 1
flutter build web --target lib/main_web.dart --release --no-web-resources-cdn \
  --base-href /unvindictive.com/app/
out=build/unvindictive.com
mkdir -p "$out/app" "$out/screenshots"
cp -R build/web/. "$out/app/"
cp pages/*.css pages/*.js pages/*.png "$out/"
cp docs/screenshots/*.png "$out/screenshots/"
cp ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-60x60@3x.png "$out/icon.png"
cp output/pdf/training-sheets.pdf output/pdf/camera-test-10m.pdf "$out/"
sed "s/@TAG@/$tag/g" pages/index.html > "$out/index.html"
