import 'fake_backend.dart';

/// Fake 서버가 알고 있는 계정 하나.
class FakeAccount {
  const FakeAccount(this.email, this.password, this.accessToken);
  final String email;
  final String password;
  final String accessToken;
}

const userA = FakeAccount('user@example.com', 'pass1234', 'token-abc');
const userB = FakeAccount('other@example.com', 'qwer5678', 'token-xyz');

/// 로그인 Fake 서버. 이메일과 비밀번호가 [accounts] 중 하나와 맞으면 그 계정의 토큰을 발급한다.
class FakeAuthApi implements FakeApi {
  /// case1: 정상. 계정이 맞으면 200, 틀리면 401 INVALID_CREDENTIALS
  FakeAuthApi({this.accounts = const [userA]});

  /// case2: 로그인 요청이 서버 오류(500)로 실패. 도중에 [failLogin]을 false로 바꾸면 복구된다.
  FakeAuthApi.serverError({this.accounts = const [userA]}) : failLogin = true;

  /// case3: 로그인 응답이 [delay]만큼 늦게 온다
  FakeAuthApi.slow({required this.delay, this.accounts = const [userA]});

  /// case4: 로그인은 200인데 응답 바디에 accessToken이 없다 (서버 응답 형식 오류)
  FakeAuthApi.missingToken({this.accounts = const [userA]}) : omitToken = true;

  final List<FakeAccount> accounts;
  bool failLogin = false;
  bool omitToken = false;
  Duration delay = Duration.zero;

  @override
  Map<String, FakeHandler> get routes => {
    'POST /auth/login': (req) {
      if (failLogin) {
        return FakeResponse(500, const {'code': 'INTERNAL_ERROR'}, delay);
      }
      final body = req.body as Map;
      for (final a in accounts) {
        if (body['email'] == a.email && body['password'] == a.password) {
          return FakeResponse(200, {
            if (!omitToken) 'accessToken': a.accessToken,
          }, delay);
        }
      }
      return FakeResponse(401, const {'code': 'INVALID_CREDENTIALS'}, delay);
    },
  };
}
