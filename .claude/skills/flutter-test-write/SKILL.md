---
name: flutter-test-write
description: Jira 티켓 하나에 대해 PRD/AC, Figma, API 스펙을 읽고 jira-mock-server 목 응답과 Patrol E2E 테스트(AAA)를 작성해 기기에서 실행하고 검증한다. "이 티켓 테스트 만들어줘", "테스트 작성", "flutter-test-write <티켓>" 요청 시 사용. 설치가 안 됐으면 먼저 flutter-test-setup을 실행한다.
argument-hint: <티켓> <PRD 경로> [기기 id]
---

# 티켓 E2E 테스트 작성

이 작업은 **게이트 스크립트**가 통제한다. 아래 순서를 그대로 따른다.

```bash
ftw() { python3 .claude/skills/flutter-test-write/scripts/ftw.py "$@"; }
```

Bash 도구는 호출마다 새 셸이므로 **같은 명령 안에서** 정의한다: `ftw() { python3 .claude/skills/flutter-test-write/scripts/ftw.py "$@"; }; ftw check FD-102 --device emulator-5554`.

`check` 와 `mutate` 는 기기가 붐비면 15분을 넘길 수 있다. Bash 호출에 가장 긴 시간 제한을 주고, 백그라운드로 넘어가면 그 명령이 끝나 결과가 나올 때까지 기다린다. 결과를 보기 전에 다음 단계로 가거나 작업을 끝내지 않는다.

끝나는 조건은 하나다: `ftw check <티켓> --device <기기>` 가 `PASS` 를 출력한다.

`check` 와 `mutate` 는 목 서버를 띄우고 기기에서 앱을 빌드해 돌린다(서버를 따로 띄우지 않는다). 몇 분 걸리고, 다른 작업이 기기를 쓰고 있으면 기다린다. Bash 도구의 timeout 을 **900000**(15분)으로 주고, 백그라운드로 돌리지 말고 끝날 때까지 기다린다.

## 절대 하지 않는 것

1. `lib/` 의 로직을 고치지 않는다. 허용: 위젯에 `key: K.xxx` 붙이기, `lib/keys.dart` 에 상수 추가.
2. 잠근 뒤의 기대 동작 목록(`test_plans/<티켓>.md`)을 고치지 않는다.
3. 테스트를 통과시키려고 기대값을 바꾸거나 `expect` 를 지우지 않는다.
4. 다른 티켓의 테스트·목, `e2e/mocks/common/`, `patrol_test/support/` 를 고치지 않는다.
5. `.test_work/` 와 `scripts/ftw.py` 를 건드리지 않는다. 작업 중에 git으로 파일이나 이력을 바꾸지 않는다.
6. 구현이 목록과 다르면 그것은 **찾은 버그**다. 테스트를 그대로 두고 `suspect` 로 등록한다.
7. FAIL을 해결할 수 없으면 우회하지 말고 **FAIL 출력을 그대로 사용자에게 보고하고 멈춘다.**

## 1. 시작

```bash
ftw start <티켓>          # 예: ftw start FD-102
```

오류가 나면 멈추고 그대로 보고한다. 기기 id는 사용자가 준 것을 쓴다. 사용자가 기기를 정하지 않았으면 `--device auto` 를 쓴다. 게이트가 켜져 있는 Android 기기 중 비어 있는 것을 골라 쓴다(여러 티켓을 동시에 돌릴 때도 같다). Android 기기가 없을 때만 iOS 시뮬레이터를 고른다. iOS로 돌리려면 시뮬레이터 id(`xcrun simctl list devices booted` 의 UDID)를 직접 준다. iOS 시뮬레이터는 Mac과 `127.0.0.1` 을 같이 써서 Android의 `adb reverse` 같은 설정이 없다.

## 2. 기대 동작 목록 (구현을 읽기 전에)

**이 단계가 끝나기 전에는 `lib/` 를 읽지 않는다.** Agent 도구가 있으면 서브에이전트에게 맡기고, 없으면 PRD만 읽고 직접 쓴다. 어느 쪽이든 아래 지시를 그대로 따른다(`<...>` 만 바꾼다).

```
<PRD 경로> 만 읽고 test_plans/<티켓>.md 를 작성하세요. lib/, patrol_test/, e2e/ 는 읽지 마세요.
형식은 한 줄에 하나: - [B1] <관찰 가능한 결과를 적은 한 문장> (출처: PRD 요구사항 N)
- 첫 줄은 # <티켓> <제목>
- PRD에 없는 내용은 출처를 "가정 - 이유" 로 적습니다.
- PRD에 적힌 화면 문구는 작은따옴표 안에 글자 그대로 씁니다(쉼표와 숫자 표기까지). 예: '최소 주문 금액은 15,000원이에요'
- 작은따옴표는 화면에 그 글자 그대로 보이는 문구에만 씁니다. 큰따옴표와 \ 는 쓰지 않습니다.
- PRD 문구에 `<storeName>`, `{fee}` 같은 자리표시자가 있으면 실제 값으로 바꿔 씁니다. 예: '픽업: <storeName>' → '픽업: 든든 김밥'. 그 값은 PRD API 절의 예시 응답에서 고릅니다.
- **문장은 짧게, 한 항목에 확인 하나.** 한글 50자 안팎을 넘으면 잠그지 못합니다(몇 자 줄일지 알려 줍니다). 테스트 이름이 길면 Android 테스트 러너가 멈추기 때문입니다. 길어지면 두 항목으로 나눕니다.
- 문장마다 누가(고객, 배달원, 사장님) 무엇을 하면 무엇이 보이는지 씁니다.
- 제한값이 있으면 허용되는 마지막 값과 거부되는 첫 값을 각각 한 항목으로 씁니다.
- 사용자가 고르는 값(조리 시간, 수량, 옵션)이 요청에 실리면, 기본값이 아닌 값을 골랐을 때를 씁니다. 기본값을 고르면 앱이 선택을 무시해도 테스트가 통과합니다. 기본값은 PRD에 있으면 그것, 없으면 첫 번째 선택지로 봅니다.
- 다른 사람의 행동(사장님 수락, 배달원 픽업)으로 화면이 바뀌는 경우도 항목으로 씁니다.
- 정상 경로, 에러(4xx, 5xx), 빈 데이터, 중복 동작(연속 탭)을 포함해 6~15개.
- 파일 끝에 "## 가정 / 모호한 점" 절을 둡니다. 없으면 "없음".
코드는 작성하지 마세요.
```

끝나면 잠근다. 형식 오류가 나오면 그 줄만 고치고 다시 실행한다.

```bash
ftw plan-lock <티켓>
```

잠그면 **테스트 이름 목록**이 출력된다. 테스트 이름은 그 출력을 그대로 복사한다(쉼표, 따옴표, `/ # $` 가 공백으로 바뀌어 있다).

## 3. 프로젝트 확인 (이제 `lib/` 를 읽어도 된다)

- `patrol_test/support/app.dart`: `useMock`, `pumpApp` 의 인자(로그인한 역할 등).
- `e2e/mocks/common/`: 이미 있는 공통 응답.
- `patrol_test/` 의 다른 티켓 테스트 1개.
- `lib/keys.dart`, 이 티켓의 화면 파일, 요청을 보내는 Repository.
- jira-mock-server README(`~/Documents/SideProject/jira-mock-server/README.md`)의 "응답 파일 내용"과 "시나리오" 절.

## 4. 목 응답 작성 (`e2e/mocks/<티켓>/`)

- 파일 하나 = endpoint 하나: `POST /orders` → `e2e/mocks/<티켓>/orders.POST.json`, `GET /stores/{id}/menu` → `stores/{id}/menu.GET.json`.
- **응답의 필드 이름, 값, 타입은 PRD의 API 절과 글자 그대로 같게** 쓴다. 지어내지 않는다. 앱의 `fromJson` 과도 맞는지 본다.
- 이 티켓에서 새로 생기거나 달라지는 endpoint만 둔다. 나머지는 `common` 이 응답한다.
- 상태 코드·지연: `{ "_mock": { "status": 500 }, "body": { "code": "INTERNAL_ERROR" } }`
- **같은 endpoint가 상황마다 다른 응답 = 시나리오.** `e2e/mocks/<티켓>/_scenarios/<이름>/` 아래에 바뀌는 파일만 같은 경로로 둔다.
  - 테스트가 처음부터 그 상황이면: `await useMock(ticket, scenario: 'server-error');`
  - 앱의 요청 뒤에 바뀌면(주문하면 상태가 바뀜): 그 요청의 응답 파일에 `"_mock": { "scenario": "placed" }`
  - **다른 사람의 행동**(사장님 수락, 배달원 픽업)은 테스트가 중간에 바꾼다: `await mock.scenario('store-accepted');` 그 뒤 앱이 다시 조회하면 바뀐 응답을 받는다.
- **주기적으로 조회하는 화면**(주문 상태, 새 주문 목록, 배차 목록)에서 호출마다 다른 응답: `{ "_sequence": [ {첫 응답}, {둘째 응답}, ... ] }` (마지막 응답이 계속 반복된다).
- 같은 endpoint가 요청 본문에 따라 다르면 `_cases` 의 `when`.

## 5. 테스트 작성 (`patrol_test/<티켓 소문자_>/`)

예: `FD-102` → `patrol_test/fd_102/cart_test.dart`. 파일 맨 위에 `const ticket = 'FD-102';`.

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:patrol/patrol.dart';

import '../support/app.dart';

const ticket = 'FD-201';

void main() {
  patrolTest('[B3] 사장님이 조리 시간 20분으로 수락하면 수락 요청에 prepMinutes 20이 간다', ($) async {
    // Arrange
    await useMock(ticket);
    await pumpApp($, signedInAs: 'STORE_OWNER');
    await $(K.newOrderItem('o-1')).waitUntilVisible();

    // Act
    await $(K.acceptButton('o-1')).tap();
    await $('20분').tap();

    // Assert
    await $('새 주문이 없어요').waitUntilVisible();
    final sent = mockRequests.where((r) => r.path == '/store/orders/o-1/accept');
    expect(sent, hasLength(1));
    expect(sent.single.data, {'prepMinutes': 20});
    mock.verifyNoMissingMocks();
  });
}
```

규칙:
- 목록 항목 하나에 `patrolTest` 하나. 이름은 `plan-lock` 이 출력한 이름 그대로.
- 본문은 `await useMock(ticket ...)` 로 시작하고 `mock.verifyNoMissingMocks();` 로 끝난다.
- `// Arrange`, `// Act`, `// Assert` 주석을 모두 쓴다(문자열 안에 적은 것은 세지 않는다).
- 테스트 파일 이름은 짧게(`b3_test.dart`, `cart_test.dart`). 폴더, 파일 이름, 테스트 이름을 합친 길이가 길면 게이트가 막는다.
- 목록 문장의 작은따옴표 안 문구는 테스트 코드에 글자 그대로 쓴다.
- **테스트 절반 이상은 화면 밖도 확인한다:** 앱이 보낸 요청이나 서버 상태(`await mock.currentScenario()`). 게이트는 테스트 본문에 `mockRequests` 나 `mock.currentScenario(` 가 직접 있어야 센다. 도우미 함수로 감싸면 세지 않는다.
  - `mockRequests` 는 Dio `RequestOptions` 목록이다. 쓰는 필드: `.path`, `.method`, `.data`(본문), `.queryParameters`, `.headers`. `package:http` 앱(설치 때 `MockHttpClient` 를 둔 앱)도 같은 목록에 들어오지만 `.queryParameters` 값이 문자열이다(`'37.5665'`).
- 기다릴 때는 `await $(...).waitUntilVisible();`. 네트워크 응답은 `pumpAndSettle` 보다 늦게 올 수 있다. `sleep`, `Future.delayed` 금지.
- 스크롤 목록 아래쪽 위젯은 화면 밖이라 `waitUntilVisible` 이 "Found 1 widget" 인데도 시간 초과가 난다. `await $(K.addressField).scrollTo();` 로 먼저 화면에 올린다.
- 시간이 지나야 하는 것(주기 조회의 다음 호출, 스낵바가 사라지기)은 `await $.pump(const Duration(seconds: 3));` 로 기다린 뒤 확인한다. `waitUntilGone` 은 없다.
- 셀렉터는 `K.xxx`. 없으면 `lib/keys.dart` 에 상수를 추가하고 위젯에 `key: K.xxx` 를 붙인다. 목록 항목은 데이터 id로: `static Key orderItem(String id) => Key('order_item_$id');`
- **현재 위치가 필요한 화면**(배달원 출근 등): `support/app.dart` 에 `FakeLocation` 이 있으면 `await pumpApp($, signedInAs: 'COURIER', location: FakeLocation(lat: 37.5665, lng: 126.978));` 처럼 위치를 정해 준다. 권한 거부는 `location: FakeLocation.denied()`. 그러면 요청 본문의 좌표를 그 값으로 확인할 수 있다. 에뮬레이터의 실제 위치 조회는 응답하지 않을 수 있으니 `location` 없이 쓰는 것은 권한 팝업 자체를 확인하는 테스트뿐이다. 위도와 경도는 서로 다른 값으로 둔다(뒤바뀜을 잡으려고).
- 위치 권한 같은 시스템 팝업: `if (await $.platform.mobile.isPermissionDialogVisible(timeout: const Duration(seconds: 5))) await $.platform.mobile.grantPermissionWhenInUse();` 거부는 `denyPermission()`. 기본 대기 시간은 1초라 팝업이 늦게 뜨면 놓친다. `timeout` 을 꼭 준다.
- 홈으로 나갔다 오기: `$.platform.mobile.pressHome()` → `openApp()`.
- 글자 입력: `await $(K.emailField).enterText('mina@example.com');` 버튼이 비활성인지: `expect($.tester.widget<FilledButton>(find.byKey(K.loginButton)).onPressed, isNull);` (`package:flutter/material.dart` import 필요)
- 앱 안에서 이전 화면으로: `await $.tester.pageBack();` (화면 위쪽 뒤로 버튼을 누른다. 뒤로 버튼이 없는 화면에서는 실패한다). 시스템 뒤로 가기(`$.platform.android.pressBack()`)는 앱이 닫혀 남은 테스트가 멈춘 적이 있으니 꼭 필요할 때만 쓴다.
- 없는 API를 지어내지 않는다. 쓸 수 있는 것은 3단계에서 읽은 파일과 위 예시에 있는 것뿐이다.

## 6. 검사와 수정

```bash
ftw check <티켓> --device <기기>
```

FAIL이면 번호가 붙은 항목을 위에서부터 고친다. 목 서버는 게이트가 띄우고 끈다. 디버깅하려고 `server.py` 를 직접 띄우거나 `pkill` 로 끄지 않는다(같은 기기를 쓰는 다른 실행의 서버가 꺼진다). 테스트가 실패하면 출력에 **그 테스트에 응답한 목 파일**이 나온다.

1. 먼저 그 목 파일이 PRD의 API 절과 같은지 본다. 다르면 목을 고친다.
2. 그다음 셀렉터와 Key, 기다리는 방식을 본다.
3. 목이 PRD와 같은데도 실패하면 실패 종류를 본다.
   - 화면이나 요청의 값이 기대와 다르다(`Expected` / `Actual`): 구현이 목록과 다른 것이다. 고치지 말고 바로 등록한다.
   - 위젯을 못 찾았다(`Found 0 widgets`)거나 시간 초과다: 셀렉터와 기다리는 방식을 2번까지 고친다. 그래도 실패하면 등록한다.

   등록:

```bash
ftw suspect <티켓> B4 --expected "최소 주문 금액과 같으면 주문 버튼 활성" --actual "15000원일 때 주문 버튼 비활성"
```

이 티켓을 E2E로 할 수 없으면(WebSocket으로만 바뀌는 화면, 앱에 주입 지점이 없음) 멈춘다:

```bash
ftw blocked <티켓> --reason "주문 상태가 WebSocket으로만 온다. 목 서버는 HTTP만 다룬다"
```

## 7. 버그 검출력 확인

테스트가 통과한 뒤, 구현 한 줄을 망가뜨려 테스트가 잡는지 기기에서 확인한다. 스크립트가 자동으로 원복한다. 손으로 `lib/` 를 고쳐서 확인하지 않는다.

```bash
ftw mutate <티켓> lib/<파일>.dart --old "<파일에 있는 코드 그대로>" --new "<망가뜨린 코드>" --device <기기>
```

- `DETECTED` 가 2번 필요하다. 정상 경로 1번(요청 값 바꾸기, 계산이나 경계 조건 바꾸기, 상태 갱신 빼기), 에러 경로 1번(에러 문구 분기, 에러 처리 빼기).
- 이 티켓의 동작 하나만 망가뜨린다. 통과하던 테스트의 절반 넘게가 함께 실패하면 `TOO_BROAD` 이고 세지 않는다. 화면에 못 들어가게 하는 변경(탭 조건 뒤집기, 화면 이동 빼기)이 보통 그렇다.
- 앱 버그 의심으로 이미 실패하는 테스트만 확인하는 코드는 망가뜨려도 `NOT_DETECTED` 다. 통과하는 테스트가 확인하는 코드를 고른다.
- `--old` 는 파일에 정확히 한 번 나오는 문자열이어야 한다. 컴파일되는 변경이어야 한다(아니면 `INVALID`).

끝나면 `ftw check <티켓> --device <기기>` 를 다시 실행한다. 마지막 기기 실행 뒤 `lib/`, 테스트, 목이 바뀌지 않았으면 기기에서 다시 돌리지 않고 그 결과를 쓴다. 실패가 우연(흔들리는 테스트)이라고 볼 근거가 있을 때만 `--rerun` 을 붙여 다시 돌린다.

## 8. 보고

`check` 가 `PASS` 와 함께 출력한 보고서를 **고치지 말고 그대로** 전달하고, 아래를 덧붙인다. `PASS` 는 테스트 작업이 규칙대로 끝났다는 뜻이다. 앱 버그 의심이 있으면 첫 줄에 그 수가 나온다. 사용자에게 "앱에 버그가 있다"는 것을 먼저 말한다.

- 추가한 Key
- 만든 목 파일과 시나리오
- 확인 못 한 것(목록의 가정 항목 등)

`PASS` 를 받지 못했으면 완료라고 말하지 않는다. 마지막 `FAIL` 출력을 그대로 보고한다.
