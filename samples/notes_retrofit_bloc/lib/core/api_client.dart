import 'package:dio/dio.dart';
import 'package:retrofit/retrofit.dart';

import 'models.dart';

part 'api_client.g.dart';

@RestApi()
abstract class ApiClient {
  factory ApiClient(Dio dio, {String? baseUrl}) = _ApiClient;

  @POST('/auth/login')
  Future<LoginResponse> login(@Body() LoginRequest body);

  @GET('/notes')
  Future<List<Note>> getNotes(@Query('query') String? query);

  @POST('/notes')
  Future<void> createNote(@Body() NoteInput body);

  @PUT('/notes/{id}')
  Future<void> updateNote(@Path('id') int id, @Body() NoteInput body);

  @DELETE('/notes/{id}')
  Future<void> deleteNote(@Path('id') int id);
}
