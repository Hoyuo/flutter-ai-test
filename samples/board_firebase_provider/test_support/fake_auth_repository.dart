import 'dart:async';

import 'package:board_firebase_provider/data/auth_repository.dart';
import 'package:firebase_auth/firebase_auth.dart';

const fakeUser = AppUser(uid: 'u1', email: 'kim@corp.com');

/// Firebase Auth Fake. 상태는 필드, 케이스는 named constructor.
class FakeAuthRepository implements AuthRepository {
  /// case1: 로그인 안 된 상태. [accounts] 에 있는 이메일/비밀번호만 로그인된다.
  FakeAuthRepository({this.accounts = const {'kim@corp.com': 'pw1234'}});

  /// case2: 이미 로그인된 세션이 남아 있음
  FakeAuthRepository.signedIn({this.accounts = const {'kim@corp.com': 'pw1234'}})
      : _user = fakeUser;

  /// case3: 로그인 요청이 [errorCode] 로 실패 (예: 'too-many-requests')
  FakeAuthRepository.failsWith(String errorCode)
      : accounts = const {},
        failureCode = errorCode;

  final Map<String, String> accounts;
  String? failureCode;
  AppUser? _user;

  /// 로그인 요청 기록: (email, password). 앱이 실제로 보낸 값을 Assert할 때 쓴다.
  final signInCalls = <({String email, String password})>[];
  int signOutCalls = 0;

  /// 응답 대기 중 상태를 보려면 completer를 건다.
  Completer<void>? signInGate;

  final _controller = StreamController<AppUser?>.broadcast();

  AppUser? get user => _user;

  @override
  AppUser? get currentUser => _user;

  // Firebase처럼 구독하면 현재 상태를 먼저 내보낸다.
  @override
  Stream<AppUser?> authStateChanges() async* {
    yield _user;
    yield* _controller.stream;
  }

  @override
  Future<void> signIn({required String email, required String password}) async {
    signInCalls.add((email: email, password: password));
    await signInGate?.future;
    if (failureCode != null) {
      throw FirebaseAuthException(code: failureCode!);
    }
    if (accounts[email] != password) {
      throw FirebaseAuthException(code: 'invalid-credential');
    }
    _user = AppUser(uid: 'u1', email: email);
    _controller.add(_user);
  }

  @override
  Future<void> signOut() async {
    signOutCalls++;
    _user = null;
    _controller.add(null);
  }
}
