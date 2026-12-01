import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notes_retrofit_bloc/app.dart';
import 'package:notes_retrofit_bloc/core/auth_interceptor.dart';
import 'package:patrol_finders/patrol_finders.dart';

import 'fake_backend.dart';
import 'fake_dio.dart';
import 'fake_sync_service.dart';

export 'package:notes_retrofit_bloc/keys.dart';

export 'fake_auth_api.dart';
export 'fake_backend.dart';
export 'fake_notes_api.dart';
export 'fake_sync_service.dart';

extension PumpApp on PatrolTester {
  /// 실제 앱을 Fake 백엔드에 연결해 띄운다. 위젯 테스트와 Patrol E2E 공통.
  ///
  /// [token] 이 있으면 저장된 토큰이 있는 상태(메모 화면)로, 없으면 로그인 화면으로 시작한다.
  Future<void> pumpApp({
    required FakeBackend backend,
    FakeSyncService? sync,
    String? token,
  }) async {
    // 앱이 예외를 삼켜도, 정의되지 않은 API를 불렀다면 테스트를 실패시킨다.
    addTearDown(() => expect(backend.undefinedCalls, isEmpty));

    // 저장소: 테스트마다 새 메모리 저장소
    // ignore: invalid_use_of_visible_for_testing_member
    FlutterSecureStorage.setMockInitialValues({tokenKey: ?token});

    // 운영 main() 과 같은 bootstrap 으로 앱을 만든다.
    final app = await bootstrap(
      httpAdapter: backend.dioAdapter,
      sync: sync ?? FakeSyncService(),
    );
    await pumpWidgetAndSettle(app);
  }
}
