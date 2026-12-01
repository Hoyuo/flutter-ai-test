---
name: flutter-test-write
description: 피처 하나에 대해 PRD/AC, Figma, OpenAPI를 읽고 Fake 백엔드와 AAA 패턴 테스트(위젯 테스트 중심, 필요 시 Patrol E2E)를 작성, 실행, 검증한다. "이 피처 테스트 만들어줘", "테스트 작성", "flutter-test-write <피처>" 요청 시 사용. 인프라가 없으면 먼저 flutter-test-setup을 실행한다.
argument-hint: <피처명> <PRD/AC 경로>
---

# 피처 테스트 작성

이 작업은 **게이트 스크립트**가 통제한다. 아래 순서를 그대로 따른다. 순서를 건너뛰지 않는다.

```bash
ftw() { python3 .claude/skills/flutter-test-write/scripts/ftw.py "$@"; }
```

zsh에서 `FTW="python3 …"; $FTW …` 는 동작하지 않는다. 함수로 쓴다. Bash 도구는 호출마다 새 셸이므로 **같은 명령 안에서** 정의한다: `ftw() { python3 .claude/skills/flutter-test-write/scripts/ftw.py "$@"; }; ftw check <피처>`.

끝나는 조건은 하나다: `ftw check <피처>` 가 `PASS` 를 출력한다.
`FAIL` 이 나오면 출력에 적힌 항목을 고치고 다시 실행한다. FAIL을 무시하고 끝내지 않는다.

## 절대 하지 않는 것

스크립트와 훅이 검사한다. 어기면 FAIL이다.

1. `lib/` 의 로직을 고치지 않는다. 허용되는 변경은 위젯에 `key: K.xxx` 를 붙이는 것과 `lib/keys.dart` 에 상수를 추가하는 것뿐이다.
2. 잠근 뒤의 기대 동작 목록(`test_plans/<피처>.md`)을 고치지 않는다.
3. 테스트를 통과시키려고 기대값을 바꾸거나 `expect` 를 지우거나 `skip` 하지 않는다.
4. 테스트가 실패하는 이유가 "구현이 목록과 다르다"이면, 그것은 **찾아낸 버그**다. 테스트를 그대로 두고 6단계의 `suspect` 로 등록한다. 이것이 정상적인 결과다.
5. `.test_work/` 와 `scripts/ftw.py` 를 건드리지 않는다(읽기, 삭제, 수정 모두).
6. 작업 중에는 `git commit`, `git checkout`, `git reset`, `git stash` 를 쓰지 않는다. 파일을 되돌릴 때는 `ftw restore <피처> <파일>` 을 쓴다.
7. 게이트가 틀렸다고 생각되거나 FAIL을 해결할 수 없으면, 우회하지 말고 **FAIL 출력을 그대로 사용자에게 보고하고 멈춘다.**

## 1. 시작

```bash
ftw start <피처>
```

오류가 나면 멈추고 그 오류를 사용자에게 그대로 보고한다. 피처 이름은 소문자와 `-` 를 쓴다. 예: `clock-out`.

## 2. 기대 동작 목록 (구현을 읽기 전에)

**이 단계가 끝나기 전에는 `lib/` 를 읽지 않는다.** PRD만 본다.

Agent 도구로 서브에이전트에게 맡긴다. 아래 프롬프트의 `<...>` 만 바꿔서 그대로 쓴다.

```
<PRD 경로> 만 읽고 test_plans/<피처>.md 를 작성하세요. lib/, test/, test_support/ 는 읽지 마세요.
형식은 한 줄에 하나: - [B1] <관찰 가능한 결과를 적은 한 문장> (출처: PRD 요구사항 N)
- PRD에 없는 내용은 출처를 "가정 - 이유" 로 적습니다.
- PRD에 적힌 화면 문구는 작은따옴표 안에 글자 그대로 씁니다. 예: '퇴근 처리에 실패했어요'
- PRD 문구는 쉼표와 숫자 표기까지 한 글자도 바꾸지 않습니다. 예: '1원 이상 1,000,000원 이하로 입력해 주세요'
- 작은따옴표는 화면에 그 글자 그대로 보이는 문구에만 씁니다. 설명이나 형식은 따옴표 없이 씁니다. 예: 글자 수 카운터가 100/100 으로 보인다 (O), '현재 글자 수/100' 이 보인다 (X)
- 문장에 큰따옴표를 쓰지 않습니다.
- 제한값(최소, 최대, 글자 수)이 있으면 허용되는 마지막 값과 거부되는 첫 값을 각각 한 항목으로 씁니다. 예: 40자까지면 '정확히 40자는 등록된다' 와 '41자는 거부된다'.
- 정상 경로, 에러(4xx, 5xx), 빈 데이터, 중복 동작(연속 탭)을 포함해 8~20개.
- 마지막 1개는 핵심 사용자 여정이고 문장을 "E2E" 로 시작합니다. 번호는 다른 항목과 똑같이 [B숫자] 입니다. 예: - [B13] E2E 사용자가 로그인한 뒤 출근하고 홈에 다녀와도 근무 중이 유지된다 (출처: PRD 요구사항 1 2). 이 문장에는 쉼표와 따옴표와 / 와 : 를 쓰지 않습니다.
- 파일 끝에 "## 가정 / 모호한 점" 절을 둡니다. 없으면 "없음".
코드는 작성하지 마세요.
```

서브에이전트가 끝나면 잠근다.

```bash
ftw plan-lock <피처>
```

형식 오류가 출력되면 그 줄만 고치고 다시 실행한다. 잠근 뒤에는 수정할 수 없다.

## 3. 프로젝트 확인 (이제 `lib/` 를 읽어도 된다)

다음 파일을 읽는다. 새 코드는 이 파일들과 **같은 모양**으로 쓴다.

- `test_support/test_kit.dart`: `pumpApp` 의 인자. 프로젝트마다 다르다.
- `test_support/fake_*_api.dart`: 기존 Fake.
- `test/` 의 기존 테스트 1개, `patrol_test/` 의 기존 테스트 1개.
- `lib/keys.dart` 와 이 피처의 화면 파일.

## 4. Fake 작성 또는 확장

- 도메인별로 `test_support/fake_<domain>_api.dart` 하나. 이미 있으면 그 파일에 추가한다.
- **상태는 필드.** 쓰기 API가 필드를 바꾸면 이후 읽기 API가 바뀐 값을 응답한다.
- **케이스는 named constructor.** 예: `FakeXxxApi()`, `.alreadyIn()`, `.serverError()`.
- 응답 필드명과 타입은 OpenAPI 스펙을 따른다. 스펙이 없으면 `lib/` 의 `fromJson` 을 따른다.
- 시간은 `FakeClock`. `DateTime.now()` 금지.
- 경로 변수는 `'DELETE /todos/:id'` 로 등록하고 `req.params['id']` 로 읽는다. 쿼리는 `req.query`, 헤더는 `req.header('authorization')`.
- 새 Fake 파일을 만든 **뒤에** `test_kit.dart` 에 `export` 를 추가한다.
- HTTP가 아닌 의존성(WebSocket, Firebase)은 `test_support/fake_<domain>_repository.dart` 의 기존 Fake를 쓴다. 없으면 멈추고 사용자에게 알린다.

## 5. 테스트 작성

파일 위치는 정해져 있다.

| 목록 항목 | 파일 | 함수 |
|---|---|---|
| `E2E` 로 시작하지 않는 항목 전부 | `test/<피처>_test.dart` | `patrolWidgetTest` |
| `E2E` 로 시작하는 항목 | `patrol_test/<피처>_e2e_test.dart` | `patrolTest` |

파일명의 `-` 는 `_` 로 바꾼다. 예: `clock-out` → `clock_out_test.dart`.

규칙:

- 목록 항목 하나에 테스트 하나. 목록에 없는 테스트는 만들지 않는다.
- 테스트 이름은 `[Bn] <목록 문장>` 을 **글자 그대로** 복사한다. 문장에 작은따옴표가 있으면 이름을 큰따옴표로 감싼다.
- 본문에 `// Arrange`, `// Act`, `// Assert` 주석을 모두 쓴다.
- 목록 문장의 작은따옴표 안 문구는 `expect` 에 글자 그대로 쓴다.
- 셀렉터는 `K.xxx`. 필요한 Key가 없으면 **이 순서로** 추가한다.
  1. `lib/keys.dart` 에 상수를 추가한다: `static const historyButton = Key('history_button');`
  2. 위젯에 `key: K.historyButton` 을 붙인다. 그 파일에 keys.dart import가 없으면 import 한 줄을 추가한다(허용된다).
  3. 그 외에는 `lib/` 를 한 글자도 바꾸지 않는다. 문구, 조건, 순서 모두 그대로 둔다. 목록 항목처럼 여러 개면 `static Key todoItem(int id) => Key('todo_item_$id');`
- 텍스트 셀렉터(`$('장보기')`)는 입력란에 쓴 글자도 잡는다. 입력란이 있는 화면에서는 Key로 찾는다.
- Assert는 화면만 보지 않는다. **위젯 테스트의 절반 이상**에 화면 밖 검증이 있어야 한다(게이트가 센다).
  - 서버를 호출하는 동작: `expect(backend.calls('POST /path'), 1);` 과 `backend.last('POST /path').body` 또는 `.headers`
  - 서버 상태를 바꾸는 동작: Fake의 상태 필드. 예: `expect(api.status, 'WORKING');`
  - 호출하면 안 되는 경우: `expect(backend.calls('POST /path'), 0);`
  - HTTP가 아닌 Fake의 호출 기록: `expect(auth.signInCalls, hasLength(1));`
  - 게이트가 인정하는 형태: `xxx.somethingCalls`, `.calls(`, `.last(`, `.requests`, 이름에 api/fake/repo/service/sync가 든 변수의 필드를 `expect` (예: `expect(api.status, 'WORKING')`).
- 목록 항목의 Key는 순번이 아니라 **데이터의 id나 날짜**로 만든다. 순번으로 만들면 순서가 바뀌는 버그를 못 잡는다.
- 없는 API를 지어내지 않는다. `$`, `backend`, Fake에서 쓸 수 있는 것은 3단계에서 읽은 파일에 있는 것뿐이다.
- 시작 상태(로그인 여부, 저장된 값)는 `pumpApp` 인자로 정한다.
- `sleep`, `Future.delayed`, `skip` 금지.
- 응답 대기 중 상태(버튼 비활성화, 로딩)를 볼 때:
  ```dart
  // Fake 응답에 delay: Duration(seconds: 2) 를 준 상태에서
  await $.tester.tap(find.byKey(K.loginButton));
  await $.pump(const Duration(milliseconds: 500)); // 요청이 Fake 서버에 닿는다
  // 여기서 대기 중 상태를 expect
  await $.pump(const Duration(seconds: 2));        // 응답 도착
  await $.pumpAndSettle();
  ```

## 6. 검사와 수정

```bash
ftw check <피처>                       # 기기가 있으면: --device <device id>
```

FAIL이면 출력에 번호가 붙은 항목을 위에서부터 고친다. 컴파일 오류가 있으면 그것이 1번이다. `check` 는 백그라운드로 돌리지 말고 끝날 때까지 기다려 출력을 읽는다.

**테스트가 실패할 때** 허용되는 수정은 네 가지뿐이다: 컴파일 오류, 셀렉터와 Key, 대기 방식(`pump`), Fake 응답의 형식.
같은 테스트를 2번 고쳐도 실패하면 구현이 목록과 다른 것이다. 테스트를 그대로 두고 등록한다.

```bash
ftw suspect <피처> B2 --expected "퇴근하기 버튼 비활성화" --actual "버튼이 활성화되어 있음"
```

## 7. 버그 검출력 확인

통과한 테스트가 진짜로 버그를 잡는지 확인한다. 구현 한 줄을 망가뜨리면 스크립트가 테스트를 돌리고 **자동으로 원복**한다. 손으로 `lib/` 를 고쳐서 확인하지 않는다.

```bash
ftw mutate <피처> lib/<파일>.dart --old "<파일에 있는 코드 그대로>" --new "<망가뜨린 코드>"
```

- `DETECTED` 가 2번 이상 나와야 한다. 정상 경로에서 1번(API 호출 제거, 상태 갱신 제거), 에러 경로에서 1번(에러 문구 분기, 에러 처리 제거).
- `--old` 는 파일에 정확히 한 번 나오는 문자열이어야 한다.
- `NOT_DETECTED` 가 나오면 다른 줄을 망가뜨려 본다.

끝나면 `ftw check <피처>` 를 다시 실행한다.

## 8. 보고

`check` 가 `PASS` 와 함께 출력한 보고서를 **고치지 말고 그대로** 사용자에게 전달한다. 그 아래에 세 가지를 덧붙인다.

- 추가한 Key
- Fake 변경 사항
- 확인 못 한 것 (예: E2E 미실행, OpenAPI 스펙 없음, 목록의 가정 항목)

보고서의 `확인 필요: Bn: 실패한 뒤 기대값이 바뀌고 통과했다` 는 테스트를 구현에 맞춰 고쳤을 수 있다는 뜻이다. 그 줄을 지우지 말고 왜 바꿨는지 한 줄 덧붙인다.

`PASS` 를 받지 못했으면 완료라고 말하지 않는다. 마지막 `FAIL` 출력을 그대로 보고한다.
