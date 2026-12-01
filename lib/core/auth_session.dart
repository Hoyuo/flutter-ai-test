import 'package:flutter/foundation.dart';

/// 로그인 상태. 토큰은 메모리에만 둔다 (앱을 종료하면 사라진다).
class AuthSession extends ChangeNotifier {
  String? _token;

  String? get token => _token;
  bool get isSignedIn => _token != null;

  void signIn(String token) {
    _token = token;
    notifyListeners();
  }

  void signOut() {
    if (_token == null) return;
    _token = null;
    notifyListeners();
  }
}
