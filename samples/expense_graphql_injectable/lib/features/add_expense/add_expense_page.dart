import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../data/expense.dart';
import '../../di/injection.dart';
import '../../keys.dart';
import 'add_expense_cubit.dart';

class AddExpensePage extends StatelessWidget {
  const AddExpensePage({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => getIt<AddExpenseCubit>(),
      child: const _AddExpenseForm(),
    );
  }
}

class _AddExpenseForm extends StatefulWidget {
  const _AddExpenseForm();

  @override
  State<_AddExpenseForm> createState() => _AddExpenseFormState();
}

class _AddExpenseFormState extends State<_AddExpenseForm> {
  final _amountController = TextEditingController();
  final _memoController = TextEditingController();
  ExpenseCategory? _category;

  @override
  void dispose() {
    _amountController.dispose();
    _memoController.dispose();
    super.dispose();
  }

  void _submit() {
    FocusScope.of(context).unfocus();
    context.read<AddExpenseCubit>().submit(
      amountText: _amountController.text,
      category: _category,
      memo: _memoController.text,
    );
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<AddExpenseCubit, AddExpenseState>(
      listenWhen: (prev, curr) => curr.created != null,
      listener: (context, state) => Navigator.of(context).pop(state.created),
      builder: (context, state) {
        return Scaffold(
          appBar: AppBar(title: const Text('경비 등록')),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              TextField(
                key: K.amountField,
                controller: _amountController,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: InputDecoration(
                  labelText: '금액',
                  suffixText: '원',
                  errorText: state.amountError,
                ),
              ),
              const SizedBox(height: 16),
              Text('항목', style: Theme.of(context).textTheme.titleSmall),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  for (final category in ExpenseCategory.values)
                    ChoiceChip(
                      label: Text(category.label),
                      selected: _category == category,
                      onSelected: (_) => setState(() => _category = category),
                    ),
                ],
              ),
              if (state.categoryError != null)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    state.categoryError!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
              const SizedBox(height: 16),
              TextField(
                controller: _memoController,
                maxLength: memoMaxLength,
                decoration: const InputDecoration(labelText: '메모'),
              ),
              const SizedBox(height: 16),
              if (state.submitError != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(
                    state.submitError!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
              FilledButton(
                key: K.submitButton,
                onPressed: state.submitting ? null : _submit,
                child: const Text('등록'),
              ),
            ],
          ),
        );
      },
    );
  }
}
