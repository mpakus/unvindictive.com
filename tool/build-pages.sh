#!/usr/bin/env bash
set -euo pipefail

# Run from the repository root. Keep the mobile signing environments separate.
tag=${1:?Pass a published version tag}
[[ "$tag" =~ ^v[0-9]+\.[0-9]+\.[0-9]+(-[a-zA-Z0-9.-]+)?$ ]] || exit 1
flutter build web --target lib/main_web.dart --release --no-web-resources-cdn
out=build/unvindictive.com
mkdir -p "$out/app" "$out/screenshots" "$out/upright90"
cp -R build/web/. "$out/app/"
cp pages/*.css pages/*.js pages/*.png "$out/"
cp pages/upright90/*.webp pages/upright90/*.3mf "$out/upright90/"
cp docs/screenshots/*.png "$out/screenshots/"
cp ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-60x60@3x.png "$out/icon.png"
cp output/pdf/training-sheets.pdf output/pdf/camera-test-10m.pdf "$out/"
sed "s/@TAG@/$tag/g" pages/index.html > "$out/index.html"

# Render the same headings and paragraphs the offline app reads, even without JS.
python3 - "$out/privacy.html" <<'PY'
from html import escape
from pathlib import Path
import sys

blocks = Path("docs/privacy.md").read_text(encoding="utf-8").strip().split("\n\n")
body = []
for block in blocks[1:]:
    tag = "h2" if block.startswith("## ") else "p"
    text = escape(block.removeprefix("## "))
    text = text.replace("renat@aomega.co", '<a href="mailto:renat@aomega.co">renat@aomega.co</a>')
    body.append(f"<{tag}>{text}</{tag}>")
template = Path("pages/privacy.html").read_text(encoding="utf-8")
Path(sys.argv[1]).write_text(template.replace("<!-- policy -->", "\n    ".join(body)), encoding="utf-8")
PY
