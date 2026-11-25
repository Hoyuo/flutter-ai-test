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

  final FakeClock clock;
  String status = 'BEFORE_WORK';
  DateTime? clockInAt;
  bool failClockIn = false;

  @override
  Map<String, FakeHandler> get routes => {
        'GET /attendance/today': (_) => FakeResponse.ok({
              'status': status,
              'clockInAt': clockInAt?.toUtc().toIso8601String(),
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
      };
}
