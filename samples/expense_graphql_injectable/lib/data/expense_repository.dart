import 'package:drift/drift.dart';
import 'package:graphql/client.dart';
import 'package:injectable/injectable.dart';

import 'app_database.dart';
import 'expense.dart';

const expensesQuery = r'''
query Expenses {
  expenses {
    id
    amount
    category
    memo
    createdAt
  }
}
''';

const createExpenseMutation = r'''
mutation CreateExpense($input: CreateExpenseInput!) {
  createExpense(input: $input) {
    id
    amount
    category
    memo
    createdAt
  }
}
''';

class ExpenseLoadResult {
  const ExpenseLoadResult({required this.expenses, required this.fromCache});

  final List<Expense> expenses;
  final bool fromCache;
}

class ExpenseRequestException implements Exception {
  const ExpenseRequestException(this.cause);

  final Object? cause;

  @override
  String toString() => 'ExpenseRequestException($cause)';
}

class LimitExceededException implements Exception {
  const LimitExceededException();
}

@lazySingleton
class ExpenseRepository {
  ExpenseRepository(this._client, this._db);

  final GraphQLClient _client;
  final AppDatabase _db;

  /// 서버에서 목록을 받아 캐시를 갱신한다. 실패하면 캐시가 있을 때 캐시를 돌려준다.
  Future<ExpenseLoadResult> loadExpenses() async {
    try {
      final expenses = await _fetchExpenses();
      await _db.replaceExpenses([
        for (var i = 0; i < expenses.length; i++) _toRow(expenses[i], i),
      ]);
      return ExpenseLoadResult(expenses: expenses, fromCache: false);
    } on ExpenseRequestException {
      final cached = await _db.readExpenses();
      if (cached.isEmpty) rethrow;
      return ExpenseLoadResult(
        expenses: cached.map(_fromRow).toList(),
        fromCache: true,
      );
    }
  }

  Future<Expense> createExpense({
    required int amount,
    required ExpenseCategory category,
    String? memo,
  }) async {
    final result = await _client.mutate(
      MutationOptions(
        document: gql(createExpenseMutation),
        variables: {
          'input': {'amount': amount, 'category': category.code, 'memo': memo},
        },
      ),
    );

    final exception = result.exception;
    if (exception != null) {
      final limitExceeded = exception.graphqlErrors.any(
        (e) => e.message == 'LIMIT_EXCEEDED',
      );
      if (limitExceeded) throw const LimitExceededException();
      throw ExpenseRequestException(exception);
    }

    final created = Expense.fromJson(
      result.data!['createExpense'] as Map<String, dynamic>,
    );
    await _prependToCache(created);
    return created;
  }

  Future<List<Expense>> _fetchExpenses() async {
    final QueryResult result;
    try {
      result = await _client.query(QueryOptions(document: gql(expensesQuery)));
    } catch (e) {
      throw ExpenseRequestException(e);
    }
    if (result.hasException || result.data == null) {
      throw ExpenseRequestException(result.exception);
    }
    final list = result.data!['expenses'] as List<dynamic>;
    return list
        .map((e) => Expense.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<void> _prependToCache(Expense created) async {
    final cached = (await _db.readExpenses()).map(_fromRow).toList();
    final merged = [created, ...cached.where((e) => e.id != created.id)];
    await _db.replaceExpenses([
      for (var i = 0; i < merged.length; i++) _toRow(merged[i], i),
    ]);
  }

  CachedExpensesCompanion _toRow(Expense e, int position) =>
      CachedExpensesCompanion.insert(
        id: e.id,
        amount: e.amount,
        category: e.category.code,
        memo: Value(e.memo),
        createdAt: e.createdAt,
        position: position,
      );

  Expense _fromRow(CachedExpense row) => Expense(
    id: row.id,
    amount: row.amount,
    category: ExpenseCategory.fromCode(row.category),
    memo: row.memo,
    createdAt: row.createdAt,
  );
}
