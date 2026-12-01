import 'package:flutter/widgets.dart';

abstract final class K {
  static const emailField = Key('emailField');
  static const passwordField = Key('passwordField');
  static const loginButton = Key('loginButton');
  static const loginError = Key('loginError');
  static const logoutButton = Key('logoutButton');
  static const todoInput = Key('todoInput');
  static const addButton = Key('addButton');
  static const emptyText = Key('emptyText');
  static const todosError = Key('todosError');
  static Key todoItem(int id) => Key('todoItem-$id');
  static Key todoCheck(int id) => Key('todoCheck-$id');
  static Key todoDelete(int id) => Key('todoDelete-$id');
}
