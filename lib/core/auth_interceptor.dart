import 'package:dio/dio.dart';

import 'auth_session.dart';

/// 실제 앱 인터셉터. Fake 백엔드를 써도 이 코드는 그대로 실행된다.
class AuthInterceptor extends Interceptor {
  AuthInterceptor(this.session);
  final AuthSession session;

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    final token = session.token;
    if (token != null) options.headers['Authorization'] = 'Bearer $token';
    handler.next(options);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    // 지금 세션의 토큰으로 보낸 요청이 401이면 토큰 만료다. 세션을 버리면 로그인 화면으로 돌아간다.
    // 이전 세션의 늦은 응답이 새 세션을 끊지 않도록 토큰을 비교한다.
    final token = session.token;
    if (err.response?.statusCode == 401 &&
        token != null &&
        err.requestOptions.headers['Authorization'] == 'Bearer $token') {
      session.signOut();
    }
    handler.next(err);
  }
}
