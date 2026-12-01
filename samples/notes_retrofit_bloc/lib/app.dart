import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'core/api_client.dart';
import 'core/auth_interceptor.dart';
import 'core/sync_service.dart';
import 'features/auth/auth_cubit.dart';
import 'features/auth/login_page.dart';
import 'features/notes/notes_page.dart';

/// runApp 전에 하는 초기화. main() 과 테스트가 같은 함수를 쓴다.
Future<Widget> bootstrap({
  HttpClientAdapter? httpAdapter,
  SyncService? sync,
}) async {
  final token = await const FlutterSecureStorage().read(key: tokenKey);
  return NotesApp(
    hasToken: token != null,
    httpAdapter: httpAdapter,
    sync: sync,
  );
}

class NotesApp extends StatelessWidget {
  const NotesApp({
    super.key,
    required this.hasToken,
    this.httpAdapter,
    this.sync,
  });
  final bool hasToken;
  final HttpClientAdapter? httpAdapter; // null 이면 운영용
  final SyncService? sync; // null 이면 운영용

  @override
  Widget build(BuildContext context) {
    return MultiRepositoryProvider(
      providers: [
        RepositoryProvider(create: (_) => const FlutterSecureStorage()),
        RepositoryProvider<SyncService>(
          create: (_) => sync ?? WebSocketSyncService(),
        ),
        RepositoryProvider(
          create: (c) => AuthInterceptor(c.read<FlutterSecureStorage>()),
        ),
        RepositoryProvider(
          create: (c) {
            final dio = Dio(BaseOptions(baseUrl: 'https://api.example.com'))
              ..interceptors.add(c.read<AuthInterceptor>());
            if (httpAdapter != null) dio.httpClientAdapter = httpAdapter!;
            return ApiClient(dio);
          },
        ),
      ],
      child: Builder(
        builder: (context) => BlocProvider(
          create: (c) => AuthCubit(
            api: c.read<ApiClient>(),
            storage: c.read<FlutterSecureStorage>(),
            unauthorized: c.read<AuthInterceptor>().unauthorized,
            hasToken: hasToken,
          ),
          child: MaterialApp(
            title: '메모',
            home: BlocBuilder<AuthCubit, AuthState>(
              builder: (context, state) => state.status == AuthStatus.loggedIn
                  ? const NotesPage()
                  : const LoginPage(),
            ),
          ),
        ),
      ),
    );
  }
}
