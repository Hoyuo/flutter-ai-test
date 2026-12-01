import 'fake_backend.dart';

/// GraphQL 엔드포인트(POST /graphql) 하나를 operationName으로 나눠 처리하는 Fake.
/// 상태는 필드다: createExpense가 목록을 바꾸면 다음 Expenses 조회가 바뀐 값을 준다.
class FakeExpenseApi implements FakeApi {
  FakeExpenseApi({List<Map<String, Object?>>? expenses})
    : expenses = expenses ?? [..._seed];

  FakeExpenseApi.empty() : expenses = [];

  /// 목록 조회가 HTTP 500으로 실패한다.
  FakeExpenseApi.listFails() : expenses = [..._seed], failList = true;

  /// createExpense가 GraphQL errors LIMIT_EXCEEDED를 돌려준다.
  FakeExpenseApi.limitExceeded() : expenses = [..._seed], limitExceeded = true;

  // GraphQLCache는 요청에 __typename을 자동으로 덧붙이고, 응답에 없으면 PartialDataException을
  // 던진다. 실제 서버처럼 루트(Query/Mutation)와 모든 객체에 __typename을 넣어야 한다.
  static const _seed = <Map<String, Object?>>[
    {
      '__typename': 'Expense',
      'id': 'e-2',
      'amount': 12000,
      'category': 'MEAL',
      'memo': '점심 회의',
      'createdAt': '2026-11-30T03:00:00Z',
    },
    {
      '__typename': 'Expense',
      'id': 'e-1',
      'amount': 1450,
      'category': 'TRANSPORT',
      'memo': null,
      'createdAt': '2026-11-29T23:10:00Z',
    },
  ];

  final List<Map<String, Object?>> expenses;
  bool failList = false;
  bool limitExceeded = false;
  var _nextId = 100;

  @override
  Map<String, FakeHandler> get routes => {'POST /graphql': _graphql};

  /// graphql 패키지는 QueryOptions에 operationName을 주지 않으면 요청 바디에 넣지 않는다.
  /// 그래서 query 문서에서 `query Foo` / `mutation Foo`의 이름을 읽는다.
  static String? _operationName(Map<String, dynamic> body) {
    final explicit = body['operationName'];
    if (explicit is String) return explicit;
    final match = RegExp(r'\b(?:query|mutation|subscription)\s+(\w+)')
        .firstMatch('${body['query']}');
    return match?.group(1);
  }

  FakeResponse _graphql(RecordedRequest req) {
    final body = req.body as Map<String, dynamic>;
    switch (_operationName(body)) {
      case 'Expenses':
        if (failList) return const FakeResponse(500, {'error': 'boom'});
        return FakeResponse.ok({
          'data': {'__typename': 'Query', 'expenses': expenses},
        });
      case 'CreateExpense':
        if (limitExceeded) {
          return FakeResponse.ok({
            'data': null,
            'errors': [
              {'message': 'LIMIT_EXCEEDED'},
            ],
          });
        }
        final input = (body['variables'] as Map)['input'] as Map;
        final created = <String, Object?>{
          '__typename': 'Expense',
          'id': 'e-${_nextId++}',
          'amount': input['amount'],
          'category': input['category'],
          'memo': input['memo'],
          'createdAt': '2026-12-01T00:00:00Z',
        };
        expenses.insert(0, created);
        return FakeResponse.ok({
          'data': {'__typename': 'Mutation', 'createExpense': created},
        });
    }
    throw UndefinedFakeRoute('POST /graphql ${_operationName(body)}');
  }
}
