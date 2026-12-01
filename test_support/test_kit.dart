import 'package:attendance_app/app.dart';
import 'package:attendance_app/core/auth_session.dart';
import 'package:attendance_app/di.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:patrol_finders/patrol_finders.dart';

import 'fake_backend.dart';
import 'fake_dio.dart';

export 'package:attendance_app/keys.dart';

export 'fake_attendance_api.dart';
export 'fake_auth_api.dart';
export 'fake_backend.dart';

final t9am = DateTime.utc(2026, 11, 25, 0); // 09:00 KST

extension PumpApp on PatrolTester {
  /// 실제 앱을 Fake 백엔드에 연결해 띄운다. 위젯 테스트와 Patrol 공통.
  ///
  /// 기본은 [token]으로 이미 로그인한 상태에서 시작한다.
  /// 로그인 화면부터 시작하려면 `signedIn: false`를 넘긴다.
  Future<void> pumpApp({
    required FakeBackend backend,
    bool signedIn = true,
    String token = 'dev-token',
  }) async {
    // 앱이 예외를 삼켜도, 정의되지 않은 API를 불렀다면 테스트를 실패시킨다.
    addTearDown(() => expect(backend.undefinedCalls, isEmpty));
    await configureDependencies(httpAdapter: backend.dioAdapter);
    if (signedIn) getIt<AuthSession>().signIn(token);
    await pumpWidgetAndSettle(const App());
  }
}
