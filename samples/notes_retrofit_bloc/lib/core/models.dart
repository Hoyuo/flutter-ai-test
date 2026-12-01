import 'package:json_annotation/json_annotation.dart';

part 'models.g.dart';

@JsonSerializable()
class LoginRequest {
  LoginRequest({required this.email, required this.password});
  final String email;
  final String password;
  factory LoginRequest.fromJson(Map<String, dynamic> json) =>
      _$LoginRequestFromJson(json);
  Map<String, dynamic> toJson() => _$LoginRequestToJson(this);
}

@JsonSerializable()
class LoginResponse {
  LoginResponse({required this.accessToken});
  final String accessToken;
  factory LoginResponse.fromJson(Map<String, dynamic> json) =>
      _$LoginResponseFromJson(json);
  Map<String, dynamic> toJson() => _$LoginResponseToJson(this);
}

@JsonSerializable()
class Note {
  Note({required this.id, required this.title, required this.body});
  final int id;
  final String title;
  final String body;
  factory Note.fromJson(Map<String, dynamic> json) => _$NoteFromJson(json);
  Map<String, dynamic> toJson() => _$NoteToJson(this);
}

@JsonSerializable()
class NoteInput {
  NoteInput({required this.title, required this.body});
  final String title;
  final String body;
  factory NoteInput.fromJson(Map<String, dynamic> json) =>
      _$NoteInputFromJson(json);
  Map<String, dynamic> toJson() => _$NoteInputToJson(this);
}
