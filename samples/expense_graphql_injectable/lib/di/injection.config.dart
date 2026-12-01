// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format width=80

// **************************************************************************
// InjectableConfigGenerator
// **************************************************************************

// ignore_for_file: type=lint
// coverage:ignore-file

// ignore_for_file: no_leading_underscores_for_library_prefixes

import 'package:expense_graphql_injectable/data/app_database.dart' as _i807;
import 'package:expense_graphql_injectable/data/expense_repository.dart'
    as _i123;
import 'package:expense_graphql_injectable/di/app_module.dart' as _i229;
import 'package:expense_graphql_injectable/features/add_expense/add_expense_cubit.dart'
    as _i695;
import 'package:expense_graphql_injectable/features/expenses/expense_list_cubit.dart'
    as _i346;
import 'package:get_it/get_it.dart' as _i174;
import 'package:graphql/client.dart' as _i763;
import 'package:injectable/injectable.dart' as _i526;

extension GetItInjectableX on _i174.GetIt {
  // initializes the registration of main-scope dependencies inside of GetIt
  _i174.GetIt init({
    String? environment,
    _i526.EnvironmentFilter? environmentFilter,
  }) {
    final gh = _i526.GetItHelper(this, environment, environmentFilter);
    final appModule = _$AppModule();
    gh.lazySingleton<_i807.AppDatabase>(() => _i807.AppDatabase());
    gh.lazySingleton<_i763.GraphQLClient>(() => appModule.graphQLClient);
    gh.lazySingleton<_i123.ExpenseRepository>(
      () => _i123.ExpenseRepository(
        gh<_i763.GraphQLClient>(),
        gh<_i807.AppDatabase>(),
      ),
    );
    gh.factory<_i695.AddExpenseCubit>(
      () => _i695.AddExpenseCubit(gh<_i123.ExpenseRepository>()),
    );
    gh.factory<_i346.ExpenseListCubit>(
      () => _i346.ExpenseListCubit(gh<_i123.ExpenseRepository>()),
    );
    return this;
  }
}

class _$AppModule extends _i229.AppModule {}
