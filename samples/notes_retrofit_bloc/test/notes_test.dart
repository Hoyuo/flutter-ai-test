import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notes_retrofit_bloc/core/auth_interceptor.dart';
import 'package:notes_retrofit_bloc/core/sync_service.dart';
import 'package:patrol_finders/patrol_finders.dart';

import '../test_support/test_kit.dart';

const _token = FakeNotesApi.validToken;

void main() {
  patrolWidgetTest('[B1] 서버에 메모 두 개가 있으면 메모 화면에 각 메모의 제목과 본문이 목록으로 표시된다', (
    $,
  ) async {
    // Arrange
    final backend = FakeBackend([FakeNotesApi()]);

    // Act
    await $.pumpApp(backend: backend, token: _token);

    // Assert
    expect($('장보기'), findsOneWidget);
    expect($('우유 사기'), findsOneWidget);
    expect($('Work'), findsOneWidget);
    expect($('report'), findsOneWidget);
  });

  patrolWidgetTest('[B2] 서버에 메모가 하나도 없으면 메모가 없어요 문구가 표시된다', ($) async {
    // Arrange
    final backend = FakeBackend([FakeNotesApi.empty()]);

    // Act
    await $.pumpApp(backend: backend, token: _token);

    // Assert
    expect($(K.emptyText).text, '메모가 없어요');
  });

  patrolWidgetTest('[B3] 목록 요청이 실패하면 메모를 불러오지 못했어요 에러 문구가 표시된다', ($) async {
    // Arrange
    final backend = FakeBackend([FakeNotesApi.listFails()]);

    // Act
    await $.pumpApp(backend: backend, token: _token);

    // Assert
    expect($(K.errorText).text, '메모를 불러오지 못했어요');
    expect($(K.emptyText), findsNothing);
  });

  patrolWidgetTest(
    '[B4] 검색란에 한글 검색어를 입력하면 query 값이 담긴 목록 요청이 다시 나가고 결과 메모만 표시된다',
    ($) async {
      // Arrange
      final backend = FakeBackend([FakeNotesApi()]);
      await $.pumpApp(backend: backend, token: _token);

      // Act
      await $(K.searchField).enterText('장보기');

      // Assert
      expect(backend.calls('GET /notes'), 2);
      expect(backend.last('GET /notes').query['query'], '장보기');
      expect($(K.noteTile(1)), findsOneWidget);
      expect($(K.noteTile(2)), findsNothing);
    },
  );

  patrolWidgetTest(
    '[B5] 한글 제목과 한글 본문으로 메모를 추가하면 POST 요청에 한글이 그대로 담기고 목록에 새 메모가 보인다',
    ($) async {
      // Arrange
      final api = FakeNotesApi.empty();
      final backend = FakeBackend([api]);
      await $.pumpApp(backend: backend, token: _token);

      // Act
      await $(K.addNoteButton).tap();
      await $(K.noteTitleField).enterText('병원 예약');
      await $(K.noteBodyField).enterText('금요일 오후 세 시');
      await $(K.noteSaveButton).tap();

      // Assert
      expect(backend.last('POST /notes').body, {
        'title': '병원 예약',
        'body': '금요일 오후 세 시',
      });
      expect(api.notes.single['title'], '병원 예약');
      expect($('병원 예약'), findsOneWidget);
      expect($('금요일 오후 세 시'), findsOneWidget);
    },
  );

  patrolWidgetTest(
    '[B6] 메모를 수정하면 해당 메모의 id를 경로에 붙인 PUT 요청이 나가고 목록에 수정된 제목이 표시된다',
    ($) async {
      // Arrange
      final backend = FakeBackend([FakeNotesApi()]);
      await $.pumpApp(backend: backend, token: _token);

      // Act
      await $(K.noteTile(1)).tap();
      await $(K.noteTitleField).enterText('장보기 수정');
      await $(K.noteSaveButton).tap();

      // Assert
      expect(backend.calls('PUT /notes/:id'), 1);
      expect(backend.last('PUT /notes/:id').path, '/notes/1');
      expect(backend.last('PUT /notes/:id').body, {
        'title': '장보기 수정',
        'body': '우유 사기',
      });
      expect($('장보기 수정'), findsOneWidget);
      expect($('장보기'), findsNothing);
    },
  );

  patrolWidgetTest(
    '[B7] 메모를 삭제하면 해당 메모의 id를 경로에 붙인 DELETE 요청이 나가고 목록에서 그 메모가 사라진다',
    ($) async {
      // Arrange
      final api = FakeNotesApi();
      final backend = FakeBackend([api]);
      await $.pumpApp(backend: backend, token: _token);

      // Act
      await $(K.deleteNoteButton(1)).tap();

      // Assert
      expect(backend.calls('DELETE /notes/1'), 1);
      expect(api.notes.map((n) => n['id']), [2]);
      expect($('장보기'), findsNothing);
      expect($('Work'), findsOneWidget);
    },
  );

  patrolWidgetTest(
    '[B8] 모든 메모 요청에는 Authorization 헤더로 Bearer 뒤에 저장된 토큰값이 실려 나간다',
    ($) async {
      // Arrange
      final backend = FakeBackend([FakeNotesApi()]);
      await $.pumpApp(backend: backend, token: _token);

      // Act
      await $(K.deleteNoteButton(2)).tap();

      // Assert
      expect(backend.requests.length, 3); // GET, DELETE, GET
      for (final r in backend.requests) {
        expect(r.header('authorization'), 'Bearer $_token', reason: r.route);
      }
    },
  );

  patrolWidgetTest('[B9] 목록 요청이 401로 응답되면 저장된 토큰이 삭제되고 로그인 화면으로 돌아간다', (
    $,
  ) async {
    // Arrange
    final backend = FakeBackend([FakeNotesApi.tokenExpired()]);

    // Act
    await $.pumpApp(backend: backend, token: _token);

    // Assert
    expect($(K.loginButton), findsOneWidget);
    expect($(K.addNoteButton), findsNothing);
    final saved = await $.tester.runAsync(
      () => const FlutterSecureStorage().read(key: tokenKey),
    );
    expect(saved, isNull);
  });

  patrolWidgetTest(
    '[B10] 저장된 토큰이 있는 상태로 앱을 시작하면 로그인 화면을 거치지 않고 바로 메모 화면이 표시된다',
    ($) async {
      // Arrange
      final backend = FakeBackend([FakeNotesApi()]);

      // Act
      await $.pumpApp(backend: backend, token: _token);

      // Assert
      expect($(K.addNoteButton), findsOneWidget);
      expect($(K.loginButton), findsNothing);
      expect(backend.calls('POST /auth/login'), 0);
    },
  );

  patrolWidgetTest('[B11] 실시간 연결이 되면 실시간 연결됨이 표시되고 연결이 끊기면 오프라인으로 바뀐다', (
    $,
  ) async {
    // Arrange
    final sync = FakeSyncService();
    await $.pumpApp(
      backend: FakeBackend([FakeNotesApi()]),
      sync: sync,
      token: _token,
    );
    expect($(K.syncStatusText).text, '실시간 연결됨');

    // Act
    sync.emit(SyncEvent.disconnected);
    await $.pumpAndSettle();

    // Assert
    expect($(K.syncStatusText).text, '오프라인');
  });

  patrolWidgetTest('[B11] 실시간 연결에 실패한 채로 시작하면 오프라인이 표시된다', ($) async {
    // Arrange
    final sync = FakeSyncService.offline();

    // Act
    await $.pumpApp(
      backend: FakeBackend([FakeNotesApi()]),
      sync: sync,
      token: _token,
    );

    // Assert
    expect($(K.syncStatusText).text, '오프라인');
    expect($('장보기'), findsOneWidget); // 오프라인이어도 목록은 HTTP로 불러온다
  });

  patrolWidgetTest(
    '[B12] 서버가 note_changed 푸시를 보내면 목록을 다시 불러와 새로 생긴 메모가 화면에 나타난다',
    ($) async {
      // Arrange
      final api = FakeNotesApi();
      final backend = FakeBackend([api]);
      final sync = FakeSyncService();
      await $.pumpApp(backend: backend, sync: sync, token: _token);
      expect($('다른 기기 메모'), findsNothing);
      expect(backend.calls('GET /notes'), 1);

      // Act
      api.notes.add({'id': 9, 'title': '다른 기기 메모', 'body': '서버에서 생김'});
      sync.pushNoteChanged();
      await $.pumpAndSettle();

      // Assert
      expect(backend.calls('GET /notes'), 2);
      expect($('다른 기기 메모'), findsOneWidget);
    },
  );
}
