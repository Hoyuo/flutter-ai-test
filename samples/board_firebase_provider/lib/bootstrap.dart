import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:hive_ce_flutter/hive_flutter.dart';
import 'package:provider/provider.dart';

import 'app.dart';
import 'data/auth_repository.dart';
import 'data/draft_storage.dart';
import 'data/post_repository.dart';

/// 앱의 루트 위젯을 만든다. 인자를 주면 그 구현을 쓰고(테스트), 안 주면 운영 구현을 만든다.
/// 세 인자를 모두 주면 Firebase/Hive 초기화는 건너뛴다.
Future<Widget> bootstrap({
  AuthRepository? authRepository,
  PostRepository? postRepository,
  DraftStorage? draftStorage,
}) async {
  if (authRepository == null || postRepository == null) {
    await Firebase.initializeApp(
      options: const FirebaseOptions(
        apiKey: 'AIzaSyDummyKeyForLocalDevelopment000000',
        appId: '1:000000000000:android:0000000000000000000000',
        messagingSenderId: '000000000000',
        projectId: 'board-sample-dev',
        storageBucket: 'board-sample-dev.appspot.com',
        iosBundleId: 'com.example.boardFirebaseProvider',
      ),
    );
  }
  if (draftStorage == null) {
    await Hive.initFlutter();
    draftStorage = DraftStorage(
      await Hive.openBox<String>(DraftStorage.boxName),
    );
  }
  final auth = authRepository ?? FirebaseAuthRepository(FirebaseAuth.instance);
  final posts =
      postRepository ?? FirestorePostRepository(FirebaseFirestore.instance);
  final drafts = draftStorage;

  return MultiProvider(
    providers: [
      Provider<AuthRepository>.value(value: auth),
      Provider<PostRepository>.value(value: posts),
      Provider<DraftStorage>.value(value: drafts),
    ],
    child: const BoardApp(),
  );
}
