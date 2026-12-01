import 'package:flutter/widgets.dart';

abstract final class K {
  // 로그인
  static const emailField = Key('emailField');
  static const passwordField = Key('passwordField');
  static const loginButton = Key('loginButton');
  static const loginErrorText = Key('loginErrorText');
  // 메모
  static const syncStatusText = Key('syncStatusText');
  static const searchField = Key('searchField');
  static const emptyText = Key('emptyText');
  static const errorText = Key('errorText');
  static const addNoteButton = Key('addNoteButton');
  static const logoutButton = Key('logoutButton');
  static const noteTitleField = Key('noteTitleField');
  static const noteBodyField = Key('noteBodyField');
  static const noteSaveButton = Key('noteSaveButton');
  static Key noteTile(int id) => Key('noteTile_$id');
  static Key deleteNoteButton(int id) => Key('deleteNote_$id');
}
