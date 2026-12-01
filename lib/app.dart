import 'package:flutter/material.dart';

import 'core/auth_session.dart';
import 'di.dart';
import 'features/attendance/attendance_page.dart';
import 'features/auth/login_page.dart';

class App extends StatelessWidget {
  const App({super.key});

  @override
  Widget build(BuildContext context) {
    final session = getIt<AuthSession>();
    return MaterialApp(
      title: 'Attendance',
      theme: ThemeData(colorSchemeSeed: Colors.indigo),
      // 세션이 바뀌면(로그인, 로그아웃, 토큰 만료) 화면이 따라 바뀐다.
      home: ListenableBuilder(
        listenable: session,
        builder: (context, _) =>
            session.isSignedIn ? const AttendancePage() : const LoginPage(),
      ),
    );
  }
}
