import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../../data/auth_repository.dart';

class LoginViewModel extends ChangeNotifier {
  LoginViewModel(this._authRepository);

  final AuthRepository _authRepository;

  static const invalidCredentialsMessage = '이메일 또는 비밀번호가 올바르지 않아요';
  static const genericFailureMessage = '로그인에 실패했어요';

  static const _invalidCredentialCodes = {
    'invalid-credential',
    'invalid-email',
    'user-not-found',
    'wrong-password',
  };

  String _email = '';
  String _password = '';
  bool _isSubmitting = false;
  String? _errorMessage;

  bool get isSubmitting => _isSubmitting;
  String? get errorMessage => _errorMessage;

  bool get canSubmit =>
      !_isSubmitting && _email.trim().isNotEmpty && _password.isNotEmpty;

  void updateEmail(String value) {
    _email = value;
    notifyListeners();
  }

  void updatePassword(String value) {
    _password = value;
    notifyListeners();
  }

  Future<void> submit() async {
    if (!canSubmit) return;
    _isSubmitting = true;
    _errorMessage = null;
    notifyListeners();

    try {
      await _authRepository.signIn(email: _email.trim(), password: _password);
    } on FirebaseAuthException catch (e) {
      _errorMessage = _invalidCredentialCodes.contains(e.code)
          ? invalidCredentialsMessage
          : genericFailureMessage;
    } catch (_) {
      _errorMessage = genericFailureMessage;
    } finally {
      _isSubmitting = false;
      notifyListeners();
    }
  }
}
