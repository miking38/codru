#!/bin/bash
# 아이콘을 다시 그린다. 결과물은 저장소에 커밋한다.
set -euo pipefail
cd "$(dirname "$0")/.."
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
swift scripts/make-icon.swift "$work/AppIcon.iconset"
iconutil -c icns "$work/AppIcon.iconset" -o Resources/AppIcon.icns
mkdir -p docs/images
cp "$work/AppIcon.iconset/icon_128x128@2x.png" docs/images/icon.png
echo "Resources/AppIcon.icns, docs/images/icon.png"
