import 'dart:typed_data';

import 'package:board_firebase_provider/bootstrap.dart';
import 'package:board_firebase_provider/data/draft_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:patrol_finders/patrol_finders.dart';

import 'fake_auth_repository.dart';
import 'fake_post_repository.dart';

export 'package:board_firebase_provider/keys.dart';

export 'fake_auth_repository.dart';
export 'fake_backend.dart';
export 'fake_post_repository.dart';

var _boxSeq = 0;

extension PumpApp on PatrolTester {
  /// 실제 앱(`bootstrap`)을 Fake Repository와 메모리 Hive 박스에 연결해 띄운다. 위젯 테스트와 Patrol E2E 공통.
  ///
  /// 1. 테스트마다 새 의존성 그래프(Fake, 새 Hive 박스) 2. 운영과 같은 루트 위젯(`bootstrap`이 만든 것)
  /// 3. 시작 상태는 인자: 로그인 여부는 [auth], 저장된 임시 글은 [draft] 4. HTTP가 없어 undefinedCalls 대신 Fake의 `...Calls` 로 검증한다.
  Future<void> pumpApp({
    required FakeAuthRepository auth,
    required FakePostRepository posts,
    Map<String, String> draft = const {},
  }) async {
    // 이름이 매번 다른 메모리 박스. 이전 테스트의 임시 글이 남지 않는다(Hive는 같은 이름이면 열린 박스를 재사용한다).
    final box = await tester.runAsync(
      () => Hive.openBox<String>('drafts_test_${_boxSeq++}', bytes: Uint8List(0)),
    );
    addTearDown(() => tester.runAsync(box!.close));
    if (draft.isNotEmpty) await tester.runAsync(() => box!.putAll(draft));

    final app = await tester.runAsync(
      () => bootstrap(authRepository: auth, postRepository: posts, draftStorage: DraftStorage(box!)),
    );
    await pumpWidgetAndSettle(app!);
  }
}
