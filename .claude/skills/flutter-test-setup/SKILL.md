---
name: flutter-test-setup
description: Flutter 프로젝트에 Patrol과 in-process Fake 백엔드 테스트 인프라를 한 번 설치한다. 프로젝트의 스택(HTTP 클라이언트, DI와 상태 관리, 로컬 저장소, Firebase 등 비HTTP 의존성)을 먼저 감지하고 그에 맞는 Fake 지점을 고른다. "테스트 환경 세팅", "Patrol 설정", "Fake 백엔드 설치", "flutter-test-setup" 요청 시 사용. 피처별 테스트 작성은 flutter-test-write 스킬이 담당한다.
---

# Flutter 테스트 인프라 설치 (프로젝트당 1회)

목표: 위젯 테스트와 Patrol E2E가 **같은 in-process Fake**를 공유하고, 테스트를 unit test처럼 AAA로 쓸 수 있게 만든다.
별도 Mock 서버, Docker, adb reverse는 쓰지 않는다. Patrol 테스트는 앱 프로세스 안에서 실행되므로 필요 없다.

## 원칙: 앱의 Dart 코드가 소유한 가장 바깥 경계에서 Fake한다

경계가 바깥일수록 실제 코드(인터셉터, 직렬화, Repository, 상태 관리)가 테스트에서 더 많이 실행된다.

| 외부 의존성 | Fake 지점 | 문서 |
|---|---|---|
| HTTP (Dio, Retrofit, Chopper, `http`, GraphQL 쿼리/뮤테이션) | HTTP 클라이언트의 전송 계층 | `stacks/http.md` |
| 로컬 저장소 (shared_preferences, secure storage, DB) | 플러그인의 테스트용 구현 또는 임시 저장 위치 | `stacks/storage.md` |
| Dart에서 전송 계층을 바꿀 수 없는 것 (Firebase, WebSocket, gRPC, 결제·지도·소셜 로그인 SDK) | 앱의 Repository/Service 인터페이스 | `stacks/non-http.md` |

Fake를 앱에 끼워 넣는 방법은 DI 방식에 따라 다르다: `stacks/di.md`.

## 0. 스택 감지 (코드 수정 전에, 생략 금지)

`pubspec.yaml`과 `lib/`를 읽고 아래 표를 채워 사용자에게 **한 번에** 보고한다. 추측하지 말고 grep 결과로 채운다.

| 항목 | 찾는 방법 |
|---|---|
| HTTP 클라이언트 | pubspec의 `dio`, `retrofit`, `chopper`, `http`, `graphql`. 인스턴스 **생성 위치** 전부 (`Dio(`, `http.Client(`, `IOClient(`, `http.get(` 최상위 호출) |
| DI / 상태 관리 | `get_it`, `injectable`, `flutter_riverpod`, `provider`, `flutter_bloc`, 전역 싱글턴. 의존성 등록 진입점 |
| 로컬 저장소 | `shared_preferences`, `flutter_secure_storage`, `hive`, `isar`, `drift`, `sqflite`. 앱 시작 시 읽는 값(토큰, 온보딩 여부) |
| 비HTTP 의존성 | `firebase_*`, `cloud_firestore`, `web_socket_channel`, `grpc`, 결제·지도·소셜 로그인·광고 SDK, WebView |
| 앱 진입점 | `main*.dart`, flavor, `--dart-define` |
| `runApp` 전 초기화 | `main()`이 `runApp` 전에 await하는 것 전부: 저장된 토큰 읽기, `Firebase.initializeApp`, DB 열기, 원격 설정. 있으면 `bootstrap` 추출 대상이다(`stacks/di.md` 마지막 절) |
| 도구 버전 | Flutter, patrol, patrol_cli. Flutter가 PATH에 없으면 FVM 경로(`~/fvm/versions/<ver>/bin`) |

보고에는 **항목마다 이 방식으로 Fake가 되는지**를 적는다: 됨 / 앱 코드 수정 후 됨(무엇을) / 안 됨(이유).
"안 됨"이 핵심 흐름을 막으면 수정 전에 멈추고 사용자에게 알린다. 그 외에는 진행한다.

## 1. Fake를 끼울 자리 만들기 (앱 코드 변경 최소화)

운영 동작이 바뀌면 안 된다. 테스트에서만 다른 구현이 들어갈 **주입 지점**만 추가한다.

1. HTTP: `stacks/http.md`에서 프로젝트의 클라이언트에 해당하는 절을 따른다.
2. 주입: `stacks/di.md`에서 프로젝트의 DI 방식에 해당하는 절을 따른다.
3. 저장소: `stacks/storage.md`. 테스트마다 깨끗한 상태로 시작해야 한다.
4. 비HTTP: `stacks/non-http.md`. 인터페이스가 없으면 최소한으로 추출한다.

여러 스택이 섞인 프로젝트는 절을 조합한다. 표에 없는 라이브러리는 같은 원칙으로 주입 지점을 찾고, 찾은 방법을 보고에 적는다.
패키지 API는 버전마다 다르다. 기억에 의존하지 말고 `~/.pub-cache/hosted/pub.dev/<패키지>-<버전>/`의 소스와 예제를 확인한다.

## 2. 패키지와 Patrol 네이티브 설정

```bash
flutter pub add --dev patrol patrol_finders
```

**Android** (`android/app/build.gradle.kts`, Kotlin DSL 기준)
- `android { defaultConfig { ... } }` 안: `testInstrumentationRunner = "pl.leancode.patrol.PatrolJUnitRunner"`, `testInstrumentationRunnerArguments["clearPackageData"] = "true"`
- `android { ... }` 안: `testOptions { execution = "ANDROIDX_TEST_ORCHESTRATOR" }`
- 파일 최상위(없으면 맨 끝에 추가): `dependencies { androidTestUtil("androidx.test:orchestrator:1.5.1") }`
- Groovy(`build.gradle`)면 문법이 다르다: `testInstrumentationRunner "..."`, `testInstrumentationRunnerArguments clearPackageData: "true"`, `androidTestUtil "..."`. 설치된 `patrol-<ver>/example/android`를 본다.
- `templates/MainActivityTest.java`를 `android/app/src/androidTest/java/<패키지 경로>/`에 복사하고 첫 줄의 `package`를 앱의 namespace로 바꾼다(`sed -i '' '1s/.*/package <namespace>;/' <파일>`). MainActivity가 Kotlin(`.kt`)이어도 이 테스트는 Java 그대로 둔다. MainActivity가 다른 이름이면 맞춘다.

**pubspec.yaml**
```yaml
patrol:
  app_name: <앱 이름>
  android:
    package_name: <applicationId>
  ios:
    bundle_id: <bundle id>
```
flavor를 쓰면 `flavor:` 키도 추가한다.

**iOS**는 Patrol 공식 문서의 iOS 설정(RunnerUITests 타깃)을 따른다. 설치된 패키지의 `~/.pub-cache/hosted/pub.dev/patrol-<ver>/example/ios`를 기준으로 삼는다. 기억에 의존하지 않는다.

`.gitignore`에 `patrol_test/test_bundle.dart`를 추가한다.

## 3. 테스트 키트 설치

- `templates/fake_backend.dart`를 `test_support/fake_backend.dart`에 복사한다. 전송 계층과 무관한 코어라 수정하지 않는다.
- HTTP 클라이언트에 맞는 전송 어댑터를 `templates/transports/`에서 **같은 폴더**(`test_support/`)에 복사한다: `fake_dio.dart`(Dio, Retrofit) 또는 `fake_http.dart`(`http`). 해당하는 것이 없으면 `stacks/http.md`의 "새 전송 어댑터"를 따른다.
- `templates/test_kit.dart`를 `test_support/test_kit.dart`에 복사하고 `TODO(setup)` 표시를 프로젝트에 맞게 모두 채운다. 채운 뒤 `TODO(setup)`이 하나도 남으면 안 된다.
- 위젯 Key 상수 파일 `lib/keys.dart` (`abstract final class K`)를 만든다. 기존 Key 규약이 있으면 그것을 따른다. 목록 항목처럼 개수가 변하는 위젯은 함수로 둔다: `static Key todoItem(int id) => Key('todo_item_$id');`
- 도메인 Fake 파일을 만든 **뒤에** 키트에 export를 추가한다(순서가 바뀌면 analyze가 깨진다). 전송 어댑터는 키트 안에서만 쓰므로 export하지 않는다.

`pumpApp`이 지켜야 할 계약 (어떤 스택이든 같다):
1. 테스트마다 **새 의존성 그래프**로 시작한다. 이전 테스트의 싱글턴, 캐시, 저장소 값이 남지 않는다.
2. 운영과 **같은 루트 위젯**을 띄운다. 테스트 전용 화면 조립을 만들지 않는다.
3. 시작 상태(로그인 여부, 저장된 값)를 인자로 받는다. 저장소에서 오는 상태는 `stacks/storage.md`의 방법으로 넣고, 앱이 `runApp` 전에 읽으면 `stacks/di.md`의 bootstrap과 조합한다.
4. `addTearDown(() => expect(backend.undefinedCalls, isEmpty))`를 건다. 앱이 예외를 삼켜도 정의되지 않은 API 호출이 드러난다.

## 4. 동작 증명 (생략 금지)

가장 단순한 화면 하나로 다음 4가지를 실제로 실행하고 결과를 보고한다.

1. `flutter analyze`에 에러 0개
2. `patrolWidgetTest` 1개 통과
3. `patrol test -t patrol_test/<파일> -d <device>` 1개 통과. 출력에서 **`Total: 1` 이상**인지 확인한다. `Total: 0`은 성공이 아니다.
4. 앱 코드에 버그를 일부러 심었을 때 2와 3이 실패하는지 확인하고, 코드를 원복한다.

여기에 더해 **격리 확인**을 한다: 상태를 바꾸는 테스트를 같은 파일에 두 번 넣고, 두 번째가 깨끗한 상태에서 시작하는지 본다. 저장소를 쓰는 앱은 저장된 값이 다음 테스트로 새지 않는지도 본다.

기기를 쓸 수 없으면 3을 건너뛰지 말고 "E2E 미실행"으로 보고한다.

## 5. CI 가드

- Patrol 출력에서 `Total: 0`이면 실패로 처리하는 스크립트를 추가한다.
- 테스트 이름에 쉼표가 있으면 실패시키는 lint를 추가한다: `grep -nE "patrol(Widget)?Test\('[^']*,"`

## 6. 작성 게이트 설치

테스트 작성(`flutter-test-write`)은 약한 모델도 실행한다. 규칙을 글이 아니라 검사로 강제하는 게이트를 함께 설치한다.

- `.claude/skills/flutter-test-write/` 폴더(`SKILL.md`, `scripts/ftw.py`, `examples/`)가 프로젝트에 있어야 한다. 없으면 복사한다.
- `examples/` 의 파일을 4단계에서 만든 **이 프로젝트의** Fake, 위젯 테스트, E2E로 바꾼다. 다른 프로젝트의 예시를 남겨 두지 않는다.
- `.claude/settings.json` 의 `hooks` 에 아래 두 개를 추가한다(기존 훅은 유지하고 합친다).

```json
"PreToolUse": [{ "matcher": "Edit|Write|MultiEdit|NotebookEdit|Bash", "hooks": [{ "type": "command",
  "command": "python3 \"$CLAUDE_PROJECT_DIR/.claude/skills/flutter-test-write/scripts/ftw.py\" hook-pre", "timeout": 10 }] }],
"Stop": [{ "hooks": [{ "type": "command",
  "command": "python3 \"$CLAUDE_PROJECT_DIR/.claude/skills/flutter-test-write/scripts/ftw.py\" hook-stop", "timeout": 10 }] }]
```

- 4단계에서 만든 테스트로 게이트가 도는지 확인한다: `ftw.py start <피처>` → `plan-lock` → `mutate` 2번 → `check` 가 `PASS`.
- `.gitignore` 에 `.test_work/` 를 추가한다.

## 7. 보고 형식

```
## 테스트 인프라 설치 결과
- 감지한 스택: HTTP … / DI … / 저장소 … / 비HTTP …
- Fake 지점: (항목별로 어디에 끼웠는지)
- 앱 코드 변경: (파일과 이유. 운영 동작 변화 없음을 어떻게 확인했는지)
- 동작 증명: analyze / 위젯 테스트 / E2E Total N / 버그 심기 / 격리 확인
- Fake할 수 없는 것: (없으면 "없음")
- 스킬 문서와 달랐던 점: (다음 사람을 위해)
```

## 알려진 함정

- 테스트 이름에 **쉼표(,)** 가 있으면 Android Orchestrator가 테스트 이름을 쪼개서 0개로 실행되고, 그런데도 성공으로 보고된다.
- Patrol 4.x 네이티브 API는 `$.platform.mobile.*`이다. `$.native`는 deprecated.
- 위젯 테스트 환경은 실제 HTTP를 항상 400으로 막는다. 그래서 전송 계층 교체가 필수다.
- 위젯 테스트는 가짜 시간(FakeAsync)에서 돈다. 요청이 Fake 서버에 닿으려면 `pump`로 시간을 흘려야 한다. `tap()` 뒤 바로 호출 횟수를 세면 0일 수 있다.
- 코드 생성(build_runner)을 쓰는 프로젝트는 주입 지점을 바꾼 뒤 다시 생성한다.
