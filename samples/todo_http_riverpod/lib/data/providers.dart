import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

const baseUrl = 'https://api.example.com';
const _tokenKey = 'accessToken';

class Todo {
  const Todo({required this.id, required this.title, required this.done});
  final int id;
  final String title;
  final bool done;

  factory Todo.fromJson(Map<String, dynamic> j) =>
      Todo(id: j['id'] as int, title: j['title'] as String, done: j['done'] as bool);
}

final sharedPreferencesProvider =
    Provider<SharedPreferences>((ref) => throw UnimplementedError());

final httpClientProvider = Provider<http.Client>((ref) {
  final c = http.Client();
  ref.onDispose(c.close);
  return c;
});

class AuthNotifier extends Notifier<String?> {
  @override
  String? build() => ref.read(sharedPreferencesProvider).getString(_tokenKey);

  /// 성공 시 null, 실패 시 에러 문구.
  Future<String?> login(String email, String password) async {
    try {
      final res = await ref.read(httpClientProvider).post(
            Uri.parse('$baseUrl/auth/login'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'email': email, 'password': password}),
          );
      if (res.statusCode == 401) return '이메일 또는 비밀번호가 올바르지 않아요';
      if (res.statusCode != 200) return '로그인에 실패했어요';
      final token = (jsonDecode(utf8.decode(res.bodyBytes)) as Map)['accessToken'] as String;
      await ref.read(sharedPreferencesProvider).setString(_tokenKey, token);
      state = token;
      return null;
    } catch (_) {
      return '로그인에 실패했어요';
    }
  }

  Future<void> logout() async {
    await ref.read(sharedPreferencesProvider).remove(_tokenKey);
    state = null;
  }
}

final authProvider = NotifierProvider<AuthNotifier, String?>(AuthNotifier.new);

class TodosNotifier extends AsyncNotifier<List<Todo>> {
  Map<String, String> get _headers => {
        'Authorization': 'Bearer ${ref.read(authProvider)}',
        'Content-Type': 'application/json',
      };
  http.Client get _client => ref.read(httpClientProvider);

  @override
  Future<List<Todo>> build() => _fetch();

  Future<List<Todo>> _fetch() async {
    final res = await _client.get(Uri.parse('$baseUrl/todos'), headers: _headers);
    if (res.statusCode != 200) throw Exception('GET /todos ${res.statusCode}');
    final list = jsonDecode(utf8.decode(res.bodyBytes)) as List;
    return list.map((e) => Todo.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<void> _run(Future<http.Response> Function() call, Set<int> ok) async {
    final res = await call();
    if (!ok.contains(res.statusCode)) {
      state = AsyncError(Exception('${res.statusCode}'), StackTrace.current);
      return;
    }
    state = AsyncData(await _fetch());
  }

  Future<void> add(String title) => _run(
        () => _client.post(Uri.parse('$baseUrl/todos'),
            headers: _headers, body: jsonEncode({'title': title})),
        {201},
      );

  Future<void> toggle(Todo t) => _run(
        () => _client.patch(Uri.parse('$baseUrl/todos/${t.id}'),
            headers: _headers, body: jsonEncode({'done': !t.done})),
        {200},
      );

  Future<void> remove(Todo t) => _run(
        () => _client.delete(Uri.parse('$baseUrl/todos/${t.id}'), headers: _headers),
        {204},
      );
}

final todosProvider = AsyncNotifierProvider<TodosNotifier, List<Todo>>(TodosNotifier.new);
