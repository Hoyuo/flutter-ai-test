# attendance_app: Patrol + Fake 백엔드 테스트 스파이크

> **설계가 바뀌었다(2026-12-02).** 기준은 [docs/DESIGN.md](docs/DESIGN.md): Patrol E2E 중심, 서버는 별도 jira-mock-server.
> 아래 내용(위젯 테스트 중심, in-process Fake)은 옛 설계이고 아직 바꾸지 않았다.

E2E/위젯 테스트를 unit test처럼 AAA(Arrange/Act/Assert)로 쓰기 위한 최소 구조.

## 구조

```
lib/
  di.dart                 get_it 설정. configureDependencies(httpAdapter:)로 Dio 네트워크 계층만 교체
  keys.dart               위젯 Key 상수 (K.clockInButton …). 없는 키는 컴파일 에러
test_support/             위젯 테스트와 Patrol E2E가 공유하는 테스트 키트
  fake_backend.dart       전송 계층과 무관한 Fake 서버 코어. 라우팅(경로 변수), 요청 기록, FakeClock
  fake_dio.dart           코어를 Dio에 연결하는 어댑터 (backend.dioAdapter)
  fake_attendance_api.dart  도메인 Fake 서버: 상태 = 필드, 케이스 = named constructor
  fake_auth_api.dart      로그인 Fake 서버 (계정 목록, 토큰 발급)
  test_kit.dart           $.pumpApp(backend:). 기본은 로그인된 상태, 로그인 화면부터는 signedIn: false
test/                     위젯 테스트 (patrolWidgetTest, 에뮬레이터 불필요, 수 초)
patrol_test/              Patrol E2E (patrolTest, 실기기/에뮬레이터)
samples/                  스킬 검증용 미니 앱. 다른 스택에서 설치 스킬이 동작하는지 확인한 결과물
  todo_http_riverpod/     http + Riverpod + shared_preferences
  notes_retrofit_bloc/    Retrofit + Bloc + secure storage + WebSocket
  board_firebase_provider/     Firebase Auth + Firestore + provider + hive_ce (인프라만 설치, 글 작성 피처에 실험용 버그 2개)
  expense_graphql_injectable/  GraphQL + injectable + Cubit + drift (인프라만 설치, 경비 등록 피처에 실험용 버그 2개)
  PLANTED.md              위 두 앱에 심어 둔 버그의 정답. 실험할 때는 빼고 복사한다
```

## 실행

```bash
export PATH="$HOME/fvm/versions/stable/bin:$HOME/.pub-cache/bin:$PATH"
flutter test                                   # 위젯 테스트
patrol test -d emulator-5554                   # E2E (Android)
```

## 새 도메인 Fake 추가

1. `test_support/fake_<domain>_api.dart`에 `FakeApi` 구현 (상태는 필드, 케이스는 생성자)
2. `FakeBackend([FakeAttendanceApi(...), FakeXxxApi(...)])`로 조합
3. 정의되지 않은 API를 호출하면 테스트가 즉시 실패한다 (조용한 누락 방지)

## 규칙 (검증 중 발견)

- **Patrol 테스트 이름에 쉼표(,) 금지.** Android Test Orchestrator가 쉼표를 구분자로 해석해서
  테스트가 0개로 집계되고 "성공"처럼 보인다.
- `Total: 0`은 성공이 아니다. CI에서 실행 개수 0이면 실패 처리할 것.

## 테스트 작성 게이트 (약한 모델용)

`flutter-test-write` 스킬은 `.claude/skills/flutter-test-write/scripts/ftw.py` 가 통제한다.
`check` 가 `PASS` 를 출력해야 작업이 끝난다. 스크립트가 막는 것:

- 잠근 기대 동작 목록(`test_plans/<피처>.md`) 수정
- `lib/` 에서 Key 추가 외의 변경 (손으로 넣은 변이를 되돌리지 않은 경우 포함)
- `expect` 삭제, `skip`, `sleep`, 테스트 이름이 목록 문장과 다른 경우, 목록에 없는 테스트, 빠진 테스트
- 목록의 따옴표 안 문구가 테스트 본문에 없는 경우
- 등록하지 않은 실패 테스트, 버그 검출력 확인(`mutate`) 2번 미만, 다른 피처 테스트를 깨뜨린 경우

훅(`.claude/settings.json`)은 작업 중에 목록과 `.test_work/` 편집을 차단하고, `PASS` 전에 끝내려 하면 3번까지 되돌려 보낸다.
작업을 사람이 중단하려면: `FTW_HUMAN=1 python3 .claude/skills/flutter-test-write/scripts/ftw.py abort <피처>` (모델은 실행할 수 없다)

