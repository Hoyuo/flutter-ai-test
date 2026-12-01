import 'package:graphql/client.dart';
import 'package:http/http.dart' as http;
import 'package:injectable/injectable.dart';

import 'injection.dart';

const graphqlEndpoint = 'https://api.example.com/graphql';

@module
abstract class AppModule {
  @lazySingleton
  GraphQLClient get graphQLClient => GraphQLClient(
    link: HttpLink(
      graphqlEndpoint,
      httpClient: getIt.isRegistered<http.Client>()
          ? getIt<http.Client>()
          : null,
    ),
    cache: GraphQLCache(),
    defaultPolicies: DefaultPolicies(
      query: Policies(fetch: FetchPolicy.networkOnly),
      mutate: Policies(fetch: FetchPolicy.networkOnly),
    ),
  );
}
