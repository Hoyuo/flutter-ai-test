import 'fake_backend.dart';

/// 메모 도메인 Fake 서버. 상태는 필드, 케이스는 named constructor.
/// 인증: 유효한 토큰은 [validToken] 하나. 아니면 401.
class FakeNotesApi implements FakeApi {
  /// case1: 메모 2개
  FakeNotesApi({List<Map<String, Object?>>? notes})
    : notes =
          notes ??
          [
            {'id': 1, 'title': '장보기', 'body': '우유 사기'},
            {'id': 2, 'title': 'Work', 'body': 'report'},
          ];

  /// case2: 빈 목록
  FakeNotesApi.empty() : notes = [];

  /// case3: 목록 조회가 서버 오류
  FakeNotesApi.listFails() : notes = [], failList = true;

  /// case4: 토큰이 만료돼 모든 요청이 401
  FakeNotesApi.tokenExpired() : notes = [], tokenValid = false;

  static const validToken = 'tok-1';

  final List<Map<String, Object?>> notes;
  bool failList = false;
  bool tokenValid = true;
  int _nextId = 100;

  bool _authorized(RecordedRequest r) =>
      tokenValid && r.header('authorization') == 'Bearer $validToken';

  FakeHandler _auth(FakeHandler h) =>
      (r) => _authorized(r)
      ? h(r)
      : const FakeResponse(401, {'code': 'UNAUTHORIZED'});

  @override
  Map<String, FakeHandler> get routes => {
    'GET /notes': _auth((r) {
      if (failList) return const FakeResponse(500, {'code': 'INTERNAL_ERROR'});
      final q = r.query['query'];
      return FakeResponse.ok([
        for (final n in notes)
          if (q == null || '${n['title']}${n['body']}'.contains(q)) n,
      ]);
    }),
    'POST /notes': _auth((r) {
      final b = r.body as Map;
      final note = {'id': _nextId++, 'title': b['title'], 'body': b['body']};
      notes.add(note);
      return FakeResponse(201, note);
    }),
    'PUT /notes/:id': _auth((r) {
      final i = notes.indexWhere((n) => '${n['id']}' == r.params['id']);
      if (i < 0) return const FakeResponse(404, {'code': 'NOT_FOUND'});
      final b = r.body as Map;
      notes[i] = {'id': notes[i]['id'], 'title': b['title'], 'body': b['body']};
      return FakeResponse.ok(notes[i]);
    }),
    'DELETE /notes/:id': _auth((r) {
      final before = notes.length;
      notes.removeWhere((n) => '${n['id']}' == r.params['id']);
      return before == notes.length
          ? const FakeResponse(404, {'code': 'NOT_FOUND'})
          : const FakeResponse(204);
    }),
  };
}
