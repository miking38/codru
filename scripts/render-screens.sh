#!/bin/bash
# 가짜 데이터로 README 이미지를 만든다. 실제 화면, 클립보드, 파일은 읽지 않는다.
set -euo pipefail
cd "$(dirname "$0")/.."
swift build
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
.build/debug/Codru --render "$work"
mkdir -p docs/images
for lang in ko en; do
  cp "$work/hero-$lang-light.png" "docs/images/hero-$lang.png"
  cp "$work/links-$lang-light.png" "docs/images/links-$lang.png"
  cp "$work/slack-$lang-light.png" "docs/images/slack-$lang.png"
  cp "$work/images-$lang-dark.png" "docs/images/images-$lang-dark.png"
  cp "$work/settings-$lang-light.png" "docs/images/settings-$lang.png"
  cp "$work/welcome-$lang-light.png" "docs/images/welcome-$lang.png"
done
ls docs/images
