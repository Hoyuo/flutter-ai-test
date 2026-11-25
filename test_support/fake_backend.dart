import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';

/// Fake 백엔드에 들어온 요청 한 건.
class RecordedRequest {
  RecordedRequest(this.method, this.path, this.headers, this.body);
  final String method;
  final String path;
  final Map<String, dynamic> headers;
  final Object? body;

  String get route => '$method $path';
}

/// Fake 핸들러가 돌려주는 응답.
class FakeResponse {
  const FakeResponse(this.status, [this.body, this.delay = Duration.zero]);
  const FakeResponse.ok([Object? body]) : this(200, body);
  final int status;
  final Object? body;
  final Duration delay;
}

typedef FakeHandler = FakeResponse Function(RecordedRequest req);

/// 도메인별 Fake API가 구현한다. 상태는 클래스 필드로 들고, 라우트를 등록한다.
abstract class FakeApi {
  Map<String, FakeHandler> get routes; // key: 'GET /path'
}

/// Dio의 네트워크 계층만 바꿔치기하는 어댑터.
/// 위젯 테스트와 Patrol E2E 모두 앱 프로세스 안에서 이 객체를 공유한다.
class FakeBackend implements HttpClientAdapter {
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

  /// 'POST /attendance/clock-in' 처럼 라우트별 호출 횟수.
  int calls(String route) => requests.where((r) => r.route == route).length;

  RecordedRequest last(String route) =>
      requests.lastWhere((r) => r.route == route);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final req = RecordedRequest(
      options.method.toUpperCase(),
      options.uri.path,
      Map.of(options.headers),
      options.data,
    );
    requests.add(req);

    final handler = _routes[req.route];
    if (handler == null) {
      // 정의되지 않은 API 호출은 조용히 넘어가지 않고 테스트를 실패시킨다.
      throw StateError('Fake 백엔드에 정의되지 않은 API: ${req.route}');
    }
    final res = handler(req);
    if (res.delay > Duration.zero) await Future<void>.delayed(res.delay);

    return ResponseBody.fromString(
      res.body == null ? '' : jsonEncode(res.body),
      res.status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

/// 테스트용 고정 시계.
class FakeClock {
  FakeClock(this._now);
  DateTime _now;
  DateTime now() => _now;
  void advance(Duration d) => _now = _now.add(d);
}
