# flutter-ai-test: Patrol E2E 테스트 작성 스킬

Flutter 앱의 Jira 티켓 하나마다 PRD를 읽고 Patrol E2E 테스트를 만들어 기기에서 돌리는 Claude Code 스킬이다.
서버 응답은 별도 저장소 [jira-mock-server](https://github.com/Hoyuo/jira-mock-server)가 준다. 테스트는 약한 모델(Haiku, Sonnet)이 써도 되도록 게이트 스크립트가 규칙을 강제한다.

설계 기준은 [docs/DESIGN.md](docs/DESIGN.md)다. 이 README와 어긋나면 설계 문서가 맞다.

## 구성

```
.claude/skills/
  flutter-test-setup/     앱 하나에 한 번: 목 서버 연결, Patrol 네이티브 설정, pumpApp 헬퍼, 공통 목
  flutter-test-write/     티켓 하나마다: 기대 동작 목록 → 목 응답 → Patrol 테스트 → 기기 실행 → 게이트
    scripts/ftw.py        게이트. check 가 PASS 를 출력해야 작업이 끝난다
.claude/settings.json     게이트 훅 (작업 중 목록·.test_work/ 편집 차단, PASS 전에 끝내면 되돌려 보냄)
docs/DESIGN.md            설계와 검증 기록
```

루트의 `lib/`, `test/`, `test_support/`, `patrol_test/` 는 옛 설계(위젯 테스트 + 앱 안의 Fake 서버)로 만든 출근 앱 실험이다. 지금 스킬은 쓰지 않는다.

## 쓰는 법

대상 앱 저장소에 `.claude/skills/` 를 복사한 뒤 Claude Code에서:

```
/flutter-test-setup                                   # 앱마다 한 번
/flutter-test-write FD-102 docs/PRD-FD-102.md emulator-5554
```

필요한 것: Flutter, `patrol_cli`(`~/.pub-cache/bin`), Android 에뮬레이터 또는 iOS 시뮬레이터, Python 3, 앱의 `pubspec.yaml` 에 `mock_server_flutter` git 의존성.

## 게이트가 막는 것

- 잠근 기대 동작 목록(`test_plans/<티켓>.md`) 수정. 목록 문장이 너무 길거나(Android 러너가 멈춤) 화면 문구에 자리표시자(`<storeName>`, `약 N분`)가 있으면 잠기지 않는다
- `lib/` 에서 Key 추가 외의 변경
- `expect` 삭제나 약화, `skip`, `sleep`, 목록과 다른 테스트 이름, 빠진 테스트, 다른 티켓 파일 변경
- 앱이 보낸 요청이나 서버 상태를 확인하지 않는 테스트가 절반을 넘는 경우
- 기기에서 실행하지 않았거나(`Total: 0`) 등록하지 않은 실패 테스트가 있는 경우
- 버그 검출력 확인(`mutate`)이 2번 미만인 경우. 통과하던 테스트의 절반 넘게를 함께 깨는 변이는 세지 않는다

실패한 테스트는 고쳐서 숨기지 않고 "앱 버그 의심"으로 등록해 보고서에 남긴다. 그래서 `PASS` 는 "테스트 작업이 규칙대로 끝났다"는 뜻이고, 앱 버그 의심이 있으면 첫 줄에 그 수가 나온다.

사람이 작업을 중단하려면: `FTW_HUMAN=1 python3 .claude/skills/flutter-test-write/scripts/ftw.py abort <티켓>` (모델은 실행할 수 없다)
