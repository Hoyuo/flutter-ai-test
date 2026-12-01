import 'fake_backend.dart';

/// 출근 도메인 Fake 서버. 상태는 필드, 케이스는 named constructor.
class FakeAttendanceApi implements FakeApi {
  /// case1: 출근 전
  FakeAttendanceApi({required this.clock});

  /// case2: 이미 출근함
  FakeAttendanceApi.alreadyIn({required this.clock, required DateTime at})
    : status = 'WORKING',
      clockInAt = at;

  /// case3: 출근 요청이 서버 오류로 실패
  FakeAttendanceApi.clockInFails({required this.clock}) : failClockIn = true;

  /// case4: 이미 퇴근함
  FakeAttendanceApi.alreadyOut({
    required this.clock,
    required DateTime inAt,
    required DateTime outAt,
  }) : status = 'OFF_WORK',
       clockInAt = inAt,
       clockOutAt = outAt;

  /// case5: 근무 중인데 퇴근 요청이 서버 오류(500)로 실패
  FakeAttendanceApi.clockOutFails({required this.clock, required DateTime at})
    : status = 'WORKING',
      clockInAt = at,
      failClockOut = true;

  /// case6: 화면은 근무 중인데 서버는 퇴근 요청에 409 NOT_WORKING으로 응답
  FakeAttendanceApi.clockOutConflict({
    required this.clock,
    required DateTime at,
  }) : status = 'WORKING',
       clockInAt = at,
       conflictClockOut = true;

  /// case7: 로그인은 돼 있지만 서버에서 토큰이 만료됨
  FakeAttendanceApi.tokenExpired({required this.clock}) : tokenExpired = true;

  final FakeClock clock;
  String status = 'BEFORE_WORK';
  DateTime? clockInAt;
  DateTime? clockOutAt;
  bool failClockIn = false;
  bool failClockOut = false;
  bool conflictClockOut = false;

  /// true면 모든 출퇴근 API가 401 TOKEN_EXPIRED로 응답한다. 테스트 도중에 바꿔도 된다.
  bool tokenExpired = false;

  @override
  Map<String, FakeHandler> get routes => _routes.map(
    (route, handler) => MapEntry(
      route,
      (req) => tokenExpired
          ? const FakeResponse(401, {'code': 'TOKEN_EXPIRED'})
          : handler(req),
    ),
  );

  Map<String, FakeHandler> get _routes => {
    'GET /attendance/today': (_) => FakeResponse.ok({
      'status': status,
      'clockInAt': clockInAt?.toUtc().toIso8601String(),
      'clockOutAt': clockOutAt?.toUtc().toIso8601String(),
    }),
    'POST /attendance/clock-in': (_) {
      if (failClockIn) {
        return const FakeResponse(500, {'code': 'INTERNAL_ERROR'});
      }
      if (status != 'BEFORE_WORK') {
        return const FakeResponse(409, {'code': 'ALREADY_CLOCKED_IN'});
      }
      status = 'WORKING'; // ← 상태 변경: 이후 GET은 '근무 중'
      clockInAt = clock.now();
      return const FakeResponse.ok({'result': 'OK'});
    },
    'POST /attendance/clock-out': (_) {
      if (failClockOut) {
        return const FakeResponse(500, {'code': 'INTERNAL_ERROR'});
      }
      if (conflictClockOut || status != 'WORKING') {
        return const FakeResponse(409, {'code': 'NOT_WORKING'});
      }
      status = 'OFF_WORK'; // ← 상태 변경: 이후 GET은 '퇴근'
      clockOutAt = clock.now();
      return const FakeResponse.ok({'result': 'OK'});
    },
  };
}
