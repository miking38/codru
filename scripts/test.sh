#!/bin/bash
# Command Line Tools에는 Testing.framework가 기본 검색 경로 밖에 있어 경로를 넘겨준다.
set -euo pipefail
cd "$(dirname "$0")/.."
flags=()
dev="$(xcode-select -p)/Library/Developer"
if [[ -d "$dev/Frameworks/Testing.framework" ]]; then
  flags=(-Xswiftc "-F$dev/Frameworks" -Xlinker "-F$dev/Frameworks"
         -Xlinker -rpath -Xlinker "$dev/Frameworks" -Xlinker -rpath -Xlinker "$dev/usr/lib")
fi
exec swift test ${flags[@]+"${flags[@]}"} "$@"
