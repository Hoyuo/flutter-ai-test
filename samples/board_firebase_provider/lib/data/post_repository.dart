import 'package:cloud_firestore/cloud_firestore.dart';

import 'post.dart';

abstract class PostRepository {
  Stream<List<Post>> watchPosts();

  Future<void> createPost({
    required String title,
    required String body,
    required String authorId,
    required String authorEmail,
  });
}

class FirestorePostRepository implements PostRepository {
  FirestorePostRepository(this._firestore);

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> get _posts =>
      _firestore.collection('posts');

  @override
  Stream<List<Post>> watchPosts() {
    return _posts
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((snapshot) => snapshot.docs.map(Post.fromSnapshot).toList());
  }

  @override
  Future<void> createPost({
    required String title,
    required String body,
    required String authorId,
    required String authorEmail,
  }) async {
    await _posts.add({
      'title': title,
      'body': body,
      'authorId': authorId,
      'authorEmail': authorEmail,
      'createdAt': FieldValue.serverTimestamp(),
    });
  }
}
