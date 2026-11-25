import 'package:flutter/material.dart';

import 'features/attendance/attendance_page.dart';

class App extends StatelessWidget {
  const App({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Attendance',
        theme: ThemeData(colorSchemeSeed: Colors.indigo),
        home: const AttendancePage(),
      );
}
