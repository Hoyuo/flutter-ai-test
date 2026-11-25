# attendance_app: Patrol + Fake 백엔드 테스트 스파이크

E2E/위젯 테스트를 unit test처럼 AAA(Arrange/Act/Assert)로 쓰기 위한 최소 구조.

## 구조

```
lib/
  di.dart                 get_it 설정. configureDependencies(httpAdapter:)로 Dio 네트워크 계층만 교체
  keys.dart               위젯 Key 상수 (K.clockInButton …). 없는 키는 컴파일 에러
test_support/             위젯 테스트와 Patrol E2E가 공유하는 테스트 키트
  fake_backend.dart       Dio HttpClientAdapter 구현. 라우팅, 요청 기록, FakeClock
  fake_attendance_api.dart  도메인 Fake 서버: 상태 = 필드, 케이스 = named constructor
  test_kit.dart           $.pumpApp(backend:)
test/                     위젯 테스트 (patrolWidgetTest, 에뮬레이터 불필요, 수 초)
patrol_test/              Patrol E2E (patrolTest, 실기기/에뮬레이터)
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
