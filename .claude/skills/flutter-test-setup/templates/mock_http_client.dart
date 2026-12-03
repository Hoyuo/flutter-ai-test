// package:http 를 쓰는 앱만. patrol_test/support/ 로 복사한다(그대로 쓴다. TODO 없음).
// Dio 앱의 mockInterceptor() 와 같은 일을 한다:
//   요청마다 티켓 헤더를 붙이고, 앱이 보낸 요청을 mockRequests 에 남기고, 목 파일 없이 받은 응답을 기록한다.
// patrol_test/support/app.dart 에서 import 하고 export 한다(테스트는 app.dart 만 import 한다).
// mockRequests 는 Dio RequestOptions 목록이라, http 요청을 같은 모양으로 바꿔 넣는다.
//   .path, .method, .headers, .data(JSON 본문은 Map/List 로, 그 밖은 문자열), .queryParameters(값은 문자열)
// dio 는 mock_server_flutter 가 함께 가져온다. 앱 pubspec 에 없어도 컴파일된다.
// ignore_for_file: depend_on_referenced_packages
import 'dart:convert';

import 'package:dio/dio.dart' show RequestOptions;
import 'package:http/http.dart' as http;
import 'package:mock_server_flutter/mock_server_flutter.dart';

class MockHttpClient extends http.BaseClient {
  MockHttpClient([http.Client? inner]) : _inner = inner ?? http.Client();

  final http.Client _inner;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    request.headers.addAll(mock.headers);
    mockRequests.add(_options(request));
    final response = await _inner.send(request);
    mock.recordResponse(
      method: request.method,
      path: request.url.path,
      status: response.statusCode,
      mockFile: response.headers['x-mock-file'],
      scenario: response.headers['x-mock-scenario'],
    );
    return response;
  }

  @override
  void close() => _inner.close();
}

RequestOptions _options(http.BaseRequest r) {
  Object? data;
  if (r is http.Request && r.body.isNotEmpty) {
    try {
      data = jsonDecode(r.body);
    } on FormatException {
      data = r.body; // JSON 이 아니면(폼 등) 문자열 그대로
    }
  }
  return RequestOptions(
    method: r.method,
    baseUrl: '${r.url.scheme}://${r.url.authority}',
    path: r.url.path,
    queryParameters: r.url.queryParameters,
    headers: Map<String, dynamic>.of(r.headers),
    data: data,
  );
}
