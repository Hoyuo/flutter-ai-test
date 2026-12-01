import 'package:flutter/foundation.dart';

import '../../data/auth_repository.dart';
import '../../data/draft_storage.dart';
import '../../data/post_repository.dart';

class WritePostViewModel extends ChangeNotifier {
  WritePostViewModel({
    required this._postRepository,
    required this._authRepository,
    required this._draftStorage,
  }) {
    final draft = _draftStorage.load();
    if (draft != null) {
      _title = draft.title;
      _body = draft.body;
    }
  }

  final PostRepository _postRepository;
  final AuthRepository _authRepository;
  final DraftStorage _draftStorage;

  static const titleMaxLength = 40;
  static const bodyMaxLength = 500;
  static const titleTooLongMessage = '제목은 40자 이하로 입력해 주세요';
  static const bodyTooLongMessage = '본문은 500자 이하로 입력해 주세요';
  static const submitFailedMessage = '게시글을 등록하지 못했어요';

  String _title = '';
  String _body = '';
  bool _isSubmitting = false;
  String? _errorMessage;

  String get title => _title;
  String get body => _body;
  bool get isSubmitting => _isSubmitting;
  String? get errorMessage => _errorMessage;

  int get titleLength => _title.trim().length;
  int get bodyLength => _body.trim().length;

  String? get titleError =>
      titleLength >= titleMaxLength ? titleTooLongMessage : null;

  String? get bodyError =>
      bodyLength > bodyMaxLength ? bodyTooLongMessage : null;

  bool get canSubmit =>
      !_isSubmitting &&
      titleLength > 0 &&
      bodyLength > 0 &&
      titleError == null &&
      bodyError == null;

  void updateTitle(String value) {
    _title = value;
    notifyListeners();
    _saveDraft();
  }

  void updateBody(String value) {
    _body = value;
    notifyListeners();
    _saveDraft();
  }

  Future<void> _saveDraft() {
    return _draftStorage.save(PostDraft(title: _title, body: _body));
  }

  Future<bool> submit() async {
    if (!canSubmit) return false;
    final user = _authRepository.currentUser;
    if (user == null) return false;

    _isSubmitting = true;
    _errorMessage = null;
    notifyListeners();

    try {
      await _draftStorage.clear();
      await _postRepository.createPost(
        title: _title.trim(),
        body: _body.trim(),
        authorId: user.uid,
        authorEmail: user.email ?? '',
      );
      return true;
    } catch (_) {
      _errorMessage = submitFailedMessage;
      return false;
    } finally {
      _isSubmitting = false;
      notifyListeners();
    }
  }
}
