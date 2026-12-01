import 'dart:async';

/// Fake 백엔드에 들어온 요청 한 건. 어떤 HTTP 클라이언트를 쓰든 같은 모양이다.
class RecordedRequest {
  RecordedRequest({
    required this.method,
    required this.path,
    required this.query,
    required this.headers,
    required this.body,
  });

  final String method; // 대문자
  final String path;
  final Map<String, String> query;
  final Map<String, dynamic> headers;

  /// JSON 요청이면 디코딩된 Map/List, 아니면 클라이언트가 넘긴 값 그대로.
  final Object? body;

  /// 라우트의 `:id` 같은 경로 변수. 매칭된 뒤 채워진다.
  Map<String, String> params = const {};

  /// 매칭된 라우트 패턴. 예: 'DELETE /todos/:id'. 매칭 전에는 실제 경로.
  late String route = '$method $path';

  /// 헤더를 대소문자 구분 없이 찾는다.
  String? header(String name) {
    for (final e in headers.entries) {
      if (e.key.toLowerCase() == name.toLowerCase()) return '${e.value}';
    }
    return null;
  }
}

/// Fake 핸들러가 돌려주는 응답.
class FakeResponse {
  const FakeResponse(this.status, [this.body, this.delay = Duration.zero]);
  const FakeResponse.ok([Object? body]) : this(200, body);
  final int status;
  final Object? body; // JSON으로 인코딩된다. null이면 빈 바디
  final Duration delay;
}

typedef FakeHandler = FakeResponse Function(RecordedRequest req);

/// 도메인별 Fake API가 구현한다. 상태는 클래스 필드로 들고, 라우트를 등록한다.
abstract class FakeApi {
  /// key: 'GET /path' 또는 경로 변수를 쓴 'DELETE /todos/:id'
  Map<String, FakeHandler> get routes;
}

/// 정의되지 않은 API가 호출됐을 때 던진다.
/// 핸들러 안에서 던져도 된다(예: 모르는 GraphQL operation). 던지면 undefinedCalls에 남는다.
class UndefinedFakeRoute extends StateError {
  UndefinedFakeRoute(this.route) : super('Fake 백엔드에 정의되지 않은 API: $route');
  final String route;
}

/// 전송 계층과 무관한 Fake 서버. 위젯 테스트와 Patrol E2E가 앱 프로세스 안에서 공유한다.
/// 앱의 HTTP 클라이언트에는 transports/ 의 어댑터로 연결한다.
class FakeBackend {
  FakeBackend(List<FakeApi> apis) {
    for (final api in apis) {
      for (final MapEntry(:key, :value) in api.routes.entries) {
        if (_routes.containsKey(key)) throw StateError('중복 라우트: $key');
        _routes[key] = value;
      }
    }
  }

  final _routes = <String, FakeHandler>{};
  final requests = <RecordedRequest>[];

  /// 정의되지 않은 API 호출 목록. 앱이 예외를 삼켜도 테스트가 알 수 있게 남긴다.
  /// test_kit의 pumpApp이 테스트가 끝날 때 비어 있는지 확인한다.
  final undefinedCalls = <String>[];

  /// 호출 횟수. 패턴('DELETE /todos/:id')과 실제 경로('DELETE /todos/3') 둘 다 받는다.
  int calls(String route) => requests.where((r) => _is(r, route)).length;

  RecordedRequest last(String route) =>
      requests.lastWhere((r) => _is(r, route));

  bool _is(RecordedRequest r, String route) =>
      r.route == route || '${r.method} ${r.path}' == route;

  /// 전송 어댑터가 부른다.
  Future<FakeResponse> handle(RecordedRequest req) async {
    requests.add(req);
    final handler = _match(req);
    if (handler == null) {
      undefinedCalls.add(req.route);
      throw UndefinedFakeRoute(req.route);
    }
    final FakeResponse res;
    try {
      res = handler(req);
    } on UndefinedFakeRoute catch (e) {
      undefinedCalls.add(e.route);
      rethrow;
    }
    if (res.delay > Duration.zero) await Future<void>.delayed(res.delay);
    return res;
  }

  FakeHandler? _match(RecordedRequest req) {
    final exact = _routes['${req.method} ${req.path}'];
    if (exact != null) return exact;

    final segments = req.path.split('/');
    for (final MapEntry(key: pattern, value: handler) in _routes.entries) {
      final space = pattern.indexOf(' ');
      if (pattern.substring(0, space) != req.method) continue;
      final parts = pattern.substring(space + 1).split('/');
      if (parts.length != segments.length) continue;
      final params = <String, String>{};
      var ok = true;
      for (var i = 0; i < parts.length; i++) {
        if (parts[i].startsWith(':')) {
          params[parts[i].substring(1)] = Uri.decodeComponent(segments[i]);
        } else if (parts[i] != segments[i]) {
          ok = false;
          break;
        }
      }
      if (ok) {
        req
          ..params = params
          ..route = pattern;
        return handler;
      }
    }
    return null;
  }
}

/// GraphQL 요청 body에서 operation 이름을 구한다.
/// `operationName` 필드가 있으면 그것, 없으면 query 문서의 `query Foo` / `mutation Foo` 에서 읽는다.
String? graphqlOperationName(Object? body) {
  if (body is! Map) return null;
  final explicit = body['operationName'];
  if (explicit is String && explicit.isNotEmpty) return explicit;
  return RegExp(r'\b(?:query|mutation|subscription)\s+(\w+)')
      .firstMatch('${body['query']}')
      ?.group(1);
}

/// GraphQL 엔드포인트 하나를 operation 이름별 핸들러로 나눈다. 모르는 operation은 undefinedCalls에 남는다.
/// 매칭되면 route가 'POST /graphql Expenses' 가 되어 `backend.calls('POST /graphql Expenses')` 로 셀 수 있다.
///
/// ```dart
/// Map<String, FakeHandler> get routes => {
///   'POST /graphql': graphqlOperations({'Expenses': _list, 'CreateExpense': _create}),
/// };
/// ```
FakeHandler graphqlOperations(Map<String, FakeHandler> operations) => (req) {
      final name = graphqlOperationName(req.body);
      final handler = operations[name];
      if (handler == null) throw UndefinedFakeRoute('${req.route} $name');
      req.route = '${req.route} $name';
      return handler(req);
    };

/// 테스트용 고정 시계.
class FakeClock {
  FakeClock(this._now);
  DateTime _now;
  DateTime now() => _now;
  void advance(Duration d) => _now = _now.add(d);
}
