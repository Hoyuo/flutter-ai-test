import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../data/auth_repository.dart';
import '../../data/post_repository.dart';
import '../write/write_post_screen.dart';
import 'post_list_view_model.dart';

class PostListScreen extends StatelessWidget {
  const PostListScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (context) => PostListViewModel(
        postRepository: context.read<PostRepository>(),
        authRepository: context.read<AuthRepository>(),
      ),
      child: const _PostListView(),
    );
  }
}

class _PostListView extends StatelessWidget {
  const _PostListView();

  static final _dateFormat = DateFormat('yyyy.MM.dd HH:mm');

  @override
  Widget build(BuildContext context) {
    final viewModel = context.watch<PostListViewModel>();

    return Scaffold(
      appBar: AppBar(
        title: const Text('게시판'),
        actions: [
          TextButton(
            key: const Key('logout_button'),
            onPressed: viewModel.signOut,
            child: const Text('로그아웃'),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('write_post_button'),
        onPressed: () => Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => const WritePostScreen()),
        ),
        icon: const Icon(Icons.edit),
        label: const Text('글쓰기'),
      ),
      body: switch (viewModel.status) {
        PostListStatus.loading => const Center(
          child: CircularProgressIndicator(),
        ),
        PostListStatus.error => const Center(child: Text('게시글을 불러오지 못했어요')),
        PostListStatus.loaded when viewModel.posts.isEmpty => const Center(
          child: Text('아직 게시글이 없어요'),
        ),
        PostListStatus.loaded => ListView.separated(
          itemCount: viewModel.posts.length,
          separatorBuilder: (_, _) => const Divider(height: 1),
          itemBuilder: (context, index) {
            final post = viewModel.posts[index];
            return ListTile(
              key: Key('post_${post.id}'),
              title: Text(post.title),
              subtitle: Text(
                '${post.authorEmail} · ${_dateFormat.format(post.createdAt)}',
              ),
            );
          },
        ),
      },
    );
  }
}
