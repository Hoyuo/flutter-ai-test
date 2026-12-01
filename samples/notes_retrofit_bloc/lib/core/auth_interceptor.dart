import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

const tokenKey = 'access_token';

/// 401 응답이 오면 토큰을 지우고 [unauthorized] 로 알린다.
class AuthInterceptor extends Interceptor {
  AuthInterceptor(this.storage);
  final FlutterSecureStorage storage;
  final _unauthorized = StreamController<void>.broadcast();
  Stream<void> get unauthorized => _unauthorized.stream;

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    final token = await storage.read(key: tokenKey);
    if (token != null) options.headers['Authorization'] = 'Bearer $token';
    handler.next(options);
  }

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    // 로그인 요청의 401 은 '비밀번호 오류' 이므로 세션 만료로 보지 않는다.
    if (err.response?.statusCode == 401 &&
        !err.requestOptions.path.startsWith('/auth/')) {
      await storage.delete(key: tokenKey);
      _unauthorized.add(null);
    }
    handler.next(err);
  }
}
