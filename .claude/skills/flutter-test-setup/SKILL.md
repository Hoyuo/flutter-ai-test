---
name: flutter-test-setup
description: Flutter 앱에 Patrol E2E와 jira-mock-server 연결을 한 번 설치한다. 앱이 테스트 때 목 서버 주소와 인터셉터를 쓰게 하고, Patrol 네이티브 설정, 테스트 헬퍼, 공통 목 응답, 작성 게이트를 넣는다. "테스트 환경 세팅", "Patrol 설정", "목 서버 연결", "flutter-test-setup" 요청 시 사용. 티켓별 테스트 작성은 flutter-test-write 스킬이 한다.
---

# Patrol E2E + 목 서버 설치 (앱당 1회)

목표: 테스트가 실제 앱을 기기에서 띄우고, 앱의 HTTP 요청은 **jira-mock-server**가 응답한다. 테스트는 Jira 티켓 하나마다 `patrol_test/<티켓>/`에, 그 티켓의 응답은 `e2e/mocks/<티켓>/`에 둔다.

jira-mock-server(`~/Documents/SideProject/jira-mock-server`)는 **읽기만** 한다. 그 저장소의 파일을 복사하거나 고치지 않는다. 응답 파일 쓰는 법은 그 저장소의 `README.md`(폴더 = 티켓, 파일 = endpoint, `_mock`, `_cases`, `_sequence`, 시나리오)를 읽는다.

## 0. 확인 (코드 수정 전에)

grep으로 확인하고 사용자에게 한 번에 보고한다.

| 항목 | 찾는 방법 | 안 되면 |
|---|---|---|
| HTTP 클라이언트 | pubspec의 `dio`, `retrofit`, `http`, `chopper`, `graphql`. `Dio(` 를 만드는 곳 전부 | Dio(Retrofit 포함)면 그대로 된다. `package:http` 는 `templates/mock_http_client.dart`(1단계, 3단계). 그 외는 멈추고 보고 |
| Dio를 만드는 곳과 DI | `get_it`, `injectable`, `riverpod`, `provider`, `bloc`. 앱 시작 때 Dio를 만드는 함수 | 전역 변수나 `main()` 안에서 바로 만들면 1단계에서 함수로 뺀다 |
| 시작 상태 저장소 | `shared_preferences`, `flutter_secure_storage`, `hive`. 앱 시작 때 읽는 토큰, 역할 | 3단계 `pumpApp` 에서 지운다 |
| 실시간 연결 | `web_socket_channel`, `socket_io`, Firebase | 목 서버는 HTTP만 다룬다. 그 화면은 E2E 대상이 아니라고 보고 |
| 기기 권한 | `geolocator`, `permission_handler`, `image_picker` | 권한 팝업은 Patrol 네이티브 조작으로 된다(작성 스킬) |
| 현재 위치 | `geolocator` 의 `getCurrentPosition` 을 부르는 곳 | 에뮬레이터에서는 응답하지 않을 수 있고 값도 테스트가 모른다. 3단계 `pumpApp` 에 고정 위치를 넣는 인자를 둔다. 앱이 `Geolocator` 를 화면에서 바로 부르면 1단계처럼 DI에 등록된 서비스 클래스로 뺀다 |
| 도구 | `patrol --version`, pubspec의 patrol. [호환표](https://patrol.leancode.co/documentation/compatibility-table) | patrol 4.9 이상은 patrol_cli 4.7 이상 |

## 1. 앱이 목 서버를 쓰게 할 자리 만들기

Dio를 만드는 함수가 **서버 주소와 추가 인터셉터를 인자로 받게** 한다. 인자를 안 주면 지금과 똑같이 동작해야 한다(운영 영향 없음).

```dart
// 예: get_it. lib/di.dart
Future<void> configureDependencies({
  String? baseUrl,
  List<Interceptor> interceptors = const [],
}) async {
  await getIt.reset();
  final dio = Dio(BaseOptions(
    baseUrl: baseUrl ?? const String.fromEnvironment('API_BASE_URL', defaultValue: 'https://api.example.com'),
  ));
  dio.interceptors
    ..addAll(interceptors)          // 테스트: mockInterceptor() 가 티켓 헤더를 붙이고 요청을 기록한다
    ..add(AuthInterceptor(session)); // 앱 인터셉터는 그대로
  // ...
}
```

- `getIt.reset()` 처럼 **다시 불러도 새 상태로 시작**해야 한다. 테스트마다 부른다.
- injectable 도 같다. 앱 시작 함수가 `baseUrl` 과 `interceptors` 를 받아 Dio에 넘기면 된다.
- **DI 컨테이너 없이 `main()` 에서 만들어 `RepositoryProvider`/`BlocProvider` 로 넘기는 앱**(Bloc 등): `main()` 본문을 루트 위젯을 돌려주는 함수로 옮기고 `main()` 은 `runApp(await buildApp())` 만 한다. 함수가 매번 새 객체를 만들므로 따로 초기화할 것이 없다.
  ```dart
  // lib/bootstrap.dart (예)
  Future<Widget> buildApp({String? baseUrl, List<Interceptor> interceptors = const [],
                           LocationService location = const LocationService()}) async {
    final prefs = await SharedPreferences.getInstance();
    final session = SessionCubit(prefs);
    final dio = Dio(BaseOptions(baseUrl: baseUrl ?? _baseUrl))
      ..interceptors.addAll(interceptors)      // 앱 인터셉터보다 앞
      ..interceptors.add(/* 앱 인터셉터 그대로 */);
    return MultiRepositoryProvider(
      providers: [RepositoryProvider(create: (_) => CafeApi(dio)), RepositoryProvider.value(value: location)],
      child: BlocProvider.value(value: session, child: const App()),
    );
  }
  // pumpApp: prefs.clear() 와 시작 상태를 넣은 뒤
  //          await $.pumpWidgetAndSettle(await buildApp(baseUrl: mockBaseUrl.toString(), interceptors: [mockInterceptor()], ...))
  ```
- **Riverpod**(Dio를 provider 안에서 만드는 앱): 시작 함수 대신 provider 두 개를 두고 Dio provider가 읽게 한다. 테스트는 `ProviderScope` 의 `overrides` 로 값을 넣는다(3단계).
  ```dart
  // lib/api.dart (예)
  final apiBaseUrlProvider = Provider<String>((ref) => _baseUrl);                 // 기본값 = 운영 주소
  final extraInterceptorsProvider = Provider<List<Interceptor>>((ref) => const []);
  final dioProvider = Provider<Dio>((ref) {
    final dio = Dio(BaseOptions(baseUrl: ref.watch(apiBaseUrlProvider)));
    dio.interceptors.addAll(ref.watch(extraInterceptorsProvider));               // 앱 인터셉터보다 앞
    // ... 앱 인터셉터 그대로
    return dio;
  });
  ```
- **`package:http` 앱**: 서버 주소와 `http.Client` 를 바꿀 수 있게 한다(Riverpod이면 provider 두 개, get_it이면 시작 함수 인자). 주소를 파일 상수로 바로 쓰는 API 클래스는 생성자로 주소를 받게 하고 provider 에서 넘긴다. 테스트는 `templates/mock_http_client.dart` 를 `patrol_test/support/` 에 복사하고 클라이언트를 `MockHttpClient()` 로 바꾼다. 이 래퍼가 티켓 헤더, `mockRequests` 기록, 목 누락 기록을 맡는다(Dio의 `mockInterceptor()` 와 같은 일).
  ```dart
  final apiBaseUrlProvider = Provider<String>((ref) => _baseUrl);
  final httpClientProvider = Provider<http.Client>((ref) => http.Client());
  // pumpApp: overrides 에 apiBaseUrlProvider.overrideWithValue(mockBaseUrl.toString()),
  //                     httpClientProvider.overrideWithValue(MockHttpClient())
  ```
- **현재 위치를 쓰는 앱**(0단계 표): `Geolocator` 를 화면이나 상태 클래스에서 바로 부르면, 그 호출을 아래 모양의 클래스로 옮기고 DI(get_it 등록 또는 Riverpod provider)로 얻게 한다. 로직은 그대로 옮긴다(동작 보존). 3단계의 `FakeLocation` 이 이 클래스를 상속한다.
  ```dart
  class LocationService {
    const LocationService();
    /// 권한을 확인하고 정하지 않았으면 요청한다. 허용이면 true.
    Future<bool> ensurePermission() async { /* 앱에 있던 checkPermission/requestPermission 로직 */ }
    Future<Position> currentPosition() => Geolocator.getCurrentPosition();
  }
  final locationServiceProvider = Provider<LocationService>((ref) => const LocationService()); // Riverpod
  ```
- 앱 코드는 이 주입 지점 외에 바꾸지 않는다.

## 2. 패키지와 네이티브 설정

**pubspec.yaml** (`dev_dependencies`)

```yaml
  patrol: ^4.12.0
  patrol_finders: ^3.7.1
  mock_server_flutter:
    git:
      url: git@github.com:Hoyuo/jira-mock-server.git
      path: packages/mock_server_flutter
```

`flutter pub get` 이 이 git 의존성을 받지 못하면(권한, 네트워크) 멈추고 사용자에게 알린다. 2026-12-03 기준 v0.3.0(`e4cbf77`)으로 확인했다.

```yaml
patrol:
  app_name: <앱 이름>
  android:
    package_name: <applicationId>
  ios:
    bundle_id: <bundle id>
```

**Android 평문 HTTP (debug와 profile만).** 목 서버는 `http://127.0.0.1:<포트>` 다.
- `templates/network_security_config.xml` 을 `android/app/src/debug/res/xml/` 과 `android/app/src/profile/res/xml/` 에 복사한다.
- `android/app/src/debug/AndroidManifest.xml` 과 `android/app/src/profile/AndroidManifest.xml` 의 `</manifest>` 앞에 `<application android:networkSecurityConfig="@xml/network_security_config" />` 를 넣는다.
- `src/main` 은 건드리지 않는다(release는 그대로).

**Android Patrol** (`android/app/build.gradle.kts`)
- `defaultConfig` 안: `testInstrumentationRunner = "pl.leancode.patrol.PatrolJUnitRunner"`, `testInstrumentationRunnerArguments["clearPackageData"] = "true"`
- `android { }` 안: `testOptions { execution = "ANDROIDX_TEST_ORCHESTRATOR" }`
- 파일 끝: `dependencies { androidTestUtil("androidx.test:orchestrator:1.5.1") }`
- Groovy(`build.gradle`)는 문법이 다르다. `~/.pub-cache/hosted/pub.dev/patrol-<버전>/example/android` 를 본다.
- `templates/MainActivityTest.java` 를 `android/app/src/androidTest/java/<패키지 경로>/` 에 복사하고 첫 줄 전체(주석 포함)를 `package <앱 namespace>;` 로 바꾼다. `MainActivity` 가 Kotlin이어도 이 파일은 Java 그대로 둔다.
- 템플릿에서 복사한 파일에는 `TODO(setup)` 이 하나도 남으면 안 된다.

**iOS** (macOS + Xcode)
1. `flutter build ios --config-only --no-codesign`
2. 프로젝트 루트에서 `ruby .claude/skills/flutter-test-setup/templates/add_ios_ui_test_target.rb <bundle id>`. bundle id는 `ios/Runner.xcodeproj/project.pbxproj` 의 `PRODUCT_BUNDLE_IDENTIFIER` 다(Android applicationId와 다를 수 있다. 예: `com.example.foodDelivery`).
3. CocoaPods 프로젝트(`ios/Podfile` 이 있음)만 `cd ios && pod install`. Swift Package Manager 프로젝트(Podfile 없음)는 2번 스크립트가 플러그인 패키지를 `RunnerUITests` 에 연결하므로 할 일이 없다.
4. `pubspec.yaml` 의 `patrol:` 에 `ios: bundle_id: <bundle id>` 가 있는지 본다(Android만 설치했던 앱은 빠져 있다).
5. 확인: `xcodebuild -list -project ios/Runner.xcodeproj` 에 `RunnerUITests`
- 2번 스크립트는 기존 `RunnerTests` 의 병렬 실행(`parallelizable`)을 끈다. 1번이 만드는 `ios/**/xcshareddata/swiftpm/` 는 Xcode가 만드는 패키지 상태 파일이다. 커밋할지는 앱의 기존 규칙을 따른다(테스트에는 필요 없다).
- iOS 시뮬레이터는 `127.0.0.1` 이 Mac 이라서 주소 설정이 따로 필요 없다. iOS 실기기는 지원하지 않는다.

**analysis_options.yaml** 의 `analyzer: exclude:` 에 `patrol_test/test_bundle.dart`. `.gitignore` 에도 같은 줄과 `.test_work/`.

**여러 티켓을 동시에 돌릴 때 (선택).** 티켓 하나는 기기 실행이 90% 넘는 시간을 쓴다. Android 에뮬레이터를 여러 대 켜 두면 작성 게이트(`--device auto`)가 비어 있는 것을 골라 쓴다. M1 Max(메모리 64GB, 10코어)에서 3대가 가장 효율적이었다(처리량 약 2.5배, 4대는 6%만 더 빠름). 에뮬레이터 메모리는 4GB로 둔다(2GB에서는 테스트 서비스가 죽었다).
```bash
AM=~/Library/Android/sdk/cmdline-tools/latest/bin/avdmanager
echo no | $AM create avd -n ftw_2 -k "system-images;android-36;google_apis;arm64-v8a" -d pixel_6
sed -i '' 's/^hw.ramSize=.*/hw.ramSize=4096/' ~/.android/avd/ftw_2.avd/config.ini
~/Library/Android/sdk/emulator/emulator -avd ftw_2 -port 5556 -no-window -no-audio -no-boot-anim -no-snapshot &
```
같은 AVD를 두 번 켤 수는 없다(`-read-only` 로 켠 경우만 된다). 대수만큼 AVD를 만든다. 이미지는 설치된 것(`ls ~/Library/Android/sdk/system-images`)을 쓴다.

## 3. 테스트 헬퍼와 공통 목

- `templates/mock_support.dart` 를 `patrol_test/support/app.dart` 로 복사하고 `TODO(setup)` 을 모두 채운다. 채운 뒤 `TODO(setup)` 이 남으면 안 된다.
  - `useMock(ticket, scenario:)`: 그대로 둔다.
  - `pumpApp($, ...)`: 앱 저장소를 지우고, 1단계 함수에 `baseUrl: mockBaseUrl.toString()` 과 `interceptors: [mockInterceptor()]` 를 넘기고, 시작 상태(로그인한 역할 등)를 넣고, 운영과 같은 루트 위젯을 띄운다. `pumpApp` 은 테스트마다 1단계 함수를 다시 부르므로 그 함수가 `getIt.reset()` 같은 초기화로 시작해야 한다(없으면 두 번째 테스트부터 중복 등록 오류).
  - 시작 상태 예(역할 로그인): 앱이 시작 때 읽는 저장소에 토큰, 역할, 이름을 넣는다.
    ```dart
    if (signedInAs != null) {
      await getIt<AuthStorage>().save(accessToken: 'token-${signedInAs.toLowerCase()}', role: signedInAs, name: name);
    }
    ```
    - **토큰은 ASCII로 만든다.** 토큰은 `Authorization` 헤더에 들어가고, Dio는 헤더에 한글이 있으면 요청을 보내지 않고 실패한다(목 서버에는 아무것도 오지 않는다). 화면에 보일 이름(`김미나`)과 토큰(`token-test`)은 따로 둔다.
    - 앱의 저장 함수가 있으면 그것을 부른다(예: `await SessionCubit(prefs).signIn('token-test', '김미나');`). 없어서 저장 키(`'accessToken'`)를 직접 쓰면, 그 키를 앱 어디서 가져왔는지 주석에 적는다(앱 쪽 키가 바뀌면 조용히 깨진다).
  - **Riverpod 앱:** 1단계 provider 를 `ProviderScope` 의 `overrides` 로 바꾼다. 테스트마다 `key: UniqueKey()` 를 줘야 상태가 새로 만들어진다(`getIt.reset()` 에 해당).
    ```dart
    await $.pumpWidgetAndSettle(ProviderScope(
      key: UniqueKey(),
      overrides: [
        prefsProvider.overrideWithValue(prefs),                       // main() 이 덮어쓰던 것은 그대로
        apiBaseUrlProvider.overrideWithValue(mockBaseUrl.toString()),
        extraInterceptorsProvider.overrideWithValue([mockInterceptor()]),
        if (location != null) locationServiceProvider.overrideWithValue(location),
        // package:http 앱은 extraInterceptorsProvider 대신 httpClientProvider.overrideWithValue(MockHttpClient())
      ],
      child: const App(),                                             // main() 과 같은 루트 위젯
    ));
    ```
  - 현재 위치를 쓰는 앱만(`import 'package:geolocator/geolocator.dart';` 필요): 같은 파일에 위치 서비스를 상속한 `FakeLocation` 을 만들고 `pumpApp` 에 `LocationService? location` 인자를 둔다. 서버를 목 서버로 바꾸듯 위치도 테스트가 정한다.
    ```dart
    class FakeLocation extends LocationService {
      FakeLocation({required this.lat, required this.lng}) : granted = true;  // 권한 허용, 위치 (lat, lng)
      FakeLocation.denied() : lat = 0, lng = 0, granted = false;              // 권한 거부
      final double lat, lng;
      final bool granted;
      @override
      Future<bool> ensurePermission() async => granted;
      @override
      Future<Position> currentPosition() async => Position(latitude: lat, longitude: lng,
          timestamp: DateTime(2026, 1, 1), accuracy: 1, altitude: 0, altitudeAccuracy: 0,
          heading: 0, headingAccuracy: 0, speed: 0, speedAccuracy: 0);
    }
    // get_it: pumpApp 안, 1단계 함수를 부른 뒤
    if (location != null) {
      getIt.unregister<LocationService>();
      getIt.registerSingleton<LocationService>(location);
    }
    // Riverpod: 위 ProviderScope overrides 의 locationServiceProvider.overrideWithValue(location)
    ```
    `location` 을 안 주면 실제 위치 서비스를 쓴다(권한 팝업 자체를 확인하는 테스트용).
- 위젯 Key 상수 파일 `lib/keys.dart` (`abstract final class K`)가 없으면 만든다. 기존 인라인 `Key('...')` 는 같은 문자열로 상수를 만든다.
- `e2e/mocks/common/` 에 **모든 티켓이 쓰는 응답만** 둔다(예: 로그인, 내 정보). 응답 모양은 API 스펙(OpenAPI, PRD의 API 절)과 글자 그대로 같게 쓴다. API가 공통 껍데기를 쓰지 않으면 `_envelope.json` 을 만들지 않는다.

## 4. 동작 증명 (생략 금지)

티켓 `SETUP-1` 로 작성 게이트까지 한 번 돌린다. 시작 화면 하나로 충분하다.

`test_plans/SETUP-1.md` 견본(화면과 문구만 바꾼다):

```
# SETUP-1 설치 증명
- [B1] 앱을 열면 시작 화면에 서버가 준 '<화면 문구>' 가 보인다 (출처: 가정 - 설치 증명)
- [B2] 시작 화면 조회가 500으로 실패하면 '<오류 문구>' 가 보인다 (출처: 가정 - 에러 경로)
- [B3] 시작 화면을 열면 조회 요청이 1번 가고 인증 헤더가 붙는다 (출처: 가정 - 요청 기록 확인)
- [B4] 조회 결과가 비어 있으면 '<빈 목록 문구>' 가 보인다 (출처: 가정 - 빈 데이터)
- [B5] <시작 화면의 다른 상태 하나> (출처: 가정 - 설치 증명)

## 가정 / 모호한 점
- 설치 증명용 목록이다. PRD 없음.
```

로그인 화면이 첫 화면인 앱은 이렇게 바꾼다: B1 로그인하면 홈 제목, B2 500이면 오류 문구, B3 로그인 요청이 1번 가고 본문 값 확인, B4 401이면 오류 문구, B5 칸이 비면 버튼 비활성. 시나리오 폴더 이름(`server-error`, `unauthorized` 등)은 자유다.

게이트가 목록에 요구하는 것: 항목 5개 이상, B1부터 빈 번호 없이, 에러 항목 1개 이상(문장에 실패, 오류, 에러 또는 4xx·5xx 상태 코드), 파일 끝 `## 가정 / 모호한 점` 절. 문장에 큰따옴표와 `\` 는 쓰지 않는다. `<...>` 는 앱의 실제 문구로 바꾼다(남아 있으면 잠기지 않는다). 문장 하나는 한글 50자 안팎까지(넘으면 `plan-lock` 이 몇 자 줄일지 알려 준다).

- 순서:
  1. 1~3단계의 `lib/` 변경을 모두 마친다(`start` 가 그때의 `lib/` 를 기준으로 삼는다. 그 뒤의 `lib/` 변경은 Key 추가만 허용된다).
  2. `ftw start SETUP-1` → `test_plans/SETUP-1.md` 작성 → `ftw plan-lock SETUP-1`. 잠그면 테스트 이름 목록이 출력된다. 이름은 그 출력을 그대로 복사한다(따옴표와 쉼표가 빠져 있다).
  3. 목: `e2e/mocks/SETUP-1/...`, 실패는 `_scenarios/server-error/...`, 빈 목록은 `_scenarios/empty/...`.
  4. 테스트: `patrol_test/setup_1/smoke_test.dart`, 맨 위에 `const ticket = 'SETUP-1';`. 쓰는 법은 작성 스킬 5단계.
  5. `ftw check SETUP-1 --device <기기>`. **목 서버 기동, `adb reverse`, `patrol test` 는 `check` 가 직접 한다.** 서버를 따로 띄우지 않는다.
  6. `ftw mutate ...` 2번(정상 경로 1번, 에러 경로 1번. 작성 스킬 7단계) → `ftw check` 가 `PASS`.

## 5. 작성 게이트 설치

- `.claude/skills/flutter-test-write/` (`SKILL.md`, `scripts/ftw.py`)가 프로젝트에 있어야 한다. 없으면 이 저장소의 같은 폴더를 복사한다.
- `.claude/settings.json` 의 `hooks` 에 합친다(기존 훅 유지):

```json
"PreToolUse": [{ "matcher": "Edit|Write|MultiEdit|NotebookEdit|Bash", "hooks": [{ "type": "command",
  "command": "python3 \"$CLAUDE_PROJECT_DIR/.claude/skills/flutter-test-write/scripts/ftw.py\" hook-pre", "timeout": 10 }] }],
"Stop": [{ "hooks": [{ "type": "command",
  "command": "python3 \"$CLAUDE_PROJECT_DIR/.claude/skills/flutter-test-write/scripts/ftw.py\" hook-stop", "timeout": 10 }] }],
"SubagentStop": [{ "hooks": [{ "type": "command",
  "command": "python3 \"$CLAUDE_PROJECT_DIR/.claude/skills/flutter-test-write/scripts/ftw.py\" hook-stop", "timeout": 10 }] }]
```

## 6. 보고 형식

```
## 테스트 인프라 설치 결과
- 확인한 스택: HTTP … / DI … / 저장소 … / 실시간 연결 … / 기기 권한 …
- 앱 코드 변경: (파일과 이유. 인자를 안 주면 운영과 같다는 것을 어떻게 확인했는지)
- 공통 목: (endpoint 목록)
- 동작 증명: SETUP-1 게이트 PASS 여부, 기기, Total N
- E2E로 할 수 없는 것: (없으면 "없음")
- 문서와 달랐던 점:
```

## 알려진 함정

- 테스트 이름에 쉼표가 있으면 Android에서 0개 실행이 성공처럼 보인다. 게이트가 정한 이름을 그대로 쓴다.
- 기기 하나에서 patrol은 한 번에 하나만 돈다. 게이트가 기기 잠금을 잡는다.
- 네트워크 응답은 프레임이 아니다. `pumpAndSettle` 이 응답보다 먼저 끝날 수 있으니 `waitUntilVisible` 로 기다린다.
- Patrol 4.x 네이티브 API는 `$.platform.mobile.*` 이다.
- 이 문서의 `sed -i ''` 는 macOS 문법이다.
