# HTTP 클라이언트별 Fake 지점

공통: `FakeBackend`(코어)는 전송 계층을 모른다. 클라이언트별 어댑터가 요청을 `RecordedRequest`로 바꿔 `backend.handle()`에 넘긴다.
어댑터를 끼우는 곳은 **클라이언트 인스턴스를 만드는 곳**이다. 인스턴스가 여러 개면 전부 같은 `FakeBackend`에 연결한다.

## Dio

`templates/transports/fake_dio.dart` 사용.

```dart
final dio = Dio(BaseOptions(...));          // 기존 코드 그대로
if (httpAdapter != null) dio.httpClientAdapter = httpAdapter;   // 추가
// 기존 인터셉터는 그대로 둔다. 테스트에서도 실행돼야 한다.
```
테스트: `httpAdapter: backend.dioAdapter`

- `dio.httpClientAdapter`를 다른 곳에서 덮어쓰는 코드(인증서 고정, 프록시 설정)가 있으면 테스트에서는 건너뛰게 한다.
- 인터셉터가 **별도 Dio**로 토큰 갱신을 호출하면 그 Dio에도 같은 어댑터를 준다.

## Retrofit (Dio 기반)

Dio와 같다. 생성된 `RestClient(dio)`에 넘기는 Dio에 어댑터를 끼운다. 생성 코드는 건드리지 않는다.
경로 변수(`@Path`)가 많으므로 Fake 라우트는 `'GET /todos/:id'` 패턴을 쓴다.

## Chopper

`ChopperClient(client: <http.Client>)`가 `package:http`의 Client를 받는다. `fake_http.dart`의 `backend.httpClient`를 넘긴다.

## package:http

`templates/transports/fake_http.dart` 사용.

- 앱이 `http.Client`를 **주입받는** 구조면: 그 Client를 만드는 곳에서 테스트일 때 `backend.httpClient`를 넣는다.
- 앱이 `http.get(...)` 같은 **최상위 함수**를 직접 부르면 주입할 곳이 없다. 둘 중 하나를 고른다.
  1. (권장) 앱에 `http.Client`를 하나 만들어 주입하도록 고친다. 변경이 기계적이고 운영 동작이 같다.
  2. 앱을 고칠 수 없으면 `http.runWithClient(() => ..., () => backend.httpClient)`로 감싼다. Zone에 묶이므로 `pumpApp`만이 아니라 **테스트 본문 전체**를 감싸야 한다. 키트에 감싸는 헬퍼를 만든다.

## GraphQL

`graphql`/`ferry`는 HTTP 링크가 `http.Client` 또는 Dio를 받는다. 해당 어댑터를 끼운다.

```dart
HttpLink(endpoint, httpClient: httpClient)   // httpClient가 null이면 운영 기본값
```
- `package:http`가 pubspec에 직접 없고 transitive면 `flutter pub add http`로 직접 의존성에 올린다(import lint).

엔드포인트가 `POST /graphql` 하나다. 코어의 `graphqlOperations`로 operation 이름별로 나눈다.
`graphql` 패키지는 `operationName`을 body에 안 넣을 때가 많다. 헬퍼가 `query` 문서의 `query Foo`/`mutation Foo`에서 이름을 읽는다.
모르는 operation은 `undefinedCalls`에 남는다.

```dart
@override
Map<String, FakeHandler> get routes => {
  'POST /graphql': graphqlOperations({'Expenses': _list, 'CreateExpense': _create}),
};
// Assert: backend.calls('POST /graphql CreateExpense'), backend.last('POST /graphql CreateExpense').body
```

응답의 `data` 루트와 **모든 객체**에 `__typename`을 넣는다. 캐시(`GraphQLCache`)가 켜져 있으면 없을 때 `PartialDataException`이 난다.

```dart
FakeResponse.ok({'data': {'__typename': 'Query', 'expenses': [{'__typename': 'Expense', 'id': 'e-1', ...}]}})
```
구독(WebSocket)은 이 방식으로 안 된다: `non-http.md`.

## 새 전송 어댑터 (위에 없는 클라이언트)

어댑터가 할 일은 세 가지다. `fake_http.dart`(50줄)를 본보기로 삼는다.

1. 클라이언트의 요청 객체에서 method(대문자), path, query, headers, body를 꺼낸다. JSON 바디는 디코딩해서 Map/List로 넘긴다.
2. `await backend.handle(RecordedRequest(...))`
3. `FakeResponse`의 status와 `jsonEncode(body)`를 클라이언트의 응답 객체로 만든다. 한글이 깨지지 않게 UTF-8과 `content-type: application/json; charset=utf-8`을 쓴다.

작성 후 어댑터 단독 테스트를 하나 만든다: 한글이 든 JSON POST → 기록된 body가 Map인지, 응답 한글이 그대로인지, 정의되지 않은 라우트가 `undefinedCalls`에 남는지.

## 이 방식으로 안 되는 것

- 네이티브 SDK나 WebView가 직접 보내는 HTTP. Dart의 클라이언트를 거치지 않는다.
- `dart:io`의 `HttpClient`를 직접 쓰는 코드(`Image.network` 포함). `HttpOverrides`로 막을 수는 있지만 응답 모델링이 번거롭다. 이미지는 위젯 테스트에서 400을 받고 errorBuilder로 떨어지는 것이 기본 동작이다. 화면 검증에 이미지가 필요하면 보고에 적는다.
