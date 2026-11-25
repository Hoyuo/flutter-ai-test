import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:patrol_finders/patrol_finders.dart';

import '../test_support/test_kit.dart';

void main() {
  late FakeClock clock;
  setUp(() => clock = FakeClock(t9am));

  patrolWidgetTest('출근 전 상태에서 출근하면 근무 중으로 바뀐다', ($) async {
    // Arrange
    final api = FakeAttendanceApi(clock: clock);
    final backend = FakeBackend([api]);
    await $.pumpApp(backend: backend);
    expect($(K.attendanceStatusText).text, '출근 전');

    // Act
    await $(K.clockInButton).tap();

    // Assert
    expect($(K.attendanceStatusText).text, '근무 중');
    expect(backend.calls('POST /attendance/clock-in'), 1);
    expect(api.status, 'WORKING');
    expect(api.clockInAt, t9am);
    expect(
      backend.last('POST /attendance/clock-in').headers['Authorization'],
      'Bearer dev-token', // 실제 인터셉터가 실행됐는지 확인
    );
  });

  patrolWidgetTest('이미 출근했으면 출근 버튼이 비활성화된다', ($) async {
    // Arrange
    final backend =
        FakeBackend([FakeAttendanceApi.alreadyIn(clock: clock, at: t9am)]);

    // Act
    await $.pumpApp(backend: backend);

    // Assert
    expect($(K.attendanceStatusText).text, '근무 중');
    expect(
      $(K.clockInButton).which<FilledButton>((b) => b.onPressed == null),
      findsOneWidget,
    );
  });

  patrolWidgetTest('출근 요청이 실패하면 에러를 보여주고 출근 전을 유지한다', ($) async {
    // Arrange
    final api = FakeAttendanceApi.clockInFails(clock: clock);
    final backend = FakeBackend([api]);
    await $.pumpApp(backend: backend);

    // Act
    await $(K.clockInButton).tap();

    // Assert
    expect($(K.clockInErrorText), findsOneWidget);
    expect($(K.attendanceStatusText).text, '출근 전');
    expect(api.status, 'BEFORE_WORK');
  });
}
