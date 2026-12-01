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
`configureDependencies`가 동기이고 안에서 reset하지 않는 앱은 키트의 `pumpApp`에서 `await getIt.reset();`을 먼저 부른다.

## injectable

전송 계층(또는 DB executor)을 `getIt.init()` **전에** 등록하고, 모듈이 등록돼 있을 때만 쓰게 한다.
모듈 getter는 인자를 받을 수 없으므로 모듈 안에서 `getIt`을 읽는다.

```dart
// injection.dart: nullable 인자로 주입 지점을 노출한다. null이면 운영 그대로.
@InjectableInit()
void configureDependencies({http.Client? httpClient, QueryExecutor? dbExecutor}) {
  if (httpClient != null) getIt.registerSingleton<http.Client>(httpClient);
  if (dbExecutor != null) getIt.registerSingleton<QueryExecutor>(dbExecutor);
  getIt.init();
}

// app_module.dart
@module
abstract class AppModule {
  @lazySingleton
  GraphQLClient get client => GraphQLClient(
        link: HttpLink(endpoint,
            httpClient: getIt.isRegistered<http.Client>() ? getIt<http.Client>() : null),
        cache: GraphQLCache(),
      );
}
```
- 미리 등록하는 타입은 `init()`이 등록하지 **않는** 타입(`http.Client`, `HttpClientAdapter`, `QueryExecutor`)이어야 한다. `init()`은 그런 등록을 건드리지 않는다. `init()`이 등록하는 타입(`GraphQLClient`, `Dio`)을 미리 등록하면 already registered로 죽는다.
- 모듈이 `injection.dart`를 import하고 `injection.dart`가 생성 파일을 import하는 순환은 Dart에서 문제없다.
- `configureDependencies`의 시그니처만 바꾸면 재생성은 필요 없다. 모듈 getter나 `@injectable` 클래스의 생성자 인자를 바꿨으면 `dart run build_runner build -d`로 다시 생성한다.
- 키트: `await getIt.reset(); configureDependencies(httpClient: backend.httpClient);`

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

### Repository/Service를 주입받는 경우 (Firebase 등 HTTP가 없는 앱)

`bootstrap`이 Repository들을 nullable 인자로 받는다. 인자가 있으면 SDK 초기화를 건너뛰고 `Provider<T>.value`로 그대로 넣는다.

```dart
Future<Widget> bootstrap({AuthRepository? authRepository, PostRepository? postRepository}) async {
  if (authRepository == null || postRepository == null) {
    await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  }
  final auth = authRepository ?? FirebaseAuthRepository(FirebaseAuth.instance);
  final posts = postRepository ?? FirestorePostRepository(FirebaseFirestore.instance);
  return MultiProvider(
    providers: [
      Provider<AuthRepository>.value(value: auth),
      Provider<PostRepository>.value(value: posts),
    ],
    child: const BoardApp(),
  );
}
// main.dart: runApp(await bootstrap());
// 키트:      await pumpWidgetAndSettle(await bootstrap(authRepository: auth, postRepository: posts));
```
테스트에서도 `bootstrap` 안에 실제 I/O(Hive 박스 열기 등)가 남으면 키트에서 `await tester.runAsync(() => bootstrap(...))`로 감싼다.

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
