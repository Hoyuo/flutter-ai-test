import 'package:dio/dio.dart';

enum AttendanceStatus { beforeWork, working, offWork }

class AttendanceToday {
  AttendanceToday({required this.status, this.clockInAt});

  factory AttendanceToday.fromJson(Map<String, dynamic> json) =>
      AttendanceToday(
        status: switch (json['status']) {
          'BEFORE_WORK' => AttendanceStatus.beforeWork,
          'WORKING' => AttendanceStatus.working,
          'OFF_WORK' => AttendanceStatus.offWork,
          final s => throw FormatException('unknown status: $s'),
        },
        clockInAt: json['clockInAt'] == null
            ? null
            : DateTime.parse(json['clockInAt'] as String),
      );

  final AttendanceStatus status;
  final DateTime? clockInAt;
}

class AttendanceRepository {
  AttendanceRepository(this._dio);
  final Dio _dio;

  Future<AttendanceToday> today() async {
    final res = await _dio.get<Map<String, dynamic>>('/attendance/today');
    return AttendanceToday.fromJson(res.data!);
  }

  Future<void> clockIn() => _dio.post<void>('/attendance/clock-in');

  Future<void> clockOut() => _dio.post<void>('/attendance/clock-out');
}
