import 'package:attendance_app/core/auth_session.dart';
import 'package:attendance_app/di.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:patrol_finders/patrol_finders.dart';

import '../test_support/test_kit.dart';

void main() {
  late FakeClock clock;
  setUp(() => clock = FakeClock(t9am));

  FakeBackend backendWith(FakeAuthApi auth, [FakeAttendanceApi? attendance]) =>
      FakeBackend([auth, attendance ?? FakeAttendanceApi(clock: clock)]);

  Finder enabledLogin(PatrolTester $) =>
      $(K.loginButton).which<FilledButton>((b) => b.onPressed != null);
  Finder disabledLogin(PatrolTester $) =>
      $(K.loginButton).which<FilledButton>((b) => b.onPressed == null);

  String fieldText(PatrolTester $, Key key) =>
      $.tester.widget<TextField>(find.byKey(key)).controller!.text;

  Future<void> login(PatrolTester $, FakeAccount account) async {
    await $(K.loginEmailField).enterText(account.email);
    await $(K.loginPasswordField).enterText(account.password);
    await $(K.loginButton).tap();
  }

  bool hasAuthorization(RecordedRequest r) =>
      r.headers.keys.any((k) => k.toLowerCase() == 'authorization');

  patrolWidgetTest(
    "[B1] 로그인하지 않은 상태로 앱을 열면 로그인 화면이 보이고 이메일 입력란과 비밀번호 입력란과 '로그인' 버튼이 있다",
    ($) async {
      // Arrange
      final backend = backendWith(FakeAuthApi());

      // Act
      await $.pumpApp(backend: backend, signedIn: false);

      // Assert
      expect($(K.loginEmailField), findsOneWidget);
      expect($(K.loginPasswordField), findsOneWidget);
      expect($(K.loginButton).$('로그인'), findsOneWidget);
      expect($(K.attendanceStatusText), findsNothing);
    },
  );

  patrolWidgetTest("[B2] 로그인 화면이 처음 열리면 입력란이 모두 비어 있고 '로그인' 버튼이 비활성화되어 있다", (
    $,
  ) async {
    // Arrange
    final backend = backendWith(FakeAuthApi());

    // Act
    await $.pumpApp(backend: backend, signedIn: false);

    // Assert
    expect(fieldText($, K.loginEmailField), '');
    expect(fieldText($, K.loginPasswordField), '');
    expect(disabledLogin($), findsOneWidget);
  });

  patrolWidgetTest("[B3] 이메일만 입력하고 비밀번호가 비어 있으면 '로그인' 버튼이 비활성화된다", ($) async {
    // Arrange
    await $.pumpApp(backend: backendWith(FakeAuthApi()), signedIn: false);

    // Act
    await $(K.loginEmailField).enterText(userA.email);

    // Assert
    expect(disabledLogin($), findsOneWidget);
  });

  patrolWidgetTest("[B4] 비밀번호만 입력하고 이메일이 비어 있으면 '로그인' 버튼이 비활성화된다", ($) async {
    // Arrange
    await $.pumpApp(backend: backendWith(FakeAuthApi()), signedIn: false);

    // Act
    await $(K.loginPasswordField).enterText(userA.password);

    // Assert
    expect(disabledLogin($), findsOneWidget);
  });

  patrolWidgetTest("[B5] 이메일에 공백만 입력하고 비밀번호를 입력해도 '로그인' 버튼이 비활성화된다", ($) async {
    // Arrange
    await $.pumpApp(backend: backendWith(FakeAuthApi()), signedIn: false);

    // Act
    await $(K.loginEmailField).enterText('   ');
    await $(K.loginPasswordField).enterText(userA.password);

    // Assert
    expect(disabledLogin($), findsOneWidget);
  });

  patrolWidgetTest("[B6] 이메일과 비밀번호를 둘 다 입력하면 '로그인' 버튼이 활성화된다", ($) async {
    // Arrange
    await $.pumpApp(backend: backendWith(FakeAuthApi()), signedIn: false);

    // Act
    await $(K.loginEmailField).enterText(userA.email);
    await $(K.loginPasswordField).enterText(userA.password);

    // Assert
    expect(enabledLogin($), findsOneWidget);
  });

  patrolWidgetTest('[B7] 비밀번호 입력란은 입력한 글자를 가려서 보여주고 평문이 화면에 나타나지 않는다', (
    $,
  ) async {
    // Arrange
    await $.pumpApp(backend: backendWith(FakeAuthApi()), signedIn: false);

    // Act
    await $(K.loginPasswordField).enterText(userA.password);
    // 모바일은 마지막 글자를 잠깐 보여준다. 그 시간이 지난 뒤의 화면을 본다.
    await $.pump(const Duration(seconds: 3));

    // Assert: 실제로 그려지는 글자를 본다.
    final painted = $.tester.allRenderObjects
        .whereType<RenderEditable>()
        .map((r) => r.text!.toPlainText())
        .toList();
    expect(painted, contains('•' * userA.password.length));
    expect(painted.where((t) => t.contains(userA.password)), isEmpty);
    expect(fieldText($, K.loginPasswordField), userA.password);
  });

  patrolWidgetTest(
    '[B8] 앞뒤에 공백이 있는 이메일로 로그인하면 POST /auth/login 요청 바디의 email은 공백을 뺀 값이고 password는 입력한 그대로다',
    ($) async {
      // Arrange
      const account = FakeAccount('user@example.com', ' pass 1234 ', 'token');
      final backend = backendWith(FakeAuthApi(accounts: const [account]));
      await $.pumpApp(backend: backend, signedIn: false);

      // Act
      await $(K.loginEmailField).enterText('  user@example.com  ');
      await $(K.loginPasswordField).enterText(' pass 1234 ');
      await $(K.loginButton).tap();

      // Assert
      expect(backend.last('POST /auth/login').body, {
        'email': 'user@example.com',
        'password': ' pass 1234 ',
      });
    },
  );

  patrolWidgetTest("[B9] '로그인'을 누르면 POST /auth/login이 정확히 1번 호출된다", ($) async {
    // Arrange
    final backend = backendWith(FakeAuthApi());
    await $.pumpApp(backend: backend, signedIn: false);
    expect(backend.calls('POST /auth/login'), 0);

    // Act
    await login($, userA);

    // Assert
    expect(backend.calls('POST /auth/login'), 1);
  });

  patrolWidgetTest(
    "[B10] 로그인 응답을 기다리는 동안 '로그인' 버튼이 비활성화되고 그 상태에서 다시 눌러도 로그인 요청이 추가로 가지 않는다",
    ($) async {
      // Arrange
      const delay = Duration(seconds: 2);
      final backend = backendWith(FakeAuthApi.slow(delay: delay));
      await $.pumpApp(backend: backend, signedIn: false);
      await $(K.loginEmailField).enterText(userA.email);
      await $(K.loginPasswordField).enterText(userA.password);

      // Act: 응답이 오기 전에 한 번 더 누른다.
      // 요청이 Fake 서버에 닿을 만큼만 시간을 흘린다 (응답 지연 2초보다 짧게).
      const untilRequestArrives = Duration(milliseconds: 500);
      await $.tester.tap(find.byKey(K.loginButton));
      await $.pump(untilRequestArrives);
      final disabledWhileWaiting = disabledLogin($).evaluate().length;
      await $.tester.tap(find.byKey(K.loginButton), warnIfMissed: false);
      await $.pump(untilRequestArrives);

      // Assert
      expect(disabledWhileWaiting, 1);
      expect($(K.loginButton), findsOneWidget); // 아직 로그인 화면
      expect(backend.calls('POST /auth/login'), 1);

      await $.pump(delay); // 응답 도착
      await $.pumpAndSettle();
      expect(backend.calls('POST /auth/login'), 1);
      expect($(K.attendanceStatusText), findsOneWidget);
    },
  );

  patrolWidgetTest('[B11] 로그인 요청에는 Authorization 헤더가 붙지 않는다', ($) async {
    // Arrange
    final backend = backendWith(FakeAuthApi());
    await $.pumpApp(backend: backend, signedIn: false);

    // Act
    await login($, userA);

    // Assert
    expect(hasAuthorization(backend.last('POST /auth/login')), isFalse);
  });

  patrolWidgetTest('[B12] 로그인에 성공하면 로그인 화면이 사라지고 출퇴근 화면이 보인다', ($) async {
    // Arrange
    final backend = backendWith(FakeAuthApi());
    await $.pumpApp(backend: backend, signedIn: false);

    // Act
    await login($, userA);

    // Assert
    expect($(K.loginButton), findsNothing);
    expect($(K.loginEmailField), findsNothing);
    expect($(K.attendanceStatusText).text, '출근 전');
    expect($(K.clockInButton), findsOneWidget);
  });

  patrolWidgetTest(
    '[B13] 로그인에 성공한 뒤 출퇴근 화면이 보내는 요청에는 Authorization 헤더로 Bearer 뒤에 서버가 발급한 accessToken이 붙고 dev-token은 쓰이지 않는다',
    ($) async {
      // Arrange
      final backend = backendWith(FakeAuthApi());
      await $.pumpApp(backend: backend, signedIn: false);

      // Act
      await login($, userA);
      await $(K.clockInButton).tap();

      // Assert
      final attendance = backend.requests
          .where((r) => r.path.startsWith('/attendance/'))
          .toList();
      expect(attendance.map((r) => r.route), contains('GET /attendance/today'));
      expect(
        attendance.map((r) => r.route),
        contains('POST /attendance/clock-in'),
      );
      expect(attendance.map((r) => r.headers['Authorization']).toSet(), {
        'Bearer ${userA.accessToken}',
      });
    },
  );

  patrolWidgetTest(
    "[B14] 로그인이 401로 실패하면 '이메일 또는 비밀번호가 올바르지 않아요'가 보이고 로그인 화면에 머무르며 입력한 이메일과 비밀번호가 그대로 남고 '로그인' 버튼이 다시 활성화된다",
    ($) async {
      // Arrange
      final backend = backendWith(FakeAuthApi());
      await $.pumpApp(backend: backend, signedIn: false);

      // Act
      await $(K.loginEmailField).enterText(userA.email);
      await $(K.loginPasswordField).enterText('wrong-password');
      await $(K.loginButton).tap();

      // Assert
      expect($(K.loginErrorText).text, '이메일 또는 비밀번호가 올바르지 않아요');
      expect($(K.attendanceStatusText), findsNothing);
      expect(fieldText($, K.loginEmailField), userA.email);
      expect(fieldText($, K.loginPasswordField), 'wrong-password');
      expect(enabledLogin($), findsOneWidget);
      expect(
        backend.requests.where((r) => r.path.startsWith('/attendance/')),
        isEmpty,
      );
    },
  );

  patrolWidgetTest(
    "[B15] 로그인이 500으로 실패하면 '로그인에 실패했어요'가 보이고 로그인 화면에 머무르며 입력한 이메일과 비밀번호가 그대로 남고 '로그인' 버튼이 다시 활성화된다",
    ($) async {
      // Arrange
      final backend = backendWith(FakeAuthApi.serverError());
      await $.pumpApp(backend: backend, signedIn: false);

      // Act
      await login($, userA);

      // Assert
      expect($(K.loginErrorText).text, '로그인에 실패했어요');
      expect($(K.attendanceStatusText), findsNothing);
      expect(fieldText($, K.loginEmailField), userA.email);
      expect(fieldText($, K.loginPasswordField), userA.password);
      expect(enabledLogin($), findsOneWidget);
    },
  );

  patrolWidgetTest(
    "[B16] 로그인이 실패한 뒤 같은 입력으로 다시 '로그인'을 눌러 성공하면 출퇴근 화면으로 이동하고 로그인 요청은 총 2번 호출된다",
    ($) async {
      // Arrange: 첫 요청은 500, 그 뒤 서버가 복구된다.
      final auth = FakeAuthApi.serverError();
      final backend = backendWith(auth);
      await $.pumpApp(backend: backend, signedIn: false);
      await login($, userA);
      expect($(K.loginErrorText), findsOneWidget);
      auth.failLogin = false;

      // Act
      await $(K.loginButton).tap();

      // Assert
      expect($(K.attendanceStatusText), findsOneWidget);
      expect($(K.loginButton), findsNothing);
      expect(backend.calls('POST /auth/login'), 2);
    },
  );

  patrolWidgetTest(
    "[B17] 출퇴근 화면 상단에 '로그아웃' 버튼이 있고 누르면 서버 호출 없이 로그인 화면으로 돌아가며 이메일 입력란과 비밀번호 입력란이 비어 있다",
    ($) async {
      // Arrange
      final backend = backendWith(FakeAuthApi());
      await $.pumpApp(backend: backend, signedIn: false);
      await login($, userA);
      expect(
        find.descendant(
          of: find.byType(AppBar),
          matching: $(K.logoutButton).$('로그아웃'),
        ),
        findsOneWidget,
      );
      final requestsBefore = backend.requests.length;

      // Act
      await $(K.logoutButton).tap();

      // Assert
      expect(backend.requests.length, requestsBefore);
      expect($(K.attendanceStatusText), findsNothing);
      expect($(K.loginButton), findsOneWidget);
      expect(fieldText($, K.loginEmailField), '');
      expect(fieldText($, K.loginPasswordField), '');
    },
  );

  patrolWidgetTest(
    '[B18] 로그아웃 후 다른 계정으로 다시 로그인하면 이후 요청의 Authorization 헤더에는 새 계정의 accessToken이 붙고 이전 토큰은 쓰이지 않는다',
    ($) async {
      // Arrange
      final backend = backendWith(FakeAuthApi(accounts: const [userA, userB]));
      await $.pumpApp(backend: backend, signedIn: false);
      await login($, userA);
      await $(K.logoutButton).tap();
      final requestsBefore = backend.requests.length;

      // Act
      await login($, userB);
      await $(K.clockInButton).tap();

      // Assert
      final after = backend.requests
          .skip(requestsBefore)
          .where((r) => r.path.startsWith('/attendance/'))
          .toList();
      expect(after, isNotEmpty);
      expect(after.map((r) => r.headers['Authorization']).toSet(), {
        'Bearer ${userB.accessToken}',
      });
    },
  );

  patrolWidgetTest(
    '[B19] 로그인한 상태에서 출퇴근 API가 401 TOKEN_EXPIRED를 응답하면 로그인 화면으로 돌아가고 출퇴근 화면은 더 이상 보이지 않는다',
    ($) async {
      // Arrange: 출퇴근 화면까지 정상으로 들어온 뒤 토큰이 만료된다.
      final attendance = FakeAttendanceApi(clock: clock);
      final backend = backendWith(FakeAuthApi(), attendance);
      await $.pumpApp(backend: backend, signedIn: false);
      await login($, userA);
      expect($(K.attendanceStatusText).text, '출근 전');
      attendance.tokenExpired = true;

      // Act
      await $(K.clockInButton).tap();

      // Assert
      expect($(K.loginButton), findsOneWidget);
      expect($(K.attendanceStatusText), findsNothing);
      expect($(K.clockInButton), findsNothing);
      expect(attendance.status, 'BEFORE_WORK');
    },
  );

  patrolWidgetTest(
    '[B21] 로그인한 상태로 앱을 열었는데 첫 출퇴근 조회가 401 TOKEN_EXPIRED면 로그인 화면이 보이고 토큰이 버려진다',
    ($) async {
      // Arrange
      final backend = backendWith(
        FakeAuthApi(),
        FakeAttendanceApi.tokenExpired(clock: clock),
      );

      // Act
      await $.pumpApp(backend: backend, signedIn: true);

      // Assert
      expect(backend.calls('GET /attendance/today'), 1);
      expect($(K.loginButton), findsOneWidget);
      expect($(K.attendanceStatusText), findsNothing);
      expect(getIt<AuthSession>().token, isNull);
    },
  );

  patrolWidgetTest(
    "[B22] 로그인 응답이 200인데 accessToken이 없으면 '로그인에 실패했어요'가 보이고 '로그인' 버튼이 다시 활성화된다",
    ($) async {
      // Arrange
      final backend = backendWith(FakeAuthApi.missingToken());
      await $.pumpApp(backend: backend, signedIn: false);

      // Act
      await login($, userA);

      // Assert
      expect($(K.loginErrorText).text, '로그인에 실패했어요');
      expect($(K.attendanceStatusText), findsNothing);
      expect(enabledLogin($), findsOneWidget);
    },
  );

  patrolWidgetTest(
    '[B23] 출근 요청이 401 TOKEN_EXPIRED로 실패해 로그인 화면으로 돌아간 뒤에는 출퇴근 API를 다시 호출하지 않고 Authorization 없는 출퇴근 요청이 한 건도 없다',
    ($) async {
      // Arrange
      final attendance = FakeAttendanceApi(clock: clock);
      final backend = backendWith(FakeAuthApi(), attendance);
      await $.pumpApp(backend: backend, signedIn: false);
      await login($, userA);
      attendance.tokenExpired = true;
      final todayCallsBefore = backend.calls('GET /attendance/today');

      // Act
      await $(K.clockInButton).tap();

      // Assert
      expect($(K.loginButton), findsOneWidget);
      expect(getIt<AuthSession>().token, isNull);
      expect(backend.calls('POST /attendance/clock-in'), 1);
      expect(backend.calls('GET /attendance/today'), todayCallsBefore);
      expect(
        backend.requests
            .where((r) => r.path.startsWith('/attendance/'))
            .where((r) => !hasAuthorization(r)),
        isEmpty,
      );
    },
  );
}
