import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';

import '../../data/expense.dart';
import '../../di/injection.dart';
import '../../keys.dart';
import '../add_expense/add_expense_page.dart';
import 'expense_list_cubit.dart';

class ExpenseListPage extends StatelessWidget {
  const ExpenseListPage({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => getIt<ExpenseListCubit>()..load(),
      child: const _ExpenseListView(),
    );
  }
}

class _ExpenseListView extends StatelessWidget {
  const _ExpenseListView();

  Future<void> _openAddExpense(BuildContext context) async {
    final cubit = context.read<ExpenseListCubit>();
    final created = await Navigator.of(
      context,
    ).push<Expense>(MaterialPageRoute(builder: (_) => const AddExpensePage()));
    if (created != null) cubit.addCreated(created);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('경비 목록')),
      floatingActionButton: FloatingActionButton.extended(
        key: K.addExpenseButton,
        onPressed: () => _openAddExpense(context),
        icon: const Icon(Icons.add),
        label: const Text('경비 등록'),
      ),
      body: BlocBuilder<ExpenseListCubit, ExpenseListState>(
        builder: (context, state) {
          switch (state.status) {
            case ExpenseListStatus.loading:
              return const Center(child: CircularProgressIndicator());
            case ExpenseListStatus.failure:
              return Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('경비 목록을 불러오지 못했어요'),
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: () => context.read<ExpenseListCubit>().load(),
                      child: const Text('다시 시도'),
                    ),
                  ],
                ),
              );
            case ExpenseListStatus.success:
              return RefreshIndicator(
                onRefresh: () => context.read<ExpenseListCubit>().refresh(),
                child: _ExpenseList(state: state),
              );
          }
        },
      ),
    );
  }
}

class _ExpenseList extends StatelessWidget {
  const _ExpenseList({required this.state});

  final ExpenseListState state;

  @override
  Widget build(BuildContext context) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        if (state.fromCache)
          MaterialBanner(
            content: const Text('오프라인 데이터예요. 최신 정보가 아닐 수 있어요'),
            leading: const Icon(Icons.cloud_off),
            actions: const [SizedBox.shrink()],
          ),
        if (state.expenses.isEmpty)
          const Padding(
            padding: EdgeInsets.only(top: 120),
            child: Center(child: Text('등록된 경비가 없어요')),
          )
        else
          for (final expense in state.expenses) _ExpenseTile(expense: expense),
      ],
    );
  }
}

class _ExpenseTile extends StatelessWidget {
  const _ExpenseTile({required this.expense});

  static final _amountFormat = NumberFormat('#,###');
  static final _dateFormat = DateFormat('yyyy.MM.dd');

  final Expense expense;

  @override
  Widget build(BuildContext context) {
    final memo = expense.memo;
    return ListTile(
      key: K.expenseItem(expense.id),
      title: Text(expense.category.label),
      subtitle: memo == null || memo.isEmpty ? null : Text(memo),
      trailing: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text('${_amountFormat.format(expense.amount)}원'),
          Text(
            _dateFormat.format(expense.createdAt.toLocal()),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}
