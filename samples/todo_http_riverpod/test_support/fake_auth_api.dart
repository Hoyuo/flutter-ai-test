import 'fake_backend.dart';

/// 로그인 Fake 서버.
class FakeAuthApi implements FakeApi {
  /// case1: 올바른 계정은 test@example.com / pw1234
  FakeAuthApi();

  /// case2: 서버 오류
  FakeAuthApi.serverError() : fail = true;

  bool fail = false;
  static const token = 'tok-123';

  @override
  Map<String, FakeHandler> get routes => {
        'POST /auth/login': (req) {
          if (fail) return const FakeResponse(500, {'code': 'INTERNAL_ERROR'});
          final b = req.body as Map;
          if (b['email'] == 'test@example.com' && b['password'] == 'pw1234') {
            return const FakeResponse.ok({'accessToken': token});
          }
          return const FakeResponse(401, {'code': 'UNAUTHORIZED'});
        },
      };
}
