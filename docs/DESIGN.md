# flutter-ai-test 설계

이 문서가 이 저장소의 유일한 설계 기준이다. 작업이 이 문서와 어긋나면 멈추고 문서를 고치는 안을 먼저 사용자에게 보인다(§8).

## 1. 요구사항

사용자가 처음(2026-11-25) 요구한 것과 이후 더한 것이다. 설계의 모든 항목은 여기서 나온다.

| ID | 요구사항 | 처음 나온 때 |
|---|---|---|
| R1 | Flutter 앱을 검증하는 도구를 만든다. 테스트 도구는 **Patrol** | 2026-11-25 |
| R2 | 하루 **30~50개 피처**를 테스트할 수 있어야 한다 | 2026-11-25 |
| R3 | PRD, Figma, API 스펙, 설계 문서, 코드 변경 내역을 읽고 **테스트 케이스를 자동으로 만들고 실행**한다 | 2026-11-25 |
| R4 | 테스트는 **unit test처럼 쉽게**(AAA 패턴) 쓴다 | 2026-11-25 |
| R5 | 실제 서버가 아니라 **목 서버의 응답**으로 테스트한다. **Docker는 쓸 수 없다** | 2026-11-25 |
| R6 | 같은 endpoint가 **상황마다 다른 응답**을 준다. 출근 전에는 "출근 전", 출근 버튼을 누른 뒤에는 "출근함"처럼 요청에 따라 서버 상태가 바뀐다 | 2026-11-25 |
| R7 | 앱은 **Dio + get_it**. 회사 프로젝트에 적용하므로 **스킬**로 만든다 | 2026-11-25 |
| R8 | **모든 Flutter 프로젝트**에서 쓸 수 있어야 한다 | 2026-11-30 |
| R9 | 테스트 작성은 **약한 모델(Sonnet 4.5)** 이 한다. 그래서 규칙을 강제하는 제약이 필요하다 | 2026-11-30 |
| R10 | 목 서버는 **별도 프로젝트**(Python, 다른 앱도 같이 씀). 요청 헤더의 **Jira 티켓**으로 응답을 고르고, 공통 응답은 `common`, 없는 endpoint는 `{}` | 2026-12-01 |
| R11 | 작업의 중심은 **E2E**다. 목 서버는 **별도 보조 프로젝트**로 한다 | 2026-12-02 |

## 2. 설계 한눈에

```
PRD·Figma·API 스펙·변경 내역
        │  (flutter-test-write 스킬, 약한 모델)
        ▼
기대 동작 목록 ──잠금──▶ 목 응답 파일 e2e/mocks/<티켓>/ ──▶ Patrol E2E 테스트 patrol_test/<티켓>/
                                                         │
                                  기기(에뮬레이터·시뮬레이터)에서 실행
                                                         │
앱 ──HTTP + 티켓 헤더──▶ jira-mock-server (별도 프로젝트) ◀┘
                                                         │
                                               게이트(ftw.py)가 확인 → PASS 보고서
```

- **테스트 단위는 Jira 티켓 하나**다(R10). 티켓 하나가 피처 하나이고, 목 응답 폴더와 테스트 폴더의 이름이 된다.
- 테스트는 **Patrol E2E만** 쓴다(R1, R11). 기기에서 실행해야 통과다.
- 서버 상태 변화(R6)는 jira-mock-server의 **시나리오**로 표현한다. 예: 출근 요청의 응답 파일이 `_mock.scenario: "clocked-in"`으로 시나리오를 바꾸면, 그 뒤 오늘 근무 조회가 "출근함"을 준다. 같은 endpoint의 경우별 응답은 `_cases`, 호출 순서별 응답은 `_sequence`.

## 3. 구성 요소와 책임

| 구성 요소 | 어디에 | 하는 일 |
|---|---|---|
| jira-mock-server | 별도 저장소 `~/Documents/SideProject/jira-mock-server`. 앱에는 서브모듈 `tool/mock-server`로 들어간다 | 서버, 관리 API(`mock`), Dio 인터셉터(`mockInterceptor`), 앱이 보낸 요청 기록(`mockRequests`), 목 폴더 검사기(`check_e2e_mocks`) |
| flutter-test-setup 스킬 | 이 저장소 | 앱 하나에 한 번: 서브모듈과 패키지 추가, 앱이 테스트용 Dio(목 서버 주소 + 인터셉터)를 받게 하는 주입 지점, Android 평문 HTTP 허용(debug만), Patrol 네이티브 설정, `pumpApp`, 동작 증명 E2E 1개 |
| flutter-test-write 스킬 | 이 저장소 | 티켓 하나마다: 기대 동작 목록 → 목 응답 파일 → Patrol 테스트 → 기기 실행 → 게이트 |
| 게이트 `ftw.py`와 훅 | 이 저장소 | 약한 모델이 규칙을 지켰는지 확인한다(§6) |
| 앱 저장소 | 각 앱 | `pumpApp`(앱별로 다른 유일한 코드), `e2e/mocks/`, `patrol_test/` |

이 저장소에서 jira-mock-server를 복사하거나 고치지 않는다. 그쪽에 필요한 것이 생기면 사용자에게 말한다.

## 4. 티켓 하나의 흐름

1. **기대 동작 목록.** PRD·Figma·API 스펙만 보고 `test_plans/<티켓>.md`에 쓴다. 구현을 보기 전에 쓰고 잠근다. 한 줄에 하나: `- [B1] 관찰 가능한 결과 한 문장 (출처: PRD 요구사항 1)`.
2. **목 응답.** `e2e/mocks/<티켓>/`에 이 티켓에서 새로 생기거나 달라지는 endpoint만 둔다. 공통 응답은 `e2e/mocks/common/`. 상태 변화는 시나리오(`_scenarios/<이름>/`).
3. **테스트.** `patrol_test/<티켓 소문자>/`에 Patrol 테스트를 쓴다. 목록 항목 하나에 테스트 하나, 이름은 `[Bn] 목록 문장`.
4. **기기 없이 검사.** `dart run mock_server_client:check_e2e_mocks --tests patrol_test --mocks e2e/mocks`.
5. **기기에서 실행.** 목 서버를 띄우고 `patrol test -t <파일> -d <기기> --dart-define=MOCK_BASE_URL=<서버 주소>`.
6. **게이트.** `ftw.py check <티켓>`이 PASS여야 끝난다. PASS 보고서를 그대로 사용자에게 전달한다.

## 5. 테스트 모양

```dart
// patrol_test/att_104/clock_out_test.dart
const ticket = 'ATT-104';

void main() {
  patrolTest('[B4] 근무 중에 퇴근하기를 누르면 상태가 퇴근으로 바뀐다', ($) async {
    // Arrange
    await useMock(ticket);                      // 이 티켓만 reset
    await pumpApp($);
    // Act
    await $(K.clockOutButton).tap();
    // Assert
    await $('퇴근').waitUntilVisible();
    expect(mockRequests.where((r) => r.path == '/attendance/clock-out'), hasLength(1));
    expect(await mock.currentScenario(), 'clocked-out');
    mock.verifyNoMissingMocks();                // 목 없이 {}를 받은 요청이 없다
  });
}
```

- 셀렉터는 `lib/keys.dart`의 Key 상수(`K.xxx`).
- 화면만 보지 않는다. 앱이 보낸 요청(`mockRequests`: 경로, 횟수, 본문)이나 서버 시나리오를 함께 확인한다.
- `useMock`, `pumpApp`은 설치 스킬이 앱에 만드는 작은 헬퍼다. `useMock`은 `mock.useTicket`, `mockRequests.clear`, `mock.reset`, 필요하면 `mock.scenario`를 부른다.
- Android에서는 테스트 이름에 쉼표를 쓰지 않는다(쉼표가 있으면 0개 실행이 성공으로 보인다).

## 6. 게이트 (약한 모델용 제약, R9)

`check`가 PASS를 주는 조건:

- 잠근 기대 동작 목록이 바뀌지 않았다.
- `lib/`는 Key를 붙이는 것 외에 바뀌지 않았다.
- 목록 항목마다 테스트가 하나씩 있고 이름이 목록 문장과 같다. AAA 주석이 있고 `expect`가 있다.
- `check_e2e_mocks`가 통과한다.
- 기기에서 실제로 실행됐다: `Total > 0`, `Successful == Total`, 목 누락 없음.
- 실패한 테스트는 "앱 버그 의심"으로 등록돼 보고서에 남는다(테스트를 고쳐서 숨기지 않는다).

게이트는 작게 둔다. `ftw.py`가 약 800줄을 넘으면 기능을 더하지 말고 사용자와 범위를 다시 정한다. 게이트는 규칙 확인 도구이고, 모델의 모든 우회를 막는 보안 시스템이 아니다.

## 7. 하지 않는 것

- 위젯 테스트, 앱 안에 넣는 가짜 서버(in-process Fake)
- Docker, 자체 테스트 DSL(YAML 등)
- 이 저장소에서 jira-mock-server를 고치거나 복사하기
- 게이트에 우회 방어를 계속 더하기

## 8. 작업 규칙

- 작업이 이 문서와 어긋나면 시작하기 전에 문서를 고치는 안을 사용자에게 보이고 확인받는다.
- 한 번에 한 가지만 한다. "전부 고쳐라" 같은 넓은 일을 서브에이전트나 워크플로에 맡기지 않는다.
- 변경이 끝나면 바뀐 파일 수와 `ftw.py` 줄 수를 보고한다.
- 요구사항이 바뀌면 §1에 줄을 추가하고, 그에 맞춰 이 문서를 고친다.

## 9. 아직 정하지 않은 것

- **Patrol 실행 스크립트를 어디에 둘지.** jira-mock-server의 `scripts/flutter-e2e.sh`는 서버 기동과 `adb reverse`를 하지만 `flutter test`만 돌린다. `patrol test`를 돌리는 방법을 그쪽에 추가할지(그 저장소 작업), 설치 스킬에 둘지.
- **버그 심기 확인(mutate)을 둘지.** E2E는 실행마다 수 분이 걸린다.
- **확인할 사실:** `check_e2e_mocks --tests patrol_test`가 Patrol 폴더 구조에서 그대로 동작하는지. jira-mock-server의 Flutter 패키지는 아직 커밋과 태그가 없어서 API가 바뀔 수 있다.
