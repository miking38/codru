#!/bin/bash
# 챙겨(Codru)를 삭제한다. 챙겨둔 데이터는 물어본 뒤에만 지운다.
set -euo pipefail

language="${LC_ALL:-${LANG:-}}"
[[ "$(defaults read -g AppleLanguages 2>/dev/null || true)" == *'"ko'* ]] && language="ko"
say() { if [[ "$language" == ko* ]]; then echo "$1"; else echo "$2"; fi; }

id="com.miking38.codru"
data="$HOME/Library/Application Support/Codru"
found=0
for app in "/Applications/Codru.app" "$HOME/Applications/Codru.app"; do
  [[ -d "$app" ]] || continue
  [[ "$(defaults read "$app/Contents/Info" CFBundleIdentifier 2>/dev/null || true)" == "$id" ]] || continue
  found=1
  pkill -f "^$app/Contents/MacOS/Codru" || true
  # 로그인 항목 등록을 먼저 푼다.
  "$app/Contents/MacOS/Codru" --unregister-login >/dev/null 2>&1 || true
  rm -rf "$app"
  say "앱을 삭제했어요: $app" "Removed: $app"
done
[[ $found == 1 ]] || say "설치된 앱이 없어요." "Codru is not installed."

if [[ -d "$data" ]]; then
  say "챙겨둔 텍스트와 이미지가 남아 있어요: $data" "Your kept text and images are still here: $data"
  printf '%s' "$(say "이것도 완전히 지울까요? 되돌릴 수 없어요. [y/N] " "Delete them permanently? This can't be undone. [y/N] ")"
  answer=""
  read -r answer || true
  if [[ "$answer" =~ ^[Yy]$ ]]; then
    rm -rf "$data"
    defaults delete "$id" >/dev/null 2>&1 || true
    say "데이터와 설정도 지웠어요." "Data and settings deleted."
  else
    say "데이터는 그대로 뒀어요." "Data kept."
  fi
fi
say "시스템 설정의 입력 모니터링 목록에 Codru가 남아 있으면 − 버튼으로 지울 수 있어요." \
    "If Codru still appears under Input Monitoring in System Settings, remove it with the − button."
