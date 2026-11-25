---
name: flutter-test-write
description: 피처 하나에 대해 PRD/AC, Figma, OpenAPI, git diff를 읽고 Fake 백엔드와 AAA 패턴 테스트(위젯 테스트 중심, 필요 시 Patrol E2E)를 작성, 실행, 검증한다. "이 피처 테스트 만들어줘", "테스트 작성", "flutter-test-write <피처>" 요청 시 사용. 인프라가 없으면 먼저 flutter-test-setup을 실행한다.
argument-hint: <피처명> [PRD/AC 경로나 링크] [--base <브랜치/커밋>]
---

# 피처 테스트 작성

인프라 전제: `test_support/fake_backend.dart`, `test_support/test_kit.dart`, Key 상수 파일이 있어야 한다. 없으면 중단하고 `flutter-test-setup`을 안내한다.

예시는 `examples/` 폴더를 본다: Fake API, 위젯 테스트, E2E. 새 코드는 이 예시들과 같은 모양으로 쓴다.

## 1. 범위 파악

- `git diff <base>...HEAD --stat`로 변경 파일을 확인한다. base 기본값은 main.
- 이 피처가 건드리는 화면, API(경로와 메서드), 상태를 정리한다.
- 입력 자료(PRD, AC, Figma, OpenAPI)가 없거나 모호하면 추측으로 채우지 말고 "가정"으로 명시한다.

## 2. 기대 동작 목록 먼저 (오라클 분리, 가장 중요)

**구현 코드(`lib/`)를 읽기 전에** PRD, AC, Figma, OpenAPI만 보고 기대 동작 목록을 작성한다. 저장 위치는 `test_plans/<피처>.md`이다.

```
- [B1] 출근 전 상태에서 출근 버튼을 누르면 '근무 중'으로 바뀐다 (출처: PRD 3.1)
- [B2] 이미 출근한 상태면 출근 버튼이 비활성화된다 (출처: AC-2)
- [B3] 서버 오류 시 에러 문구를 보여주고 상태는 유지된다 (출처: 가정, PRD에 없음)
```

- 각 항목의 **기대값은 이 목록에서만** 가져온다. 구현을 보고 기대값을 정하지 않는다.
- 정상 경로뿐 아니라 에러(4xx, 5xx), 빈 데이터, 중복 동작도 최소 1개씩 포함한다.
- 엄격하게 분리하려면 PRD만 넘긴 서브에이전트에게 이 목록을 작성시킨다.

## 3. Fake 작성 또는 확장

- 도메인별로 `test_support/fake_<domain>_api.dart` 하나를 둔다. 이미 있으면 확장하고, 새로 만들지 않는다.
- **상태는 필드**로 둔다. 쓰기 API가 필드를 바꾸면 이후 읽기 API가 바뀐 값을 응답한다.
- **케이스는 named constructor**로 만든다: `FakeXxxApi()`, `.alreadyIn()`, `.serverError()`.
- 응답 형태는 OpenAPI 스펙의 필드명, 타입, enum을 그대로 따른다. 스펙이 없으면 실제 DTO의 `fromJson`을 기준으로 삼고, 그 사실을 보고에 적는다.
- 시간은 `FakeClock`으로 고정한다. `DateTime.now()`는 금지한다.

## 4. 테스트 레벨 선택

| 기대 동작 | 레벨 | 위치 |
|---|---|---|
| 화면 상태, 분기, 입력 검증, 에러 표시 (대부분) | `patrolWidgetTest` | `test/` |
| 권한 팝업, 홈/백그라운드, 딥링크, 알림 등 네이티브 연동, 핵심 사용자 여정 | `patrolTest` | `patrol_test/` |

E2E는 피처당 0~1개를 기본으로 한다. 위젯 테스트로 검증할 수 있는 것은 E2E로 만들지 않는다.

## 5. 테스트 작성 규칙

- 형식은 AAA이다. `// Arrange`, `// Act`, `// Assert` 주석을 쓰고, 테스트 이름은 기대 동작 목록의 문장을 그대로 쓴다.
- **테스트 이름에 쉼표(,) 금지.** Android Orchestrator가 이름을 쪼개서 테스트가 0개 실행된다.
- 셀렉터는 `K.xxx` 상수만 쓴다. 필요한 Key가 없으면 `lib/`의 위젯에 Key를 추가하고 K에 등록한다. 앱 로직은 바꾸지 않는다.
- Assert에는 UI 검증과 함께, 의미가 있으면 `backend.calls('METHOD /path')`, Fake 상태 필드, 요청 헤더나 바디 검증을 넣는다.
- `sleep`, 고정 `Future.delayed` 대기는 금지한다. `waitUntilVisible`과 `pumpAndSettle`을 쓴다.

## 6. 실행과 수정 루프

```bash
dart analyze
flutter test test/<파일>
patrol test -t patrol_test/<파일> -d <device>   # E2E가 있을 때만
```

- Patrol 출력의 `Total:`이 작성한 E2E 개수와 같은지 확인한다. 0이면 실패다.
- 실패했을 때 **허용되는 수정**: 컴파일 오류, 셀렉터와 Key 누락, 대기 방식, Fake 응답의 형식 오류. 최대 2회까지 수정한다.
- **금지되는 수정**: 기대값 변경, assert 삭제나 완화, 테스트 skip, 구현에 맞춰 기대 동작 목록 고치기.
- 기대 동작 목록과 구현이 다르면 테스트를 고치지 말고 **"앱 버그 의심"으로 보고**한다. 실패 메시지(Expected/Actual)와 해당 목록 항목을 함께 적는다.

## 7. 버그 검출력 확인 (생략 금지)

통과한 테스트 파일마다 한 번씩 확인한다.

1. 이 피처의 핵심 구현 한 줄을 일부러 망가뜨린다. 예: 상태 갱신 제거, 조건 반전.
2. 해당 테스트가 **실패하는지** 확인한다.
3. 반드시 원복하고(`git diff`로 확인) 다시 통과하는지 확인한다.

망가뜨려도 통과하는 테스트는 의미가 없다. 테스트를 강화하거나 그 사실을 보고한다.

## 8. 보고 형식

```
## <피처> 테스트 결과
- 기대 동작: N개 (가정 M개: [B3] …)
- 테스트: 위젯 X개 / E2E Y개, 전부 통과 | 실패 목록
- 버그 검출력 확인: 망가뜨린 곳 → 실패 확인 → 원복 확인
- 앱 버그 의심: [B2] Expected … / Actual … (없으면 "없음")
- 추가한 Key, Fake 변경 사항
- 확인 못 한 것: (예: iOS 미실행, OpenAPI 스펙 없음)
```
