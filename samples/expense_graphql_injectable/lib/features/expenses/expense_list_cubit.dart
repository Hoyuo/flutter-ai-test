import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';

import '../../data/expense.dart';
import '../../data/expense_repository.dart';

enum ExpenseListStatus { loading, success, failure }

class ExpenseListState {
  const ExpenseListState({
    this.status = ExpenseListStatus.loading,
    this.expenses = const [],
    this.fromCache = false,
  });

  final ExpenseListStatus status;
  final List<Expense> expenses;
  final bool fromCache;

  ExpenseListState copyWith({
    ExpenseListStatus? status,
    List<Expense>? expenses,
    bool? fromCache,
  }) => ExpenseListState(
    status: status ?? this.status,
    expenses: expenses ?? this.expenses,
    fromCache: fromCache ?? this.fromCache,
  );
}

@injectable
class ExpenseListCubit extends Cubit<ExpenseListState> {
  ExpenseListCubit(this._repository) : super(const ExpenseListState());

  final ExpenseRepository _repository;

  Future<void> load() async {
    emit(state.copyWith(status: ExpenseListStatus.loading));
    await _fetch();
  }

  Future<void> refresh() => _fetch();

  void addCreated(Expense expense) {
    emit(
      state.copyWith(
        status: ExpenseListStatus.success,
        expenses: [expense, ...state.expenses.where((e) => e.id != expense.id)],
      ),
    );
  }

  Future<void> _fetch() async {
    try {
      final result = await _repository.loadExpenses();
      emit(
        ExpenseListState(
          status: ExpenseListStatus.success,
          expenses: result.expenses,
          fromCache: result.fromCache,
        ),
      );
    } catch (_) {
      if (state.status == ExpenseListStatus.success &&
          state.expenses.isNotEmpty) {
        emit(state.copyWith(fromCache: true));
      } else {
        emit(const ExpenseListState(status: ExpenseListStatus.failure));
      }
    }
  }
}
