import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:patrol_finders/patrol_finders.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../test_support/test_kit.dart';

const _token = FakeTodosApi.validToken;

void main() {
  patrolWidgetTest('[B1] 토큰 없이 시작하면 로그인 화면이 보인다', ($) async {
    // Arrange
    final backend = FakeBackend([FakeAuthApi(), FakeTodosApi()]);

    // Act
    await $.pumpApp(backend: backend);

    // Assert
    expect($(K.loginButton), findsOneWidget);
    expect($(K.todoInput), findsNothing);
    expect(backend.calls('GET /todos'), 0);
  });

  patrolWidgetTest('[B2] 저장된 토큰으로 시작하면 로그인 없이 할 일 화면이 보인다', ($) async {
    // Arrange
    final backend = FakeBackend([FakeAuthApi(), FakeTodosApi()]);

    // Act
    await $.pumpApp(backend: backend, token: _token);

    // Assert
    expect($(K.loginButton), findsNothing);
    expect($(K.todoItem(1)), findsOneWidget);
    expect($('우유 사기'), findsOneWidget);
    expect(backend.calls('POST /auth/login'), 0);
    expect(
      backend.last('GET /todos').header('authorization'),
      'Bearer $_token',
    );
  });

  patrolWidgetTest('[B3] 올바른 계정으로 로그인하면 할 일 화면으로 가고 토큰이 저장된다', ($) async {
    // Arrange
    final backend = FakeBackend([FakeAuthApi(), FakeTodosApi()]);
    await $.pumpApp(backend: backend);

    // Act
    await $(K.emailField).enterText('test@example.com');
    await $(K.passwordField).enterText('pw1234');
    await $(K.loginButton).tap();

    // Assert
    expect($(K.todoItem(1)), findsOneWidget);
    expect(backend.last('POST /auth/login').body, {
      'email': 'test@example.com',
      'password': 'pw1234',
    });
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('accessToken'), _token);
  });

  patrolWidgetTest('[B4] 잘못된 계정이면 로그인 화면에 머물고 에러가 보인다', ($) async {
    // Arrange
    final backend = FakeBackend([FakeAuthApi(), FakeTodosApi()]);
    await $.pumpApp(backend: backend);

    // Act
    await $(K.emailField).enterText('test@example.com');
    await $(K.passwordField).enterText('wrong');
    await $(K.loginButton).tap();

    // Assert
    expect($(K.loginError), findsOneWidget);
    expect($(K.loginButton), findsOneWidget);
    expect(backend.calls('GET /todos'), 0);
  });

  patrolWidgetTest('[B5] 목록이 비면 할 일이 없어요가 보인다', ($) async {
    // Arrange
    final backend = FakeBackend([FakeTodosApi.empty()]);

    // Act
    await $.pumpApp(backend: backend, token: _token);

    // Assert
    expect($(K.emptyText).text, '할 일이 없어요');
  });

  patrolWidgetTest('[B6] 목록 요청이 실패하면 에러 문구가 보인다', ($) async {
    // Arrange
    final backend = FakeBackend([FakeTodosApi.listFails()]);

    // Act
    await $.pumpApp(backend: backend, token: _token);

    // Assert
    expect($(K.todosError), findsOneWidget);
    expect($(K.emptyText), findsNothing);
  });

  patrolWidgetTest('[B7] 한글 제목을 추가하면 목록에 그대로 나타난다', ($) async {
    // Arrange
    final api = FakeTodosApi.empty();
    final backend = FakeBackend([api]);
    await $.pumpApp(backend: backend, token: _token);

    // Act
    await $(K.todoInput).enterText('장보기');
    await $(K.addButton).tap();

    // Assert
    expect($('장보기'), findsOneWidget);
    expect($(K.emptyText), findsNothing);
    expect(backend.last('POST /todos').body, {'title': '장보기'});
    expect(api.todos.single['title'], '장보기');
  });

  patrolWidgetTest('[B8] 체크박스를 누르면 해당 항목만 완료 상태가 바뀐다', ($) async {
    // Arrange
    final api = FakeTodosApi();
    final backend = FakeBackend([api]);
    await $.pumpApp(backend: backend, token: _token);

    // Act
    await $(K.todoCheck(1)).tap();

    // Assert
    expect(backend.last('PATCH /todos/:id').params, {'id': '1'});
    expect(backend.last('PATCH /todos/1').body, {'done': true});
    expect(api.todos[0]['done'], true);
    expect(api.todos[1]['done'], true); // 2번은 원래 완료, 그대로
    expect(
      $(K.todoCheck(1)).which<Checkbox>((c) => c.value == true),
      findsOneWidget,
    );
  });

  patrolWidgetTest('[B9] 삭제하면 해당 항목만 사라지고 마지막이면 빈 목록 문구가 보인다', ($) async {
    // Arrange
    final api = FakeTodosApi();
    final backend = FakeBackend([api]);
    await $.pumpApp(backend: backend, token: _token);

    // Act
    await $(K.todoDelete(1)).tap();

    // Assert
    expect($(K.todoItem(1)), findsNothing);
    expect($(K.todoItem(2)), findsOneWidget);
    expect(backend.calls('DELETE /todos/1'), 1);
    expect(backend.calls('DELETE /todos/:id'), 1);

    // Act
    await $(K.todoDelete(2)).tap();

    // Assert
    expect($(K.emptyText), findsOneWidget);
    expect(api.todos, isEmpty);
  });

  patrolWidgetTest('[B10] 쓰기 요청이 실패해도 기존 목록이 유지된다', ($) async {
    // Arrange
    final backend = FakeBackend([FakeTodosApi.writesFail()]);
    await $.pumpApp(backend: backend, token: _token);

    // Act
    await $(K.todoCheck(1)).tap();

    // Assert
    expect(backend.calls('PATCH /todos/:id'), 1);
    expect($(K.todoItem(1)), findsOneWidget);
    expect($('우유 사기'), findsOneWidget);
  });

  patrolWidgetTest('[B11] 모든 todos 요청에 Bearer 토큰이 실린다', ($) async {
    // Arrange
    final backend = FakeBackend([FakeTodosApi()]);
    await $.pumpApp(backend: backend, token: _token);

    // Act
    await $(K.todoInput).enterText('새 일');
    await $(K.addButton).tap();
    await $(K.todoCheck(1)).tap();
    await $(K.todoDelete(1)).tap();

    // Assert
    for (final r in backend.requests) {
      expect(r.header('Authorization'), 'Bearer $_token', reason: r.route);
    }
    expect(backend.requests.map((r) => r.route).toSet(), {
      'GET /todos',
      'POST /todos',
      'PATCH /todos/:id',
      'DELETE /todos/:id',
    });
  });

  patrolWidgetTest('[B12] 로그아웃하면 로그인 화면이 보이고 토큰이 지워진다', ($) async {
    // Arrange
    final backend = FakeBackend([FakeTodosApi()]);
    await $.pumpApp(backend: backend, token: _token);

    // Act
    await $(K.logoutButton).tap();

    // Assert
    expect($(K.loginButton), findsOneWidget);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('accessToken'), isNull);
  });

  // 격리 확인: 상태를 바꾸는 테스트를 한 번 더. 새 Fake와 깨끗한 저장소에서 시작해야 한다.
  patrolWidgetTest('[격리] 상태를 바꾸는 테스트 1', ($) async {
    final backend = FakeBackend([FakeTodosApi.empty()]);
    await $.pumpApp(backend: backend, token: _token);
    await $(K.todoInput).enterText('격리');
    await $(K.addButton).tap();
    expect($('격리'), findsOneWidget);
  });

  patrolWidgetTest('[격리] 상태를 바꾸는 테스트 2', ($) async {
    final backend = FakeBackend([FakeTodosApi.empty()]);
    await $.pumpApp(backend: backend); // 토큰 없이 시작 → 이전 테스트의 토큰이 새면 안 됨
    expect($(K.loginButton), findsOneWidget);
    expect($('격리'), findsNothing);
  });
}
