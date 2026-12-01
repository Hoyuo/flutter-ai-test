import 'package:flutter_test/flutter_test.dart';
import 'package:patrol/patrol.dart';

import '../test_support/test_kit.dart';

void main() {
  patrolTest(
    '[B20] E2E 로그인 후 출근하고 홈으로 나갔다 돌아와도 로그인이 유지되어 출퇴근 화면에 출근 상태가 그대로 보인다',
    ($) async {
      // Arrange
      final attendance = FakeAttendanceApi(clock: FakeClock(t9am));
      final backend = FakeBackend([FakeAuthApi(), attendance]);
      await $.pumpApp(backend: backend, signedIn: false);
      expect($(K.loginButton), findsOneWidget);

      // Act
      await $(K.loginEmailField).enterText(userA.email);
      await $(K.loginPasswordField).enterText(userA.password);
      await $(K.loginButton).tap();
      await $(K.clockInButton).tap();
      await $.platform.mobile.pressHome(); // 네이티브 조작
      await $.platform.mobile.openApp();

      // Assert
      await $(K.attendanceStatusText).waitUntilVisible();
      expect($(K.attendanceStatusText).text, '근무 중');
      expect($(K.loginButton), findsNothing);
      expect(backend.calls('POST /auth/login'), 1);
      expect(backend.calls('POST /attendance/clock-in'), 1);
      expect(
        backend.last('POST /attendance/clock-in').headers['Authorization'],
        'Bearer ${userA.accessToken}',
      );
      expect(attendance.status, 'WORKING');
    },
  );
}
