# 설계

```
CodruCore (UI 없음, 테스트 대상)          Codru (메뉴바 앱)
  DoubleTapDetector  두 번 누름 판정         KeyMonitor         읽기 전용 이벤트 탭
  ClipboardFollower  복사할 때마다 감지
  ClipboardSettler   복사 반영 대기          CopyCoordinator    ⌘C+C, 클립보드 캡처
  LinkInfo           링크를 사이트와 주소로 분석
  LinkFinder         문장 속 주소 찾기
  SlackLink          Slack 주소 분석
  PasteboardReader   클립보드 해석·숨김 제외   CaptureCoordinator 폴더 감시와 가져오기
  CaptureShortcuts   시스템 캡처 단축키 해석   LibraryModel       화면 상태
  FolderScanner      새 캡처 찾기·쓰기 완료    LibraryView 등     SwiftUI 화면
  ItemStore          저장·검증·만료·복구      DemoRenderer       가짜 데이터 렌더링
```

## 흐름
- **복사할 때마다(기본)**: 0.2초마다 changeCount 확인 → `ClipboardFollower` → `PasteboardReader` → `ItemStore`.
  키를 보지 않아 권한이 필요 없다. 보관함에서 다시 복사한 내용은 표시를 보고 건너뛴다
- **⌘C+C(선택)**: 이벤트 탭 → `KeyClassifier`가 ⌘C와 캡처 단축키만 통과 → `DoubleTapDetector` →
  `ClipboardSettler`가 두 번째 복사 반영을 기다림 → `PasteboardReader` → `ItemStore`
- **캡처 파일**: 폴더 변화 → `FolderScanner`(기준선에 없고, 실행 뒤 생겼고, 캡처로 식별되고, 쓰기가 끝난 것) →
  `ItemStore.addFile`(복사 → SHA-256 비교 → 목록 저장) → 설정이 "옮기기"면 원본이 그대로인지 다시 보고 제거
- **캡처 클립보드**: 캡처 단축키 → 최대 3분간 클립보드 변화를 확인 → 캡처 형태의 이미지면 저장
- **만료**: 실행 직후, 1분마다, 깨어날 때 `ItemStore.sweep`

## 저장 구조
`~/Library/Application Support/Codru` (권한 0700)
```
index.json            목록(본문 제외)
Text/<id>/text.txt    텍스트, 링크
Images/<id>/<이름>     스크린샷, 이미지, 화면 녹화
Files/<id>/<이름>      그 외 파일
.incoming/            복사 중인 파일. 검증이 끝나면 제자리로 이름만 바꿈
```
목록이 깨지거나 빠진 항목은 폴더를 읽어 다시 등록한다. 앱 사본에는 확장 속성 표시를 남겨,
보관함에서 바탕화면으로 꺼낸 파일을 다시 가져가지 않는다.

## 스레드
키 감지는 전용 스레드, 파일 작업은 직렬 큐, 화면은 메인 스레드. `ItemStore`는 내부 잠금으로 보호한다.
