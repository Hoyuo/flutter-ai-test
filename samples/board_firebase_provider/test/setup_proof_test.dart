import 'package:flutter_test/flutter_test.dart';
import 'package:patrol_finders/patrol_finders.dart';

import '../test_support/test_kit.dart';

void main() {
  _draftCheck();
  _errorCheck();
  Future<void> loginAndOpenWrite(PatrolTester $, FakeAuthRepository fakeAuth) async {
    await $(K.loginEmail).enterText(' kim@corp.com ');
    await $(K.loginPassword).enterText('pw1234');
    await $(K.loginSubmit).tap();
    await $.pumpAndSettle();
  }

  patrolWidgetTest('[B1] 로그인하면 게시판이 보인다', ($) async {
    // Arrange
    final fakeAuth = FakeAuthRepository();
    final fakePosts = FakePostRepository(posts: [fakePost('p1', '첫 글')]);
    await $.pumpApp(auth: fakeAuth, posts: fakePosts);

    // Act
    await loginAndOpenWrite($, fakeAuth);

    // Assert
    expect($('게시판').exists, true);
    expect($('첫 글').exists, true);
    expect(fakeAuth.signInCalls.single.email, 'kim@corp.com');
    expect(fakeAuth.user?.uid, 'u1');
  });

  // 격리 확인: 같은 상태 변경 테스트를 한 번 더. 두 번째도 로그인 화면에서 시작해야 한다.
  patrolWidgetTest('[B2] 같은 테스트를 또 돌려도 로그인 화면에서 시작한다', ($) async {
    // Arrange
    final fakeAuth = FakeAuthRepository();
    final fakePosts = FakePostRepository(posts: [fakePost('p1', '첫 글')]);
    await $.pumpApp(auth: fakeAuth, posts: fakePosts);
    expect($('로그인').exists, true);

    // Act
    await loginAndOpenWrite($, fakeAuth);

    // Assert
    expect($('게시판').exists, true);
    expect(fakeAuth.signInCalls.length, 1);
  });

  // 저장소 격리: 첫 테스트가 임시 글을 쓰고, 둘째는 비어 있어야 한다.
  patrolWidgetTest('[B3] 글쓰기 화면에 제목을 입력하면 화면에 보인다', ($) async {
    // Arrange
    final fakeAuth = FakeAuthRepository.signedIn();
    await $.pumpApp(auth: fakeAuth, posts: FakePostRepository());

    // Act
    await $(K.writePostButton).tap();
    await $(K.writeTitle).enterText('임시 제목');

    // Assert
    expect($('임시 제목').exists, true);
    expect(fakeAuth.user?.uid, 'u1');
  });

  patrolWidgetTest('[B4] 이전 테스트의 임시 글이 남지 않는다', ($) async {
    // Arrange
    final fakeAuth = FakeAuthRepository.signedIn();
    await $.pumpApp(auth: fakeAuth, posts: FakePostRepository());

    // Act
    await $(K.writePostButton).tap();

    // Assert
    expect($('임시 제목').exists, false);
    expect(fakeAuth.signInCalls, isEmpty);
  });
}

void _errorCheck() {
  patrolWidgetTest("[B7] 잘못된 비밀번호로 로그인이 실패하면 '이메일 또는 비밀번호가 올바르지 않아요' 문구가 보이고 로그인 화면에 머문다", ($) async {
    // Arrange
    final fakeAuth = FakeAuthRepository();
    await $.pumpApp(auth: fakeAuth, posts: FakePostRepository());

    // Act
    await $(K.loginEmail).enterText('kim@corp.com');
    await $(K.loginPassword).enterText('wrong');
    await $(K.loginSubmit).tap();
    await $.pumpAndSettle();

    // Assert
    expect($('이메일 또는 비밀번호가 올바르지 않아요').exists, true);
    expect($('로그인').exists, true);
    expect(fakeAuth.signInCalls.length, 1);
    expect(fakeAuth.user, isNull);
  });
}

void _draftCheck() {
  patrolWidgetTest('[B5] 저장된 임시 글이 시작 상태로 들어간다', ($) async {
    // Arrange
    final fakeAuth = FakeAuthRepository.signedIn();
    await $.pumpApp(
      auth: fakeAuth,
      posts: FakePostRepository(),
      draft: {'write_post.title': '복원된 제목'},
    );

    // Act
    await $(K.writePostButton).tap();

    // Assert
    expect($('복원된 제목').exists, true);
    expect(fakeAuth.signOutCalls, 0);
  });
}
