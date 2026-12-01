import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'data/providers.dart';
import 'ui/login_page.dart';
import 'ui/todo_page.dart';

class TodoApp extends ConsumerWidget {
  const TodoApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final token = ref.watch(authProvider);
    return MaterialApp(
      title: 'Todo',
      home: token == null ? const LoginPage() : const TodoPage(),
    );
  }
}
