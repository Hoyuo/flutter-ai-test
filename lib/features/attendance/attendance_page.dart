import 'package:flutter/material.dart';

import '../../di.dart';
import '../../keys.dart';
import 'attendance_repository.dart';

class AttendancePage extends StatefulWidget {
  const AttendancePage({super.key});

  @override
  State<AttendancePage> createState() => _AttendancePageState();
}

class _AttendancePageState extends State<AttendancePage> {
  final _repo = getIt<AttendanceRepository>();
  AttendanceToday? _today;
  bool _busy = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final today = await _repo.today();
    if (!mounted) return;
    setState(() {
      _today = today;
      _busy = false;
    });
  }

  Future<void> _clockIn() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await _repo.clockIn();
    } catch (_) {
      _error = '출근 처리에 실패했어요';
    }
    await _load();
  }

  Future<void> _clockOut() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await _repo.clockOut();
    } catch (_) {
      _error = '퇴근 처리에 실패했어요';
    }
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final today = _today;
    return Scaffold(
      appBar: AppBar(title: const Text('출퇴근')),
      body: Center(
        child: today == null
            ? const CircularProgressIndicator(key: K.loading)
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    switch (today.status) {
                      AttendanceStatus.beforeWork => '출근 전',
                      AttendanceStatus.working => '근무 중',
                      AttendanceStatus.offWork => '퇴근',
                    },
                    key: K.attendanceStatusText,
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                  const SizedBox(height: 24),
                  FilledButton(
                    key: K.clockInButton,
                    onPressed:
                        !_busy && today.status == AttendanceStatus.beforeWork
                            ? _clockIn
                            : null,
                    child: const Text('출근하기'),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton(
                    onPressed:
                        !_busy && today.status != AttendanceStatus.offWork
                            ? _clockOut
                            : null,
                    child: const Text('퇴근하기'),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 16),
                    Text(
                      _error!,
                      key: K.clockInErrorText,
                      style: const TextStyle(color: Colors.red),
                    ),
                  ],
                ],
              ),
      ),
    );
  }
}
