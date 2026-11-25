import 'package:dio/dio.dart';

/// 실제 앱 인터셉터. Fake 백엔드를 써도 이 코드는 그대로 실행된다.
class AuthInterceptor extends Interceptor {
  AuthInterceptor(this.tokenProvider);
  final String Function() tokenProvider;

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    options.headers['Authorization'] = 'Bearer ${tokenProvider()}';
    handler.next(options);
  }
}
