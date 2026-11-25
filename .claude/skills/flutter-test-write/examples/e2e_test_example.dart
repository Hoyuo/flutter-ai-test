import 'package:flutter_test/flutter_test.dart';
import 'package:patrol/patrol.dart';

import '../test_support/test_kit.dart';

void main() {
  patrolTest('E2E 출근하면 근무 중이 되고 홈에 다녀와도 유지된다', ($) async {
    // Arrange
    final api = FakeAttendanceApi(clock: FakeClock(t9am));
    final backend = FakeBackend([api]);
    await $.pumpApp(backend: backend);
    expect($(K.attendanceStatusText).text, '출근 전');

    // Act
    await $(K.clockInButton).tap();
    await $.platform.mobile.pressHome(); // 네이티브 조작
    await $.platform.mobile.openApp();

    // Assert
    await $(K.attendanceStatusText).waitUntilVisible();
    expect($(K.attendanceStatusText).text, '근무 중');
    expect(backend.calls('POST /attendance/clock-in'), 1);
  });
}
