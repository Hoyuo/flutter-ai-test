import 'package:drift/drift.dart';
import 'package:get_it/get_it.dart';
import 'package:http/http.dart' as http;
import 'package:injectable/injectable.dart';

import 'injection.config.dart';

final getIt = GetIt.instance;

/// 운영에서는 인자 없이 호출한다. 테스트는 [httpClient]/[dbExecutor]를 넘겨 전송 계층과
/// DB를 바꾼다. 넘긴 값은 생성된 `init()` 전에 먼저 등록되고, 모듈과 AppDatabase가 읽는다.
@InjectableInit()
void configureDependencies({
  http.Client? httpClient,
  QueryExecutor? dbExecutor,
}) {
  if (httpClient != null) getIt.registerSingleton<http.Client>(httpClient);
  if (dbExecutor != null) getIt.registerSingleton<QueryExecutor>(dbExecutor);
  getIt.init();
}
