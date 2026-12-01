import 'package:dio/dio.dart';
import 'package:get_it/get_it.dart';

import 'core/auth_interceptor.dart';
import 'core/auth_session.dart';
import 'features/attendance/attendance_repository.dart';
import 'features/auth/auth_repository.dart';

final getIt = GetIt.instance;

/// [httpAdapter]를 넘기면 Dio의 네트워크 계층만 교체된다 (테스트용).
/// 인터셉터, 직렬화, Repository는 실제 코드가 그대로 쓰인다.
Future<void> configureDependencies({HttpClientAdapter? httpAdapter}) async {
  await getIt.reset();

  final session = AuthSession();

  final dio = Dio(
    BaseOptions(
      baseUrl: const String.fromEnvironment(
        'API_BASE_URL',
        defaultValue: 'https://api.example.com',
      ),
    ),
  );
  if (httpAdapter != null) dio.httpClientAdapter = httpAdapter;
  dio.interceptors.add(AuthInterceptor(session));

  getIt
    ..registerSingleton<AuthSession>(session)
    ..registerSingleton<Dio>(dio)
    ..registerLazySingleton(() => AuthRepository(getIt<Dio>()))
    ..registerLazySingleton(() => AttendanceRepository(getIt<Dio>()));
}
