import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../keys.dart';
import 'auth_cubit.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _email = TextEditingController();
  final _password = TextEditingController();

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('로그인')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: BlocBuilder<AuthCubit, AuthState>(
          builder: (context, state) => Column(
            children: [
              TextField(
                key: K.emailField,
                controller: _email,
                decoration: const InputDecoration(labelText: '이메일'),
              ),
              TextField(
                key: K.passwordField,
                controller: _password,
                obscureText: true,
                decoration: const InputDecoration(labelText: '비밀번호'),
              ),
              const SizedBox(height: 16),
              if (state.error != null)
                Text(
                  state.error!,
                  key: K.loginErrorText,
                  style: const TextStyle(color: Colors.red),
                ),
              FilledButton(
                key: K.loginButton,
                onPressed: state.status == AuthStatus.loggingIn
                    ? null
                    : () => context.read<AuthCubit>().login(
                        _email.text,
                        _password.text,
                      ),
                child: const Text('로그인'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
