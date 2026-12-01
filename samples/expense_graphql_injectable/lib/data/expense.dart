enum ExpenseCategory {
  meal('MEAL', '식비'),
  transport('TRANSPORT', '교통'),
  other('OTHER', '기타');

  const ExpenseCategory(this.code, this.label);

  final String code;
  final String label;

  static ExpenseCategory fromCode(String code) =>
      values.firstWhere((c) => c.code == code, orElse: () => other);
}

class Expense {
  const Expense({
    required this.id,
    required this.amount,
    required this.category,
    required this.memo,
    required this.createdAt,
  });

  final String id;
  final int amount;
  final ExpenseCategory category;
  final String? memo;
  final DateTime createdAt;

  factory Expense.fromJson(Map<String, dynamic> json) => Expense(
    id: json['id'] as String,
    amount: json['amount'] as int,
    category: ExpenseCategory.fromCode(json['category'] as String),
    memo: json['memo'] as String?,
    createdAt: DateTime.parse(json['createdAt'] as String),
  );
}
