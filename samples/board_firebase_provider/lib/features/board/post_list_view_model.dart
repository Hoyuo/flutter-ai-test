import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../data/auth_repository.dart';
import '../../data/post.dart';
import '../../data/post_repository.dart';

enum PostListStatus { loading, loaded, error }

class PostListViewModel extends ChangeNotifier {
  PostListViewModel({
    required this._postRepository,
    required this._authRepository,
  }) {
    _subscription = _postRepository.watchPosts().listen(
      (posts) {
        _posts = posts;
        _status = PostListStatus.loaded;
        notifyListeners();
      },
      onError: (Object _) {
        _status = PostListStatus.error;
        notifyListeners();
      },
    );
  }

  final PostRepository _postRepository;
  final AuthRepository _authRepository;
  StreamSubscription<List<Post>>? _subscription;

  PostListStatus _status = PostListStatus.loading;
  List<Post> _posts = const [];

  PostListStatus get status => _status;
  List<Post> get posts => _posts;

  Future<void> signOut() => _authRepository.signOut();

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }
}
