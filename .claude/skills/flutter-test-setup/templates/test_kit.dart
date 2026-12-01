// TODO(setup): 프로젝트에 맞게 채운다. 채운 뒤 이 파일에 TODO(setup)이 남으면 안 된다.
// import 'package:<app>/app.dart';
// import 'package:<app>/keys.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:patrol_finders/patrol_finders.dart';

import 'fake_backend.dart';
// TODO(setup): 전송 어댑터 import. fake_dio.dart 또는 fake_http.dart

// TODO(setup): export 'package:<app>/keys.dart';
export 'fake_backend.dart';
// 도메인 Fake를 만들 때마다 여기에 export를 추가한다.

extension PumpApp on PatrolTester {
  /// 실제 앱을 Fake 백엔드에 연결해 띄운다. 위젯 테스트와 Patrol E2E 공통.
  ///
  /// 계약 (stacks/di.md, stacks/storage.md 참고):
  /// 1. 테스트마다 새 의존성 그래프 2. 운영과 같은 루트 위젯
  /// 3. 시작 상태를 인자로 받음 4. 정의되지 않은 API 호출을 실패로 처리
  ///
  /// HTTP가 없는 프로젝트(Firebase 등): backend 인자와 undefinedCalls 가드를 지우고
  /// Fake repository들을 인자로 받는다. 예: pumpApp({required FakeAuthRepository auth, required FakePostRepository posts})
  Future<void> pumpApp({
    required FakeBackend backend,
    // TODO(setup): 시작 상태 인자. 예: bool signedIn = true, Map<String, Object> prefs = const {}
  }) async {
    // 앱이 예외를 삼켜도, 정의되지 않은 API를 불렀다면 테스트를 실패시킨다.
    addTearDown(() => expect(backend.undefinedCalls, isEmpty));

    // TODO(setup): 저장소 초기화 (stacks/storage.md)
    // TODO(setup): 의존성 그래프를 새로 만들고 Fake 전송 계층 연결 (stacks/di.md)
    // TODO(setup): await pumpWidgetAndSettle(<운영과 같은 루트 위젯>);
    throw UnimplementedError('test_kit.dart의 TODO(setup)을 채우세요');
  }
}
