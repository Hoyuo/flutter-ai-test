import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:expense_graphql_injectable/data/app_database.dart';
import 'package:expense_graphql_injectable/data/expense.dart';
import 'package:expense_graphql_injectable/di/injection.dart';
import 'package:expense_graphql_injectable/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:patrol_finders/patrol_finders.dart';

import 'fake_backend.dart';
import 'fake_http.dart';

export 'package:expense_graphql_injectable/keys.dart';

export 'fake_backend.dart';
export 'fake_expense_api.dart';

extension PumpApp on PatrolTester {
  /// 실제 앱을 Fake 백엔드에 연결해 띄운다. 위젯 테스트와 Patrol E2E 공통.
  ///
  /// 계약 (stacks/di.md, stacks/storage.md 참고):
  /// 1. 테스트마다 새 의존성 그래프 2. 운영과 같은 루트 위젯
  /// 3. 시작 상태를 인자로 받음 4. 정의되지 않은 API 호출을 실패로 처리
  ///
  /// [cachedExpenses]: 앱을 띄우기 전에 로컬 DB(drift) 캐시에 넣어 둘 목록.
  Future<void> pumpApp({
    required FakeBackend backend,
    List<Expense> cachedExpenses = const [],
  }) async {
    // 앱이 예외를 삼켜도, 정의되지 않은 API를 불렀다면 테스트를 실패시킨다.
    addTearDown(() => expect(backend.undefinedCalls, isEmpty));

    // 저장소: 테스트마다 새 메모리 DB. 컨테이너를 비우기 전에 이전 DB를 닫는다.
    await tester.runAsync(() async {
      if (getIt.isRegistered<AppDatabase>()) {
        await getIt<AppDatabase>().close();
      }
    });
    await getIt.reset();
    // 같은 isolate에서 DB를 여러 개 여는 것이 의도된 구성이다(테스트마다 하나).
    // ignore: invalid_use_of_visible_for_testing_member
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

    // 의존성 그래프: 운영과 같은 configureDependencies에 Fake 전송 계층과 메모리 DB만 넘긴다.
    configureDependencies(
      httpClient: backend.httpClient,
      dbExecutor: NativeDatabase.memory(),
    );
    addTearDown(() async {
      await tester.runAsync(() => getIt<AppDatabase>().close());
      await getIt.reset();
    });

    if (cachedExpenses.isNotEmpty) {
      await tester.runAsync(
        () => getIt<AppDatabase>().replaceExpenses([
          for (var i = 0; i < cachedExpenses.length; i++)
            CachedExpensesCompanion.insert(
              id: cachedExpenses[i].id,
              amount: cachedExpenses[i].amount,
              category: cachedExpenses[i].category.code,
              memo: Value(cachedExpenses[i].memo),
              createdAt: cachedExpenses[i].createdAt,
              position: i,
            ),
        ]),
      );
    }

    await pumpWidgetAndSettle(const ExpenseApp());
  }
}
