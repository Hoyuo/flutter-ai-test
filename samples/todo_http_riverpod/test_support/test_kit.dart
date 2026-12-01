import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:patrol_finders/patrol_finders.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:todo_http_riverpod/app.dart';
import 'package:todo_http_riverpod/data/providers.dart';

import 'fake_backend.dart';
import 'fake_http.dart';

export 'package:todo_http_riverpod/keys.dart';

export 'fake_backend.dart';
export 'fake_http.dart';
export 'fake_todos_api.dart';
export 'fake_auth_api.dart';

extension PumpApp on PatrolTester {
  /// 실제 앱을 Fake 백엔드에 연결해 띄운다. 위젯 테스트와 Patrol E2E 공통.
  ///
  /// [token]이 있으면 저장된 토큰이 있는 상태로 시작한다(할 일 화면). 없으면 로그인 화면.
  Future<void> pumpApp({
    required FakeBackend backend,
    String? token,
  }) async {
    // 앱이 예외를 삼켜도, 정의되지 않은 API를 불렀다면 테스트를 실패시킨다.
    addTearDown(() => expect(backend.undefinedCalls, isEmpty));

    // 저장소 초기화: 메모리 저장소로 바꾸고 시작 상태를 지정한다. main()과 같은 순서.
    // ignore: invalid_use_of_visible_for_testing_member
    SharedPreferences.setMockInitialValues({'accessToken': ?token});
    final prefs = await SharedPreferences.getInstance();

    // 테스트마다 새 ProviderScope = 새 의존성 그래프. main()과 같은 모양.
    await pumpWidgetAndSettle(
      ProviderScope(
        // Riverpod 3 은 실패한 Provider 를 타이머로 자동 재시도한다. 테스트에서는 끈다.
        retry: (_, _) => null,
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          httpClientProvider.overrideWithValue(backend.httpClient),
        ],
        child: const TodoApp(),
      ),
    );
  }
}
