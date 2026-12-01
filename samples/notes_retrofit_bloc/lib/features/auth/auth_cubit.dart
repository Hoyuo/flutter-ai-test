import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../core/api_client.dart';
import '../../core/auth_interceptor.dart';
import '../../core/models.dart';

enum AuthStatus { loggedOut, loggingIn, loggedIn }

class AuthState {
  const AuthState(this.status, {this.error});
  final AuthStatus status;
  final String? error;
}

class AuthCubit extends Cubit<AuthState> {
  AuthCubit({
    required this.api,
    required this.storage,
    required Stream<void> unauthorized,
    required bool hasToken,
  }) : super(AuthState(hasToken ? AuthStatus.loggedIn : AuthStatus.loggedOut)) {
    _sub = unauthorized.listen(
      (_) => emit(const AuthState(AuthStatus.loggedOut)),
    );
  }

  final ApiClient api;
  final FlutterSecureStorage storage;
  late final StreamSubscription<void> _sub;

  Future<void> login(String email, String password) async {
    emit(const AuthState(AuthStatus.loggingIn));
    try {
      final res = await api.login(
        LoginRequest(email: email, password: password),
      );
      await storage.write(key: tokenKey, value: res.accessToken);
      emit(const AuthState(AuthStatus.loggedIn));
    } on DioException catch (e) {
      emit(
        AuthState(
          AuthStatus.loggedOut,
          error: e.response?.statusCode == 401
              ? '이메일 또는 비밀번호가 올바르지 않아요'
              : '로그인에 실패했어요',
        ),
      );
    }
  }

  Future<void> logout() async {
    await storage.delete(key: tokenKey);
    emit(const AuthState(AuthStatus.loggedOut));
  }

  @override
  Future<void> close() {
    _sub.cancel();
    return super.close();
  }
}
