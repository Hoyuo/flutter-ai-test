import 'package:flutter_test/flutter_test.dart';
import 'package:patrol/patrol.dart';

import '../test_support/test_kit.dart';

void main() {
  patrolTest('[B10] E2E 출근 후 퇴근하면 퇴근 상태가 되고 홈에 다녀와도 유지된다', ($) async {
    // Arrange
    final clock = FakeClock(t9am);
    final api = FakeAttendanceApi(clock: clock);
    final backend = FakeBackend([api]);
    await $.pumpApp(backend: backend);
    expect($(K.attendanceStatusText).text, '출근 전');

    // Act
    await $(K.clockInButton).tap();
    await $(K.attendanceStatusText).waitUntilVisible();
    expect($(K.attendanceStatusText).text, '근무 중');
    clock.advance(const Duration(hours: 9));
    await $(K.clockOutButton).tap();
    await $.platform.mobile.pressHome(); // 네이티브 조작
    await $.platform.mobile.openApp();

    // Assert
    await $(K.attendanceStatusText).waitUntilVisible();
    expect($(K.attendanceStatusText).text, '퇴근');
    expect(backend.calls('POST /attendance/clock-in'), 1);
    expect(backend.calls('POST /attendance/clock-out'), 1);
    expect(api.status, 'OFF_WORK');
    expect(api.clockOutAt, t9am.add(const Duration(hours: 9)));
  });
}
