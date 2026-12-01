import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/auth_repository.dart';
import '../../data/draft_storage.dart';
import '../../data/post_repository.dart';
import 'write_post_view_model.dart';

class WritePostScreen extends StatelessWidget {
  const WritePostScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (context) => WritePostViewModel(
        postRepository: context.read<PostRepository>(),
        authRepository: context.read<AuthRepository>(),
        draftStorage: context.read<DraftStorage>(),
      ),
      child: const _WritePostView(),
    );
  }
}

class _WritePostView extends StatefulWidget {
  const _WritePostView();

  @override
  State<_WritePostView> createState() => _WritePostViewState();
}

class _WritePostViewState extends State<_WritePostView> {
  late final TextEditingController _titleController;
  late final TextEditingController _bodyController;

  @override
  void initState() {
    super.initState();
    final viewModel = context.read<WritePostViewModel>();
    _titleController = TextEditingController(text: viewModel.title);
    _bodyController = TextEditingController(text: viewModel.body);
  }

  @override
  void dispose() {
    _titleController.dispose();
    _bodyController.dispose();
    super.dispose();
  }

  Future<void> _submit(WritePostViewModel viewModel) async {
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final succeeded = await viewModel.submit();
    if (!succeeded) return;
    navigator.pop();
    messenger.showSnackBar(const SnackBar(content: Text('게시글을 등록했어요')));
  }

  @override
  Widget build(BuildContext context) {
    final viewModel = context.watch<WritePostViewModel>();
    final errorMessage = viewModel.errorMessage;

    return Scaffold(
      appBar: AppBar(title: const Text('글쓰기')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextField(
              key: const Key('write_title'),
              controller: _titleController,
              decoration: InputDecoration(
                labelText: '제목',
                counterText:
                    '${viewModel.titleLength}/${WritePostViewModel.titleMaxLength}',
                errorText: viewModel.titleError,
              ),
              onChanged: viewModel.updateTitle,
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('write_body'),
              controller: _bodyController,
              decoration: InputDecoration(
                labelText: '본문',
                alignLabelWithHint: true,
                counterText:
                    '${viewModel.bodyLength}/${WritePostViewModel.bodyMaxLength}',
                errorText: viewModel.bodyError,
              ),
              minLines: 6,
              maxLines: 12,
              onChanged: viewModel.updateBody,
            ),
            const SizedBox(height: 24),
            if (errorMessage != null) ...[
              Text(
                errorMessage,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
              const SizedBox(height: 12),
            ],
            FilledButton(
              key: const Key('write_submit'),
              onPressed: viewModel.canSubmit ? () => _submit(viewModel) : null,
              child: const Text('등록'),
            ),
          ],
        ),
      ),
    );
  }
}
