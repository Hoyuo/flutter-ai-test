import 'package:expense_graphql_injectable/data/expense.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:patrol_finders/patrol_finders.dart';

import '../test_support/test_kit.dart';

void main() {
  patrolWidgetTest('[B1] 목록 화면에 들어오면 서버가 준 경비가 받은 순서대로 보인다', ($) async {
    // Arrange
    final backend = FakeBackend([FakeExpenseApi()]);

    // Act
    await $.pumpApp(backend: backend);

    // Assert
    expect($('12,000원'), findsOneWidget);
    expect($('1,450원'), findsOneWidget);
    expect(
      $.tester.getTopLeft($(K.expenseItem('e-2')).finder).dy,
      lessThan($.tester.getTopLeft($(K.expenseItem('e-1')).finder).dy),
    );
    expect(backend.calls('POST /graphql'), 1);
  });

  patrolWidgetTest("[B2] 조회가 실패하고 캐시가 비어 있으면 '경비 목록을 불러오지 못했어요' 문구가 보인다", (
    $,
  ) async {
    // Arrange
    final backend = FakeBackend([FakeExpenseApi.listFails()]);

    // Act
    await $.pumpApp(backend: backend);

    // Assert
    expect($('경비 목록을 불러오지 못했어요'), findsOneWidget);
    expect($('등록된 경비가 없어요'), findsNothing);
    expect(backend.calls('POST /graphql'), 1);
  });

  patrolWidgetTest(
    "[B3] 조회가 실패하고 캐시가 있으면 캐시 목록과 '오프라인 데이터예요. 최신 정보가 아닐 수 있어요' 배너가 보인다",
    ($) async {
      // Arrange
      final backend = FakeBackend([FakeExpenseApi.listFails()]);
      final cached = Expense(
        id: 'c-1',
        amount: 7700,
        category: ExpenseCategory.transport,
        memo: null,
        createdAt: DateTime.utc(2026, 11, 20, 12),
      );

      // Act
      await $.pumpApp(backend: backend, cachedExpenses: [cached]);

      // Assert
      expect($('7,700원'), findsOneWidget);
      expect($('오프라인 데이터예요. 최신 정보가 아닐 수 있어요'), findsOneWidget);
      expect(backend.calls('POST /graphql'), 1);
    },
  );

  patrolWidgetTest("[B4] 조회에 성공했지만 경비가 없으면 '등록된 경비가 없어요' 문구가 보인다", ($) async {
    // Arrange
    final backend = FakeBackend([FakeExpenseApi.empty()]);

    // Act
    await $.pumpApp(backend: backend);

    // Assert
    expect($('등록된 경비가 없어요'), findsOneWidget);
    expect(backend.calls('POST /graphql'), 1);
  });

  patrolWidgetTest('[B5] 경비를 등록하면 서버에 요청이 한 번 가고 목록 맨 위에 보인다', ($) async {
    // Arrange
    final api = FakeExpenseApi();
    final backend = FakeBackend([api]);
    await $.pumpApp(backend: backend);

    // Act
    await $(K.addExpenseButton).tap();
    await $(K.amountField).enterText('5000');
    await $('기타').tap();
    await $(K.submitButton).tap();

    // Assert
    expect($('5,000원'), findsOneWidget);
    expect(api.expenses.first['amount'], 5000);
    expect(backend.calls('POST /graphql'), 2);
  });
}
