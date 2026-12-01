import 'dart:async';

import 'package:board_firebase_provider/data/post.dart';
import 'package:board_firebase_provider/data/post_repository.dart';

import 'fake_backend.dart';

Post fakePost(String id, String title, {DateTime? at, String author = 'lee@corp.com'}) =>
    Post(
      id: id,
      title: title,
      body: '$title 본문',
      authorEmail: author,
      createdAt: at ?? DateTime(2026, 12, 1, 9, 5),
    );

/// Firestore `posts` Fake. 상태는 필드, 서버 푸시는 [emit].
class FakePostRepository implements PostRepository {
  /// case1: 글이 [posts] 개 있음 (최신순으로 주어진다고 가정)
  FakePostRepository({List<Post> posts = const [], FakeClock? clock})
      : _posts = [...posts],
        _clock = clock ?? FakeClock(DateTime(2026, 12, 1, 10));

  /// case2: 목록을 불러오다 오류
  FakePostRepository.failing() : _posts = [], _clock = FakeClock(DateTime(2026, 12, 1, 10)), failWatch = true;

  /// case3: 글 등록이 실패
  FakePostRepository.createFails()
      : _posts = [],
        _clock = FakeClock(DateTime(2026, 12, 1, 10)),
        failCreate = true;

  final List<Post> _posts;
  final FakeClock _clock;
  bool failWatch = false;
  bool failCreate = false;

  List<Post> get posts => List.unmodifiable(_posts);
  int watchCalls = 0;
  final createCalls =
      <({String title, String body, String authorId, String authorEmail})>[];

  final _controller = StreamController<List<Post>>.broadcast();

  /// 다른 사람이 글을 쓴 것처럼 서버 푸시를 흉내 낸다.
  void emit(List<Post> posts) {
    _posts
      ..clear()
      ..addAll(posts);
    _controller.add(posts);
  }

  @override
  Stream<List<Post>> watchPosts() async* {
    watchCalls++;
    if (failWatch) throw Exception('firestore error');
    yield List.of(_posts);
    yield* _controller.stream;
  }

  @override
  Future<void> createPost({
    required String title,
    required String body,
    required String authorId,
    required String authorEmail,
  }) async {
    createCalls.add((title: title, body: body, authorId: authorId, authorEmail: authorEmail));
    if (failCreate) throw Exception('create failed');
    _posts.insert(
      0,
      Post(
        id: 'p${_posts.length + 1}',
        title: title,
        body: body,
        authorEmail: authorEmail,
        createdAt: _clock.now(),
      ),
    );
    _controller.add(List.of(_posts));
  }
}
