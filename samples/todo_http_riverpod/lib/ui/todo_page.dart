import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/providers.dart';
import '../keys.dart';

class TodoPage extends ConsumerStatefulWidget {
  const TodoPage({super.key});

  @override
  ConsumerState<TodoPage> createState() => _TodoPageState();
}

class _TodoPageState extends ConsumerState<TodoPage> {
  final _input = TextEditingController();

  @override
  Widget build(BuildContext context) {
    final todos = ref.watch(todosProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('할 일'), actions: [
        TextButton(
            key: K.logoutButton,
            onPressed: () => ref.read(authProvider.notifier).logout(),
            child: const Text('로그아웃')),
      ]),
      body: Column(children: [
        Row(children: [
          Expanded(
              child: TextField(
                  key: K.todoInput,
                  controller: _input, decoration: const InputDecoration(hintText: '새 할 일'))),
          ElevatedButton(
            key: K.addButton,
            onPressed: () {
              final t = _input.text.trim();
              if (t.isEmpty) return;
              ref.read(todosProvider.notifier).add(t);
              _input.clear();
            },
            child: const Text('추가'),
          ),
        ]),
        Expanded(
          child: todos.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Center(child: Text('할 일을 불러오지 못했어요', key: K.todosError)),
            data: (list) => list.isEmpty
                ? const Center(child: Text('할 일이 없어요', key: K.emptyText))
                : ListView(children: [
                    for (final t in list)
                      ListTile(
                        key: K.todoItem(t.id),
                        leading: Checkbox(
                            key: K.todoCheck(t.id),
                            value: t.done,
                            onChanged: (_) => ref.read(todosProvider.notifier).toggle(t)),
                        title: Text(t.title),
                        trailing: IconButton(
                            key: K.todoDelete(t.id),
                            icon: const Icon(Icons.delete),
                            onPressed: () => ref.read(todosProvider.notifier).remove(t)),
                      ),
                  ]),
          ),
        ),
      ]),
    );
  }
}
