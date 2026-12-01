import 'package:flutter/widgets.dart';

/// 테스트가 찾는 위젯 Key. 값은 lib/ 화면의 `Key('...')` 문자열과 같아야 한다.
abstract final class K {
  static const loginEmail = Key('login_email');
  static const loginPassword = Key('login_password');
  static const loginSubmit = Key('login_submit');
  static const logoutButton = Key('logout_button');
  static const writePostButton = Key('write_post_button');
  static const writeTitle = Key('write_title');
  static const writeBody = Key('write_body');
  static const writeSubmit = Key('write_submit');
  static Key post(String id) => Key('post_$id');
}
