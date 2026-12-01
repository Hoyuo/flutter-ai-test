import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';

import '../../data/expense.dart';
import '../../data/expense_repository.dart';

const minAmount = 1;
const maxAmount = 1000000;
const memoMaxLength = 100;

class AddExpenseState {
  const AddExpenseState({
    this.amountError,
    this.categoryError,
    this.submitting = false,
    this.submitError,
    this.created,
  });

  final String? amountError;
  final String? categoryError;
  final bool submitting;
  final String? submitError;
  final Expense? created;
}

@injectable
class AddExpenseCubit extends Cubit<AddExpenseState> {
  AddExpenseCubit(this._repository) : super(const AddExpenseState());

  final ExpenseRepository _repository;

  Future<void> submit({
    required String amountText,
    required ExpenseCategory? category,
    required String memo,
  }) async {
    if (state.submitting) return;

    final amount = int.tryParse(amountText.trim());
    String? amountError;
    if (amountText.trim().isEmpty) {
      amountError = '금액을 입력해 주세요';
    } else if (amount == null || amount < minAmount || amount >= maxAmount) {
      amountError = '1원 이상 1,000,000원 이하로 입력해 주세요';
    }
    final categoryError = category == null ? '항목을 선택해 주세요' : null;

    if (amountError != null || categoryError != null) {
      emit(
        AddExpenseState(amountError: amountError, categoryError: categoryError),
      );
      return;
    }

    emit(const AddExpenseState(submitting: true));
    final trimmedMemo = memo.trim();
    try {
      final created = await _repository.createExpense(
        amount: amount!,
        category: category!,
        memo: trimmedMemo.isEmpty ? null : trimmedMemo,
      );
      emit(AddExpenseState(created: created));
    } on LimitExceededException {
      emit(const AddExpenseState(submitError: '이번 달 경비 한도를 초과했어요'));
    } catch (_) {
      emit(const AddExpenseState(submitError: '경비를 등록하지 못했어요. 다시 시도해 주세요'));
    }
  }
}
