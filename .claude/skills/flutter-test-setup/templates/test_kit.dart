import 'package:attendance_app/app.dart';
import 'package:attendance_app/di.dart';
import 'package:patrol_finders/patrol_finders.dart';

import 'fake_backend.dart';

export 'package:attendance_app/keys.dart';
export 'fake_attendance_api.dart';
export 'fake_backend.dart';

final t9am = DateTime.utc(2026, 11, 25, 0); // 09:00 KST

extension PumpApp on PatrolTester {
  /// 실제 앱을 Fake 백엔드에 연결해 띄운다. 위젯 테스트와 Patrol 공통.
  Future<void> pumpApp({required FakeBackend backend}) async {
    await configureDependencies(httpAdapter: backend);
    await pumpWidgetAndSettle(const App());
  }
}
