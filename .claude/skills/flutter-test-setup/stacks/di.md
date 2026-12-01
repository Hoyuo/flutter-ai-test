# DI / 상태 관리별 주입 방법

어떤 방식이든 `pumpApp`의 계약은 같다: 테스트마다 새 의존성 그래프, 운영과 같은 루트 위젯, Fake 전송 계층 연결.
상태 관리 로직(Bloc, Notifier, ViewModel)은 **Fake하지 않는다.** 실제 코드가 Fake 서버를 상대로 돌아야 한다.

## get_it (수동 등록)

등록 함수가 선택적 인자를 받게 한다.

```dart
Future<void> configureDependencies({HttpClientAdapter? httpAdapter}) async {
  await getIt.reset();     // 테스트마다 깨끗한 컨테이너. 기존 dispose 로직과 충돌하는지 확인
  ...
}
```
키트: `await configureDependencies(httpAdapter: backend.dioAdapter);` 후 루트 위젯을 띄운다.

## injectable

생성된 `getIt.init()`을 부른 뒤, 클라이언트 등록만 테스트에서 덮어쓴다.

- 방법 A: `@Environment('test')` 모듈에 Fake 어댑터를 쓰는 Dio를 등록하고 `getIt.init(environment: 'test')`. 어댑터를 모듈에 넘길 방법(전역 변수나 사전 등록)이 필요하다.
- 방법 B(단순): `await getIt.reset(); getIt.registerSingleton<HttpClientAdapter>(...)`처럼 어댑터를 먼저 등록하고, Dio 모듈이 `getIt.isRegistered<HttpClientAdapter>()`일 때만 끼우게 한다.

## Riverpod

클라이언트를 Provider로 꺼내 쓰고 있어야 한다. 아니라면 클라이언트 Provider를 하나 만들고 Repository가 그것을 읽게 고친다.

```dart
// 키트
await pumpWidgetAndSettle(
  ProviderScope(
    overrides: [httpClientProvider.overrideWithValue(backend.httpClient)],
    child: const App(),
  ),
);
```

- **Riverpod 3.x는 실패한 Provider를 타이머로 자동 재시도한다.** 에러 케이스에서 `pumpAndSettle`이 `timed out`으로 죽는다. 키트의 `ProviderScope`에 `retry: (_, _) => null`을 준다(설치된 버전의 `provider_scope.dart`에서 인자 확인). 운영과 달라지는 부분이므로 재시도 동작 자체는 검증되지 않는다고 보고에 적는다.
- 테스트마다 새 `ProviderScope`를 만들므로 격리는 자동이다. 전역 `ProviderContainer`를 쓰는 앱이면 테스트마다 새로 만들게 한다.
- override 문법은 Riverpod 버전에 따라 다르다. 설치된 버전의 소스에서 확인한다.
- `main()`에서 `ProviderScope`로 감싸는 앱은 루트 위젯이 `App`인지 `ProviderScope(child: App)`인지 확인하고, 키트에서 같은 모양을 만든다.
- 테스트에서 상태를 직접 확인해야 하면 `ProviderScope.containerOf(element)`를 쓴다. 가능하면 화면과 Fake 서버 상태로 검증한다.

## provider / flutter_bloc (RepositoryProvider)

루트의 `MultiProvider`/`MultiRepositoryProvider`가 클라이언트나 Repository를 만든다. 루트 위젯이 **전송 어댑터만** 선택적 생성자 인자로 받게 한다.

```dart
class App extends StatelessWidget {
  const App({super.key, this.httpAdapter});
  final HttpClientAdapter? httpAdapter;   // null이면 운영 그대로
  ...
  // Dio를 만드는 기존 코드 바로 뒤에:
  // if (httpAdapter != null) dio.httpClientAdapter = httpAdapter!;
}
```
키트: `pumpWidgetAndSettle(App(httpAdapter: backend.dioAdapter))`.

완성된 Dio를 통째로 받게 하지 않는다. 인터셉터가 Dio와 함께 만들어지고 다른 객체(예: 401을 구독하는 AuthCubit)와 얽혀 있으면, 테스트가 그 조립을 복제해야 하고 운영과 어긋난다. `package:http`도 같다: Client만 받는다.

Bloc은 위젯 트리가 사라질 때 닫히므로 테스트 간 격리는 자동이다. `HydratedBloc`을 쓰면 저장소를 테스트마다 초기화한다: `storage.md`.

## 전역 싱글턴 / static

`ApiClient.instance`처럼 전역에 박혀 있으면 주입 지점이 없다. 최소 변경은 **테스트에서 바꿀 수 있는 setter**다.

```dart
class ApiClient {
  static ApiClient instance = ApiClient._(_buildDio());
  @visibleForTesting
  static void resetForTest(HttpClientAdapter adapter) => instance = ApiClient._(_buildDio()..httpClientAdapter = adapter);
}
```
전역 캐시나 static 상태가 더 있으면 전부 찾아 `resetForTest`에서 초기화한다. 놓치면 테스트 순서에 따라 결과가 달라진다.

## runApp 전에 초기화가 있는 앱

`main()`이 `await Firebase.initializeApp()`, 저장소 열기, **저장된 토큰 읽기**, 원격 설정 로드를 한다면 그 부분을 `bootstrap({...})` 함수로 묶고, 키트의 `pumpApp`이 Fake를 넣어 같은 함수를 부르게 한다. `main()`의 초기화 순서를 키트에 복사해 두지 않는다. 둘이 어긋나면 테스트가 운영과 다른 앱을 검증한다.

```dart
// main.dart
Future<void> main() async => runApp(await bootstrap());

// 키트: 저장소 시작 상태를 먼저 정하고(storage.md) 같은 bootstrap을 부른다.
await pumpWidgetAndSettle(await bootstrap(httpAdapter: backend.dioAdapter));
```
