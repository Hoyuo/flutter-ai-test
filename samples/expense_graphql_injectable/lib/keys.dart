import 'package:flutter/widgets.dart';

/// 위젯 테스트와 E2E가 쓰는 Key 상수.
abstract final class K {
  static const addExpenseButton = Key('add_expense_button');
  static const amountField = Key('amount_field');
  static const submitButton = Key('submit_button');
  static Key expenseItem(String id) => Key('expense_item_$id');
}
