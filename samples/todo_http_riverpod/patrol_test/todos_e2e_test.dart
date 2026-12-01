import 'package:flutter_test/flutter_test.dart';
import 'package:patrol/patrol.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../test_support/test_kit.dart';

void main() {
  patrolTest('[E1] E2E 로그인 후 한글 할 일을 추가하고 완료한 뒤 로그아웃한다', ($) async {
    // Arrange
    final api = FakeTodosApi.empty();
    final backend = FakeBackend([FakeAuthApi(), api]);
    await $.pumpApp(backend: backend);

    // Act
    await $(K.emailField).enterText('test@example.com');
    await $(K.passwordField).enterText('pw1234');
    await $(K.loginButton).tap();
    await $(K.emptyText).waitUntilVisible();
    await $(K.todoInput).enterText('장보기');
    await $(K.addButton).tap();
    await $('장보기').waitUntilVisible();
    await $(K.todoCheck(100)).tap();
    await $(K.logoutButton).tap();

    // Assert
    await $(K.loginButton).waitUntilVisible();
    expect(backend.calls('PATCH /todos/:id'), 1);
    expect(api.todos.single['done'], true);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('accessToken'), isNull);
  });
}
