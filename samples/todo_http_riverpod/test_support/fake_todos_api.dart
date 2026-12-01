import 'fake_backend.dart';

/// 할 일 Fake 서버. 상태는 필드, 케이스는 named constructor.
class FakeTodosApi implements FakeApi {
  /// case1: 할 일 2개. 토큰은 [validToken]만 허용.
  FakeTodosApi()
      : todos = [
          {'id': 1, 'title': '우유 사기', 'done': false},
          {'id': 2, 'title': '운동하기', 'done': true},
        ];

  /// case2: 비어 있음
  FakeTodosApi.empty() : todos = [];

  /// case3: 목록 조회가 서버 오류
  FakeTodosApi.listFails() : todos = [], failList = true;

  /// case4: 쓰기(추가/토글/삭제)가 서버 오류
  FakeTodosApi.writesFail()
      : todos = [
          {'id': 1, 'title': '우유 사기', 'done': false},
        ],
        failWrites = true;

  static const validToken = 'tok-123';

  final List<Map<String, Object?>> todos;
  bool failList = false;
  bool failWrites = false;
  int _nextId = 100;

  FakeResponse? _auth(RecordedRequest req) =>
      req.header('authorization') == 'Bearer $validToken'
          ? null
          : const FakeResponse(401, {'code': 'UNAUTHORIZED'});

  @override
  Map<String, FakeHandler> get routes => {
        'GET /todos': (req) {
          if (_auth(req) case final r?) return r;
          if (failList) return const FakeResponse(500, {'code': 'INTERNAL_ERROR'});
          return FakeResponse.ok(todos);
        },
        'POST /todos': (req) {
          if (_auth(req) case final r?) return r;
          if (failWrites) return const FakeResponse(500, {'code': 'INTERNAL_ERROR'});
          final t = {
            'id': _nextId++,
            'title': (req.body as Map)['title'],
            'done': false,
          };
          todos.add(t);
          return FakeResponse(201, t);
        },
        'PATCH /todos/:id': (req) {
          if (_auth(req) case final r?) return r;
          if (failWrites) return const FakeResponse(500, {'code': 'INTERNAL_ERROR'});
          final id = int.parse(req.params['id']!);
          final i = todos.indexWhere((t) => t['id'] == id);
          if (i < 0) return const FakeResponse(404, {'code': 'NOT_FOUND'});
          todos[i] = {...todos[i], 'done': (req.body as Map)['done']};
          return FakeResponse.ok(todos[i]);
        },
        'DELETE /todos/:id': (req) {
          if (_auth(req) case final r?) return r;
          if (failWrites) return const FakeResponse(500, {'code': 'INTERNAL_ERROR'});
          final id = int.parse(req.params['id']!);
          todos.removeWhere((t) => t['id'] == id);
          return const FakeResponse(204);
        },
      };
}
