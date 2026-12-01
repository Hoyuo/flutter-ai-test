import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/auth_repository.dart';
import 'login_view_model.dart';

class LoginScreen extends StatelessWidget {
  const LoginScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (context) => LoginViewModel(context.read<AuthRepository>()),
      child: const _LoginView(),
    );
  }
}

class _LoginView extends StatelessWidget {
  const _LoginView();

  @override
  Widget build(BuildContext context) {
    final viewModel = context.watch<LoginViewModel>();
    final errorMessage = viewModel.errorMessage;

    return Scaffold(
      appBar: AppBar(title: const Text('로그인')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            TextField(
              key: const Key('login_email'),
              decoration: const InputDecoration(labelText: '이메일'),
              keyboardType: TextInputType.emailAddress,
              autocorrect: false,
              onChanged: viewModel.updateEmail,
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('login_password'),
              decoration: const InputDecoration(labelText: '비밀번호'),
              obscureText: true,
              onChanged: viewModel.updatePassword,
            ),
            const SizedBox(height: 24),
            if (errorMessage != null) ...[
              Text(
                errorMessage,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
              const SizedBox(height: 12),
            ],
            FilledButton(
              key: const Key('login_submit'),
              onPressed: viewModel.canSubmit ? viewModel.submit : null,
              child: const Text('로그인'),
            ),
          ],
        ),
      ),
    );
  }
}
