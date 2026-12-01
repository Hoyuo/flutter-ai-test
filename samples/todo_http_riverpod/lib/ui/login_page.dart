import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/providers.dart';
import '../keys.dart';

class LoginPage extends ConsumerStatefulWidget {
  const LoginPage({super.key});

  @override
  ConsumerState<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends ConsumerState<LoginPage> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  String? _error;
  bool _busy = false;

  Future<void> _submit() async {
    setState(() => _busy = true);
    final err = await ref.read(authProvider.notifier).login(_email.text, _password.text);
    if (mounted) {
      setState(() {
        _busy = false;
        _error = err;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('로그인')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(children: [
          TextField(key: K.emailField, controller: _email, decoration: const InputDecoration(labelText: '이메일')),
          TextField(
              key: K.passwordField,
              controller: _password,
              obscureText: true,
              decoration: const InputDecoration(labelText: '비밀번호')),
          if (_error != null) Text(_error!, key: K.loginError),
          ElevatedButton(key: K.loginButton, onPressed: _busy ? null : _submit, child: const Text('로그인')),
        ]),
      ),
    );
  }
}
