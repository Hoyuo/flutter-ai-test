import 'package:hive_ce/hive.dart';

class PostDraft {
  const PostDraft({required this.title, required this.body});

  final String title;
  final String body;
}

class DraftStorage {
  DraftStorage(this._box);

  static const boxName = 'drafts';
  static const _titleKey = 'write_post.title';
  static const _bodyKey = 'write_post.body';

  final Box<String> _box;

  PostDraft? load() {
    final title = _box.get(_titleKey);
    final body = _box.get(_bodyKey);
    if (title == null && body == null) return null;
    return PostDraft(title: title ?? '', body: body ?? '');
  }

  Future<void> save(PostDraft draft) async {
    await _box.putAll({_titleKey: draft.title, _bodyKey: draft.body});
  }

  Future<void> clear() async {
    await _box.deleteAll([_titleKey, _bodyKey]);
  }
}
