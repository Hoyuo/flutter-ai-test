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
| 도구 버전 | Flutter, patrol, patrol_cli. Flutter가 PATH에 없으면 FVM 경로(`~/fvm/versions/<ver>/bin`). patrol과 patrol_cli를 [호환표](https://patrol.leancode.co/documentation/compatibility-table)와 대조한다(맞지 않으면 iOS 빌드가 깨진다) |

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

**iOS** (macOS + Xcode 필요. Xcode GUI 없이 스크립트로 RunnerUITests 타깃을 만든다)
1. 버전 호환 확인: `patrol --version`과 pubspec의 patrol 버전을 [호환표](https://patrol.leancode.co/documentation/compatibility-table)와 대조한다. patrol 4.9 이상은 patrol_cli 4.7 이상이 필요하다. 낮으면 `dart pub global activate patrol_cli`. Android는 구버전 CLI로도 통과해서 놓치기 쉽다.
2. `flutter build ios --config-only --no-codesign` — SPM 프로젝트는 `ios/Flutter/ephemeral/Packages/FlutterGeneratedPluginSwiftPackage`, CocoaPods 프로젝트는 `ios/Podfile`이 준비된다. `--no-codesign`이 없으면 서명 인증서가 없는 Mac에서 종료 코드 1로 끝난다.
3. 프로젝트 루트에서 `ruby .claude/skills/flutter-test-setup/templates/add_ios_ui_test_target.rb <bundle id>` (예: `com.example.myApp`). `xcodeproj` gem은 CocoaPods에 들어 있다. 스크립트가 하는 일: `ios/RunnerUITests/RunnerUITests.m` 생성, UI Testing Bundle 타깃 추가(Runner와 같은 배포 타깃, 같은 xcconfig, Debug/Release/Profile), `xcode_backend build`/`embed_and_thin` 단계, User Script Sandboxing 끔, SPM이면 `FlutterGeneratedPluginSwiftPackage` 연결, Podfile이 있으면 `target 'RunnerUITests' do inherit! :complete end` 추가, `Runner.xcscheme`의 Test에 추가하고 병렬 실행 끔. 다시 실행해도 안전하다.
4. CocoaPods 프로젝트만: `cd ios && pod install`. `did not set the base configuration ... RunnerUITests` 경고는 무시한다(patrol 예제와 같은 구성이고 통과를 확인했다).
5. 확인: `xcodebuild -list -project ios/Runner.xcodeproj`의 Targets에 `RunnerUITests`, `flutter build ios --simulator --debug`가 `✓ Built`(앱 빌드가 안 깨졌는지).
6. 실행: `xcrun simctl list devices available`에서 UDID를 골라 `xcrun simctl boot <UDID>; xcrun simctl bootstatus <UDID> -b` 후 `patrol test -t patrol_test/<파일> -d <UDID>`. 이름 대신 UDID를 쓴다(같은 이름이 여러 런타임에 있을 수 있다).

iOS 함정:
- `TEST BUILD FAILED`만 보이고 원인이 없으면 `--verbose`로 다시 돌린다. `Undefined symbols ... _OBJC_CLASS_$_XCUIApplication ... in PatrolImpl.o`는 patrol_cli가 낮다는 뜻이다(1번).
- SPM 첫 빌드는 GitHub에서 CocoaAsyncSocket을 받는다. 네트워크가 필요하고 몇 분 걸린다. `ios/Runner.xcworkspace/xcshareddata/swiftpm/Package.resolved`와 `ios/Runner.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved`가 새로 생기는데 커밋 대상이다.
- flavor가 있으면 스크립트는 `Runner.xcscheme`만 고친다. flavor 스킴마다 Test에 RunnerUITests를 넣고 병렬 실행을 끈다(scheme XML의 `parallelizable = "NO"`).
- 공식 문서의 Xcode 단계를 손으로 하려면 [iOS setup](https://patrol.leancode.co/documentation#ios-setup)과 `~/.pub-cache/hosted/pub.dev/patrol-<ver>/example/ios`를 본다.

`.gitignore`에 `patrol_test/test_bundle.dart`를 추가한다. 같은 파일을 `analysis_options.yaml`의 `analyzer: exclude:`에도 추가한다(생성 파일이라 analyze 경고가 난다).

## 3. 테스트 키트 설치

- `templates/fake_backend.dart`를 `test_support/fake_backend.dart`에 복사한다. 전송 계층과 무관한 코어라 수정하지 않는다.
- HTTP 클라이언트에 맞는 전송 어댑터를 `templates/transports/`에서 **같은 폴더**(`test_support/`)에 복사한다: `fake_dio.dart`(Dio, Retrofit) 또는 `fake_http.dart`(`http`). 해당하는 것이 없으면 `stacks/http.md`의 "새 전송 어댑터"를 따른다.
- `templates/test_kit.dart`를 `test_support/test_kit.dart`에 복사하고 `TODO(setup)` 표시를 프로젝트에 맞게 모두 채운다. 채운 뒤 `TODO(setup)`이 하나도 남으면 안 된다.
- 위젯 Key 상수 파일 `lib/keys.dart` (`abstract final class K`)를 만든다. 기존 Key 규약이 있으면 그것을 따른다. 목록 항목처럼 개수가 변하는 위젯은 함수로 둔다: `static Key todoItem(int id) => Key('todo_item_$id');`
  기존 화면에 인라인 `Key('login_button')`이 있으면 같은 문자열로 `K`에 상수를 만들고 위젯을 `key: K.loginButton`으로 바꾼다. 문자열을 바꾸지 않는다.
- 도메인 Fake 파일을 만든 **뒤에** 키트에 export를 추가한다(순서가 바뀌면 analyze가 깨진다). 전송 어댑터는 키트 안에서만 쓰므로 export하지 않는다.

`pumpApp`이 지켜야 할 계약 (어떤 스택이든 같다):
1. 테스트마다 **새 의존성 그래프**로 시작한다. 이전 테스트의 싱글턴, 캐시, 저장소 값이 남지 않는다.
2. 운영과 **같은 루트 위젯**을 띄운다. 테스트 전용 화면 조립을 만들지 않는다.
3. 시작 상태(로그인 여부, 저장된 값)를 인자로 받는다. 저장소에서 오는 상태는 `stacks/storage.md`의 방법으로 넣고, 앱이 `runApp` 전에 읽으면 `stacks/di.md`의 bootstrap과 조합한다.
4. `addTearDown(() => expect(backend.undefinedCalls, isEmpty))`를 건다. 앱이 예외를 삼켜도 정의되지 않은 API 호출이 드러난다.

HTTP가 없는 프로젝트(Firebase 등)는 `backend` 인자와 4번 가드를 빼고 Fake repository들을 인자로 받는다. Assert는 Fake의 호출 기록(`auth.signInCalls`)으로 한다.

```dart
// templates/test_kit.dart 의 `extension PumpApp on PatrolTester { ... }` 안에 둔다.
// pumpWidgetAndSettle 은 PatrolTester 의 메서드다. extension 밖에서는 `$.pumpWidgetAndSettle(...)` 로 부른다.
extension PumpApp on PatrolTester {
  Future<void> pumpApp({required FakeAuthRepository auth, required FakePostRepository posts}) async {
    await pumpWidgetAndSettle(await bootstrap(authRepository: auth, postRepository: posts));
  }
}
```

## 4. 동작 증명 (생략 금지)

가장 단순한 화면 하나로 증명 테스트를 쓴다. 처음부터 **게이트 형식**으로 쓴다(6단계에서 그대로 게이트를 돌린다).
피처명은 `setup-proof`. 목록은 증명용이라 서브에이전트 없이 직접 써도 된다.

`test_plans/setup-proof.md` 견본. 화면과 문구만 프로젝트에 맞게 바꾼다. 쉼표와 큰따옴표를 쓰지 않는다.

```
# setup-proof
- [B1] 앱을 열면 목록 화면에 서버의 항목 '장보기' 가 보인다 (출처: 가정 - 설치 증명 정상 경로)
- [B2] 목록 조회가 500으로 실패하면 '불러오지 못했어요' 가 보인다 (출처: 가정 - 설치 증명 에러 경로)
- [B3] 로그인된 상태로 시작하면 로그인 화면 없이 목록 화면이 보인다 (출처: 가정 - 시작 상태 주입)
- [B4] 항목을 추가하면 서버에 추가 요청이 1번 가고 목록에 새 항목이 보인다 (출처: 가정 - 화면 밖 검증)
- [B5] E2E 사용자가 앱을 열고 항목을 추가하면 목록에 새 항목이 보인다 (출처: 가정 - 설치 증명 E2E)

## 가정 / 모호한 점
- 설치 증명용 목록이다. PRD 없음.
```

- 에러 항목 문장에는 `실패`, `오류`, `에러` 중 한 단어를 넣는다(게이트가 검사한다).
- 테스트 이름은 `[Bn] 문장` 그대로. B1~B4는 `test/setup_proof_test.dart`, B5는 `patrol_test/setup_proof_e2e_test.dart`.
- 위젯 테스트 4개 중 2개 이상에 화면 밖 검증(`backend.calls(...)`, `auth.signInCalls` 등)을 넣는다.

실행하고 결과를 보고한다.

1. `flutter analyze`에 에러 0개
2. 위젯 테스트 통과
3. `patrol test -t patrol_test/setup_proof_e2e_test.dart -d <device>` 통과. 출력에서 **`Total: 1` 이상이고 `Successful`이 `Total`과 같은지**, 종료 코드가 0인지 본다. `Total: 0`은 성공이 아니다.
4. 앱 코드에 버그를 일부러 심었을 때 2와 3이 실패하는지 확인하고, 코드를 원복한다. 위젯 테스트는 6단계의 `mutate`로 대신해도 된다.

**격리 확인**은 임시 파일로 한다(게이트는 E2E를 1개만 허용한다): 상태를 바꾸는 테스트를 `test/tmp_isolation_test.dart`에 두 번 넣고, 두 번째가 깨끗한 상태에서 시작하는지 본 뒤 **파일을 지운다**. 저장소를 쓰는 앱은 저장된 값이 다음 테스트로 새지 않는지도 본다.

기기를 쓸 수 없으면 3을 건너뛰지 말고 "E2E 미실행"으로 보고한다.

## 5. CI 가드

`templates/patrol_guard.sh`를 `tool/patrol_guard.sh`에 복사하고 `chmod +x` 한다.
- 로그를 주면: `Total: 0`이거나 `Successful`이 `Total`과 다르면 실패.
- 항상: `patrol_test/` 의 테스트 이름에 쉼표가 있으면 실패(작은따옴표, 큰따옴표, 이름이 다음 줄에 있는 경우 모두).

```bash
set -o pipefail; patrol test -d <device> 2>&1 | tee patrol.log && tool/patrol_guard.sh patrol.log
```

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

- 4단계의 `setup-proof`로 게이트가 도는지 확인한다: `ftw.py start setup-proof` → `plan-lock setup-proof` → `mutate` 2번(정상 경로 1, 에러 경로 1) → `check setup-proof` 가 `PASS`. `start`는 이미 써 둔 목록과 테스트로 해도 된다. 단 1~4단계의 `lib/` 변경이 끝난 **뒤에** 한다(`start`가 그 시점의 `lib/`를 기준으로 삼는다).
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
- 기기 하나에서 patrol은 **한 번에 하나만** 돌린다. 동시에 돌리면 `Process crashed`, `Total: 0`, 다른 프로젝트의 테스트 이름이 출력된다.
- patrol 요약은 테스트가 실패해도 `Failed: 0`일 수 있다. `Successful == Total`과 종료 코드 0을 본다(`tool/patrol_guard.sh`).
- 이 문서의 `sed -i ''`는 macOS 문법이다. Linux는 `sed -i`.
