import 'package:flutter_test/flutter_test.dart';
import 'package:patrol/patrol.dart';

import '../test_support/test_kit.dart';

void main() {
  patrolTest('[B6] E2E 로그인하면 게시판이 보인다', ($) async {
    // Arrange
    final fakeAuth = FakeAuthRepository();
    final fakePosts = FakePostRepository(posts: [fakePost('p1', '첫 글')]);
    await $.pumpApp(auth: fakeAuth, posts: fakePosts);

    // Act
    await $(K.loginEmail).enterText('kim@corp.com');
    await $(K.loginPassword).enterText('pw1234');
    await $(K.loginSubmit).tap();

    // Assert
    expect($('게시판').exists, true);
    expect($('첫 글').exists, true);
    expect(fakeAuth.signInCalls.length, 1);
  });
}
