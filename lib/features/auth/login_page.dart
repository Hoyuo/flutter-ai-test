import 'package:dio/dio.dart';
import 'package:flutter/material.dart';

import '../../core/auth_session.dart';
import '../../di.dart';
import '../../keys.dart';
import 'auth_repository.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _repo = getIt<AuthRepository>();
  final _session = getIt<AuthSession>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _email.addListener(_onInputChanged);
    _password.addListener(_onInputChanged);
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  void _onInputChanged() => setState(() {});

  bool get _canSubmit =>
      !_busy && _email.text.trim().isNotEmpty && _password.text.isNotEmpty;

  Future<void> _submit() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final token = await _repo.login(
        email: _email.text.trim(),
        password: _password.text,
      );
      _session.signIn(token); // App이 출퇴근 화면으로 바꾼다.
    } on DioException catch (e) {
      _error = e.response?.statusCode == 401
          ? '이메일 또는 비밀번호가 올바르지 않아요'
          : '로그인에 실패했어요';
    } catch (_) {
      // 응답 형식 오류 등. 버튼이 비활성 상태로 굳지 않게 한다.
      _error = '로그인에 실패했어요';
    }
    if (!mounted) return;
    setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('로그인')),
    body: Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              key: K.loginEmailField,
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              autocorrect: false,
              decoration: const InputDecoration(labelText: '이메일'),
            ),
            const SizedBox(height: 12),
            TextField(
              key: K.loginPasswordField,
              controller: _password,
              obscureText: true,
              decoration: const InputDecoration(labelText: '비밀번호'),
            ),
            const SizedBox(height: 24),
            FilledButton(
              key: K.loginButton,
              onPressed: _canSubmit ? _submit : null,
              child: const Text('로그인'),
            ),
            if (_error != null) ...[
              const SizedBox(height: 16),
              Text(
                _error!,
                key: K.loginErrorText,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.red),
              ),
            ],
          ],
        ),
      ),
    ),
  );
}
