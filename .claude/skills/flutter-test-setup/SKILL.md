---
name: flutter-test-setup
description: Dio + get_it를 쓰는 Flutter 프로젝트에 Patrol과 in-process Fake 백엔드 테스트 인프라를 한 번 설치한다. "테스트 환경 세팅", "Patrol 설정", "Fake 백엔드 설치", "flutter-test-setup" 요청 시 사용. 피처별 테스트 작성은 flutter-test-write 스킬이 담당한다.
---

# Flutter 테스트 인프라 설치 (프로젝트당 1회)

목표: 위젯 테스트와 Patrol E2E가 **같은 in-process Fake 백엔드**를 공유하게 만든다.
별도 Mock 서버, Docker, adb reverse는 쓰지 않는다. Patrol 테스트는 앱 프로세스 안에서 실행되므로 필요 없다.

## 0. 사전 확인 (코드 수정 전에)

아래를 찾아 사용자에게 한 번에 보고한다. 하나라도 예상과 다르면 수정 전에 멈추고 묻는다.

- Dio 인스턴스를 **생성하는 곳** (보통 get_it 등록부, `Dio(` 검색). 여러 개면 전부 나열.
- get_it 등록 진입점 (`GetIt.instance`, `getIt.register`, injectable 사용 여부 `@InjectableInit`).
- 앱 진입점과 flavor (`main*.dart`, `--flavor`, `--dart-define` 사용 여부).
- 네이티브 SDK나 WebView가 Dio를 거치지 않고 HTTP를 직접 호출하는지. 호출한다면 해당 기능은 이 방식으로 Fake할 수 없다고 보고한다.
- Flutter와 Patrol 버전. Flutter가 PATH에 없으면 FVM 경로를 쓴다 (`~/fvm/versions/<ver>/bin`).

## 1. Dio 교체 경로 추가 (앱 코드 변경 최소화)

DI 설정 함수가 선택적 `HttpClientAdapter`를 받게 바꾼다. 운영 동작은 바뀌지 않아야 한다.

```dart
Future<void> configureDependencies({HttpClientAdapter? httpAdapter}) async {
  await getIt.reset();               // 테스트마다 깨끗한 컨테이너
  final dio = Dio(BaseOptions(...)); // 기존 코드 그대로
  if (httpAdapter != null) dio.httpClientAdapter = httpAdapter;
  // 기존 인터셉터 등록은 그대로 둔다. 실제 인터셉터가 테스트에서도 실행돼야 한다.
  ...
}
```

- Dio가 여러 개면 모두 같은 adapter를 받게 한다.
- injectable을 쓰면 `@Environment('test')` 모듈로 Dio를 override하는 방식을 쓴다. adapter 주입 원칙은 같다.
- `getIt.reset()`이 기존 dispose 로직과 충돌하는지 확인한다.

## 2. 패키지와 Patrol 네이티브 설정

```bash
flutter pub add --dev patrol patrol_finders
```

**Android** (`android/app/build.gradle(.kts)`)
- `defaultConfig`: `testInstrumentationRunner = "pl.leancode.patrol.PatrolJUnitRunner"`, `testInstrumentationRunnerArguments["clearPackageData"] = "true"`
- `testOptions { execution = "ANDROIDX_TEST_ORCHESTRATOR" }`
- `dependencies { androidTestUtil("androidx.test:orchestrator:1.5.1") }`
- `templates/MainActivityTest.java`를 `android/app/src/androidTest/java/<패키지 경로>/`에 복사하고 package 선언을 앱 패키지로 바꾼다. MainActivity가 다른 이름이면 맞춘다.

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

## 3. 테스트 키트 설치

- `templates/fake_backend.dart`를 `test_support/fake_backend.dart`에 복사한다. 범용 코드라 수정하지 않는다.
- `templates/test_kit.dart`를 `test_support/test_kit.dart`에 복사하고 import 경로, App 위젯, `configureDependencies` 이름을 프로젝트에 맞춘다. 로그인 상태가 필요한 앱이면 `pumpApp`에서 토큰 저장소도 Fake로 준비한다.
- 위젯 Key 상수 파일 `lib/<...>/keys.dart` (`abstract final class K`)를 만든다. 기존 Key 규약이 있으면 그것을 따른다.

## 4. 동작 증명 (생략 금지)

가장 단순한 화면 하나로 다음 4가지를 실제로 실행하고 결과를 보고한다.

1. `dart analyze`에 에러 0개
2. `patrolWidgetTest` 1개 통과
3. `patrol test -t patrol_test/<파일> -d <device>` 1개 통과. 출력에서 **`Total: 1` 이상**인지 확인한다. `Total: 0`은 성공이 아니다.
4. 앱 코드에 버그를 일부러 심었을 때 2와 3이 실패하는지 확인하고, 코드를 원복한다.

## 5. CI 가드

- Patrol 출력에서 `Total: 0`이면 실패로 처리하는 스크립트를 추가한다.
- 테스트 이름에 쉼표가 있으면 실패시키는 lint를 추가한다: `grep -nE "patrol(Widget)?Test\('[^']*,"`

## 알려진 함정

- 테스트 이름에 **쉼표(,)** 가 있으면 Android Orchestrator가 테스트 이름을 쪼개서 0개로 실행되고, 그런데도 성공으로 보고된다.
- Patrol 4.x 네이티브 API는 `$.platform.mobile.*`이다. `$.native`는 deprecated.
- 위젯 테스트 환경은 실제 HTTP를 항상 400으로 막는다. 그래서 adapter 교체가 필수다.
