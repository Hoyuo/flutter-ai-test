import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';

import 'fake_backend.dart';

/// Dio(및 Dio 위에서 도는 Retrofit)의 네트워크 계층만 Fake로 바꾼다.
/// 인터셉터, 직렬화, Repository는 실제 코드가 그대로 실행된다.
///
///   dio.httpClientAdapter = backend.dioAdapter;
extension FakeBackendDio on FakeBackend {
  HttpClientAdapter get dioAdapter => _FakeDioAdapter(this);
}

class _FakeDioAdapter implements HttpClientAdapter {
  _FakeDioAdapter(this.backend);
  final FakeBackend backend;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final res = await backend.handle(
      RecordedRequest(
        method: options.method.toUpperCase(),
        path: options.uri.path,
        query: options.uri.queryParameters,
        headers: Map.of(options.headers),
        body: options.data,
      ),
    );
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
