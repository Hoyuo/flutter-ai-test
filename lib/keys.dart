import 'package:flutter/widgets.dart';

/// 테스트에서 쓰는 위젯 키. 문자열 대신 상수를 쓰면 없는 키는 컴파일 단계에서 막힌다.
abstract final class K {
  static const attendanceStatusText = Key('attendance_status_text');
  static const clockInButton = Key('clock_in_button');
  static const clockOutButton = Key('clock_out_button');
  static const clockInErrorText = Key('clock_in_error_text');
  static const loading = Key('loading');
  static const loginEmailField = Key('login_email_field');
  static const loginPasswordField = Key('login_password_field');
  static const loginButton = Key('login_button');
  static const loginErrorText = Key('login_error_text');
  static const logoutButton = Key('logout_button');
}
