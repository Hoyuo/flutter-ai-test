import 'package:flutter_test/flutter_test.dart';
import 'package:patrol_finders/patrol_finders.dart';

import '../test_support/test_kit.dart';

void main() {
  patrolWidgetTest('로그인하면 메모 화면으로 간다', ($) async {
    // Arrange
    final backend = FakeBackend([FakeAuthApi(), FakeNotesApi()]);
    await $.pumpApp(backend: backend);

    // Act
    await $(K.emailField).enterText('a@b.com');
    await $(K.passwordField).enterText('pw1234');
    await $(K.loginButton).tap();

    // Assert
    expect($(K.addNoteButton), findsOneWidget);
    expect(backend.calls('POST /auth/login'), 1);
  });

  patrolWidgetTest('로그인하면 메모 화면으로 간다 두 번째', ($) async {
    // Arrange
    final backend = FakeBackend([FakeAuthApi(), FakeNotesApi()]);
    await $.pumpApp(backend: backend);

    // Act
    await $(K.emailField).enterText('a@b.com');
    await $(K.passwordField).enterText('pw1234');
    await $(K.loginButton).tap();

    // Assert
    expect($(K.addNoteButton), findsOneWidget);
    expect(backend.calls('POST /auth/login'), 1);
  });
}
