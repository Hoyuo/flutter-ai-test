import 'dart:convert';

import 'package:http/http.dart' as http;

import 'fake_backend.dart';

/// `package:http`의 Client를 Fake로 바꾼다. 앱이 http.Client를 주입받는 곳에 넣는다.
///
///   final client = backend.httpClient;
///
/// 앱이 `http.get(...)` 같은 최상위 함수를 직접 부르면 주입할 곳이 없다.
/// 그때는 테스트 본문을 `http.runWithClient(body, () => backend.httpClient)`로 감싼다.
extension FakeBackendHttp on FakeBackend {
  http.Client get httpClient => _FakeHttpClient(this);
}

class _FakeHttpClient extends http.BaseClient {
  _FakeHttpClient(this.backend);
  final FakeBackend backend;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final bytes = await request.finalize().toBytes();
    final text = utf8.decode(bytes);
    final contentType = request.headers['content-type'] ?? '';
    Object? body = text.isEmpty ? null : text;
    if (text.isNotEmpty && contentType.contains('json')) {
      body = jsonDecode(text);
    } else if (request is http.Request &&
        contentType.contains('x-www-form-urlencoded')) {
      body = Uri.splitQueryString(text);
    }

    final res = await backend.handle(
      RecordedRequest(
        method: request.method.toUpperCase(),
        path: request.url.path,
        query: request.url.queryParameters,
        headers: Map.of(request.headers),
        body: body,
      ),
    );
    final out = utf8.encode(res.body == null ? '' : jsonEncode(res.body));
    return http.StreamedResponse(
      Stream.value(out),
      res.status,
      contentLength: out.length,
      request: request,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );
  }
}
