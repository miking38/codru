#!/bin/bash
# 릴리스로 빌드해 build/Codru.app을 만들고 서명한다.
set -euo pipefail
cd "$(dirname "$0")/.."

swift build -c release --arch arm64 --product Codru
binary="$(swift build -c release --arch arm64 --show-bin-path)/Codru"

app="build/Codru.app"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$binary" "$app/Contents/MacOS/Codru"
cp Resources/Info.plist "$app/Contents/Info.plist"
cp Resources/AppIcon.icns "$app/Contents/Resources/"
cp -R Resources/ko.lproj Resources/en.lproj "$app/Contents/Resources/"
xattr -cr "$app"

# 인증서 순서: 직접 지정 → "Codru Local Signing" → Apple Development → Developer ID
identity="${CODRU_SIGN_IDENTITY:-}"
if [[ -z "$identity" ]]; then
  found="$(security find-identity -p codesigning 2>/dev/null || true)"
  for name in "Codru Local Signing" "Apple Development" "Developer ID Application"; do
    identity="$(printf '%s\n' "$found" | grep "\"$name" | grep -v -E 'EXPIRED|REVOKED' | head -1 | awk '{print $2}' || true)"
    [[ -n "$identity" ]] && break
  done
fi

if [[ -n "$identity" ]] && codesign --force --sign "$identity" --identifier com.miking38.codru "$app"; then
  echo "certificate" > build/signing
else
  codesign --force --sign - --identifier com.miking38.codru "$app"
  echo "adhoc" > build/signing
fi
codesign --verify --strict "$app"
echo "$app"
