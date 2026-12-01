import 'package:dio/dio.dart';

class AuthRepository {
  AuthRepository(this._dio);
  final Dio _dio;

  /// 성공하면 accessToken을 돌려준다.
  Future<String> login({
    required String email,
    required String password,
  }) async {
    final res = await _dio.post<Map<String, dynamic>>(
      '/auth/login',
      data: {'email': email, 'password': password},
    );
    return res.data!['accessToken'] as String;
  }
}
