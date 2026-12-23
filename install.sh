#!/bin/bash
# 챙겨(Codru)를 빌드해 응용 프로그램 폴더에 설치한다.
set -euo pipefail
cd "$(dirname "$0")"

language="${LC_ALL:-${LANG:-}}"
[[ "$(defaults read -g AppleLanguages 2>/dev/null || true)" == *'"ko'* ]] && language="ko"
say() { if [[ "$language" == ko* ]]; then echo "$1"; else echo "$2"; fi; }
fail() { say "$1" "$2" >&2; exit 1; }

[[ "$(uname -s)" == "Darwin" ]] || fail "macOS에서만 설치할 수 있어요." "Codru runs on macOS only."
# Rosetta로 연 터미널에서도 실제 칩을 확인한다.
[[ "$(sysctl -n hw.optional.arm64 2>/dev/null || echo 0)" == "1" ]] ||
  fail "Apple Silicon(M1 이후) 맥이 필요해요. 이 맥은 인텔 프로세서라 설치할 수 없어요." \
       "Codru needs a Mac with Apple Silicon (M1 or later). This Mac has an Intel processor."
version="$(sw_vers -productVersion)"
[[ "${version%%.*}" -ge 14 ]] ||
  fail "macOS 14 이상이 필요해요. 지금은 $version 이에요." "Codru needs macOS 14 or later. This Mac runs $version."
xcode-select -p >/dev/null 2>&1 && xcrun --find swift >/dev/null 2>&1 ||
  fail "Command Line Tools가 필요해요. 'xcode-select --install'로 설치한 뒤 다시 실행해주세요." \
       "Command Line Tools are required. Run 'xcode-select --install', then try again."
swift_version="$(xcrun swift --version 2>/dev/null | sed -nE 's/.*Swift version ([0-9]+).*/\1/p' | head -1)"
[[ "${swift_version:-0}" -ge 6 ]] ||
  fail "Swift 6 이상이 필요해요. 소프트웨어 업데이트에서 Command Line Tools를 16 이상으로 올려주세요." \
       "Swift 6 or later is required. Update Command Line Tools to version 16 or later in Software Update."

say "빌드하고 있어요. 처음에는 1~2분 걸릴 수 있어요." "Building. The first time can take a minute or two."
./scripts/build-app.sh

target="/Applications"
[[ -w "$target" ]] || target="$HOME/Applications"
mkdir -p "$target"
app="$target/Codru.app"

if [[ -e "$app" ]]; then
  id="$(defaults read "$app/Contents/Info" CFBundleIdentifier 2>/dev/null || true)"
  [[ "$id" == "com.miking38.codru" ]] ||
    fail "$app 자리에 다른 앱이 있어 멈췄어요." "Stopped: a different app is already at $app."
fi

# 실행 중이면 끝내고 바꾼다.
running() { pgrep -f "^$app/Contents/MacOS/Codru" >/dev/null; }
if running; then
  pkill -f "^$app/Contents/MacOS/Codru" || true
  for _ in $(seq 20); do running || break; sleep 0.2; done
fi

# 새 앱을 옆에 다 복사한 뒤 바꿔, 중간에 멈춰도 기존 앱이 남게 한다.
staged="$target/.Codru.app.new"
rm -rf "$staged"
ditto build/Codru.app "$staged"
rm -rf "$app"
mv "$staged" "$app"

say "설치했어요: $app" "Installed: $app"
if [[ "$(cat build/signing)" == "adhoc" ]]; then
  say "임시 서명으로 설치했어요. 입력 모니터링을 켜서 쓴다면 업데이트한 뒤 다시 허용해야 할 수 있어요. README의 '문제 해결'을 봐주세요." \
      "Signed ad hoc. If you use Input Monitoring, you may need to allow it again after an update (see Troubleshooting in the README)."
fi
if [[ "${CODRU_NO_OPEN:-}" != "1" ]]; then
  open "$app"
  say "메뉴바의 서랍 아이콘을 확인해보세요." "Look for the drawer icon in the menu bar."
fi
