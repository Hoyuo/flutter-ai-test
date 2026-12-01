import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:injectable/injectable.dart';

import '../di/injection.dart';

part 'app_database.g.dart';

class CachedExpenses extends Table {
  TextColumn get id => text()();
  IntColumn get amount => integer()();
  TextColumn get category => text()();
  TextColumn get memo => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  IntColumn get position => integer()();

  @override
  Set<Column> get primaryKey => {id};
}

@lazySingleton
@DriftDatabase(tables: [CachedExpenses])
class AppDatabase extends _$AppDatabase {
  AppDatabase()
    : super(
        getIt.isRegistered<QueryExecutor>()
            ? getIt<QueryExecutor>()
            : driftDatabase(name: 'expense_app'),
      );

  @override
  int get schemaVersion => 1;

  Future<List<CachedExpense>> readExpenses() => (select(
    cachedExpenses,
  )..orderBy([(t) => OrderingTerm(expression: t.position)])).get();

  Future<void> replaceExpenses(List<CachedExpensesCompanion> rows) {
    return transaction(() async {
      await delete(cachedExpenses).go();
      await batch((b) => b.insertAll(cachedExpenses, rows));
    });
  }
}
