import 'fake_backend.dart';

/// 로그인 도메인 Fake 서버.
class FakeAuthApi implements FakeApi {
  /// case1: 올바른 계정 a@b.com / pw1234
  FakeAuthApi();

  /// case2: 어떤 계정이든 서버 오류
  FakeAuthApi.serverError() : failLogin = true;

  static const email = 'a@b.com';
  static const password = 'pw1234';
  static const token = 'tok-1';

  bool failLogin = false;

  @override
  Map<String, FakeHandler> get routes => {
    'POST /auth/login': (req) {
      if (failLogin) return const FakeResponse(500, {'code': 'INTERNAL_ERROR'});
      final body = req.body as Map;
      if (body['email'] == email && body['password'] == password) {
        return const FakeResponse.ok({'accessToken': token});
      }
      return const FakeResponse(401, {'code': 'INVALID_CREDENTIALS'});
    },
  };
}
