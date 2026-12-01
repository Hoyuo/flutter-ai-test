import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:patrol_finders/patrol_finders.dart';

import '../test_support/test_kit.dart';

void main() {
  late FakeClock clock;
  final t6pm = t9am.add(const Duration(hours: 9)); // 18:00 KST
  setUp(() => clock = FakeClock(t6pm));

  Finder enabledClockOut(PatrolTester $) =>
      $(K.clockOutButton).which<OutlinedButton>((b) => b.onPressed != null);
  Finder disabledClockOut(PatrolTester $) =>
      $(K.clockOutButton).which<OutlinedButton>((b) => b.onPressed == null);

  patrolWidgetTest('[B1] 근무 중 상태에서 퇴근하기 버튼이 보이고 누를 수 있다', ($) async {
    // Arrange
    final backend =
        FakeBackend([FakeAttendanceApi.alreadyIn(clock: clock, at: t9am)]);

    // Act
    await $.pumpApp(backend: backend);

    // Assert
    expect($(K.attendanceStatusText).text, '근무 중');
    expect($(K.clockOutButton), findsOneWidget);
    expect($(K.clockOutButton).$('퇴근하기'), findsOneWidget);
    expect(enabledClockOut($), findsOneWidget);
  });

  patrolWidgetTest('[B2] 출근 전 상태면 퇴근하기 버튼이 비활성화된다', ($) async {
    // Arrange
    final backend = FakeBackend([FakeAttendanceApi(clock: clock)]);

    // Act
    await $.pumpApp(backend: backend);

    // Assert
    expect($(K.attendanceStatusText).text, '출근 전');
    expect(disabledClockOut($), findsOneWidget);
  });

  patrolWidgetTest(
      "[B3] 이미 퇴근한 상태면 상태 표시가 '퇴근'이고 퇴근하기 버튼이 비활성화된다", ($) async {
    // Arrange
    final backend = FakeBackend([
      FakeAttendanceApi.alreadyOut(clock: clock, inAt: t9am, outAt: t6pm),
    ]);

    // Act
    await $.pumpApp(backend: backend);

    // Assert
    expect($(K.attendanceStatusText).text, '퇴근');
    expect(disabledClockOut($), findsOneWidget);
  });

  patrolWidgetTest(
      "[B4] 근무 중에 퇴근하기를 누르면 POST /attendance/clock-out을 1번 호출하고 상태 표시가 '퇴근'으로 바뀐다",
      ($) async {
    // Arrange
    final backend =
        FakeBackend([FakeAttendanceApi.alreadyIn(clock: clock, at: t9am)]);
    await $.pumpApp(backend: backend);
    expect($(K.attendanceStatusText).text, '근무 중');

    // Act
    await $(K.clockOutButton).tap();

    // Assert
    expect($(K.attendanceStatusText).text, '퇴근');
    expect(backend.calls('POST /attendance/clock-out'), 1);
    expect($(K.clockInErrorText), findsNothing);
  });

  patrolWidgetTest(
      '[B5] 퇴근에 성공하면 서버 상태가 OFF_WORK가 되고 clockOutAt이 현재 시각으로 기록된다',
      ($) async {
    // Arrange
    final api = FakeAttendanceApi.alreadyIn(clock: clock, at: t9am);
    final backend = FakeBackend([api]);
    await $.pumpApp(backend: backend);

    // Act
    await $(K.clockOutButton).tap();

    // Assert
    expect(api.status, 'OFF_WORK');
    expect(api.clockOutAt, t6pm);
    expect(api.clockInAt, t9am);
  });

  patrolWidgetTest(
      '[B6] 퇴근에 성공하면 퇴근하기 버튼이 비활성화되어 다시 눌러도 퇴근 요청이 추가로 가지 않는다',
      ($) async {
    // Arrange
    final backend =
        FakeBackend([FakeAttendanceApi.alreadyIn(clock: clock, at: t9am)]);
    await $.pumpApp(backend: backend);
    await $(K.clockOutButton).tap();

    // Act
    await $.tester.tap(find.byKey(K.clockOutButton), warnIfMissed: false);
    await $.pumpAndSettle();

    // Assert
    expect(disabledClockOut($), findsOneWidget);
    expect(backend.calls('POST /attendance/clock-out'), 1);
    expect($(K.attendanceStatusText).text, '퇴근');
  });

  patrolWidgetTest(
      "[B7] 퇴근 요청이 서버 오류(500)로 실패하면 '퇴근 처리에 실패했어요'를 보여주고 근무 중을 유지한다",
      ($) async {
    // Arrange
    final api = FakeAttendanceApi.clockOutFails(clock: clock, at: t9am);
    final backend = FakeBackend([api]);
    await $.pumpApp(backend: backend);

    // Act
    await $(K.clockOutButton).tap();

    // Assert
    expect($('퇴근 처리에 실패했어요'), findsOneWidget);
    expect($(K.attendanceStatusText).text, '근무 중');
    expect(api.status, 'WORKING');
    expect(api.clockOutAt, isNull);
    expect(backend.calls('POST /attendance/clock-out'), 1);
  });

  patrolWidgetTest(
      "[B8] 퇴근 요청이 409 NOT_WORKING으로 실패하면 '퇴근 처리에 실패했어요'를 보여주고 근무 중을 유지한다",
      ($) async {
    // Arrange
    final api = FakeAttendanceApi.clockOutConflict(clock: clock, at: t9am);
    final backend = FakeBackend([api]);
    await $.pumpApp(backend: backend);

    // Act
    await $(K.clockOutButton).tap();

    // Assert
    expect($('퇴근 처리에 실패했어요'), findsOneWidget);
    expect($(K.attendanceStatusText).text, '근무 중');
    expect(api.status, 'WORKING');
  });

  patrolWidgetTest(
      '[B9] 퇴근 요청에도 다른 API와 같이 Authorization 헤더 Bearer dev-token이 붙는다',
      ($) async {
    // Arrange
    final backend =
        FakeBackend([FakeAttendanceApi.alreadyIn(clock: clock, at: t9am)]);
    await $.pumpApp(backend: backend);

    // Act
    await $(K.clockOutButton).tap();

    // Assert
    expect(
      backend.last('POST /attendance/clock-out').headers['Authorization'],
      'Bearer dev-token',
    );
  });
}
