# 챙겨 (Codru)

⌘C를 두 번 누르면 챙겨두고, 스크린샷은 알아서 챙기고, 기간이 지나면 스스로 비우는 macOS 메뉴바 앱.
요구사항은 docs/SPEC.md, 설계는 docs/ARCHITECTURE.md, 선택 기록은 docs/DECISIONS.md.

## 명령
- 빌드: `swift build`
- 테스트: `./scripts/test.sh` (Command Line Tools만 있어도 동작. 인자는 `swift test`로 전달)
- 앱 번들 만들기: `./scripts/build-app.sh` → `build/Codru.app`
- 설치: `./install.sh`, 삭제: `./uninstall.sh`
- 데모 실행(임시 폴더, 가짜 데이터, 감시 없음): `.build/debug/Codru --demo`
- 화면 이미지 생성: `./scripts/render-screens.sh`
- 아이콘 생성: `./scripts/make-icon.sh`

## 구조
- `Sources/CodruCore`: 감지, 분류, 만료, 저장. UI를 넣지 않는다
- `Sources/Codru`: 메뉴바, 창, 권한, 이벤트 연결
- `Tests/CodruCoreTests`: Swift Testing

## 코딩 규칙
- 외부 의존성과 네트워크 코드를 추가하지 않는다
- 원본 파일은 사본 검증이 끝난 뒤에만 제거한다. 실패하면 언제나 원본을 남긴다
- ⌘C와 캡처 단축키 외의 키는 저장하거나 기록하지 않는다. 클립보드 내용을 로그로 남기지 않는다
- 사용자 문구는 `L("한국어", "English")`로 두 언어를 함께 쓴다. 짧고 다정하게
- 시간은 주입받아 테스트에서 기다리지 않게 한다
- 테스트는 임시 폴더와 이름 있는 전용 클립보드만 쓴다. `NSPasteboard.general`과 실제 바탕화면 금지

## 진행 방식
- 권장안은 미리 승인됨. 묻지 말고 단순하고 안전한 쪽을 골라 docs/DECISIONS.md에 "결정 / 이유"로 적는다
- main에 의미 있는 단위로 커밋하고 push한다
- 같은 문제로 3번 실패하면 기록하고 나머지를 진행한다
- 사용자가 직접 할 일은 모아서 마지막에 알린다
- 금지: force push, 저장소 밖 파일 삭제, sudo, 시스템 설정 변경, 인증서·개인 경로·계정 정보 커밋
