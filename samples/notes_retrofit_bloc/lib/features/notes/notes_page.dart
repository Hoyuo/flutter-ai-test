import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/api_client.dart';
import '../../core/models.dart';
import '../../core/sync_service.dart';
import '../../keys.dart';
import '../auth/auth_cubit.dart';
import 'notes_cubit.dart';

class NotesPage extends StatelessWidget {
  const NotesPage({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (context) =>
          NotesCubit(context.read<ApiClient>(), context.read<SyncService>()),
      child: const _NotesView(),
    );
  }
}

class _NotesView extends StatelessWidget {
  const _NotesView();

  Future<void> _edit(BuildContext context, {Note? note}) async {
    final title = TextEditingController(text: note?.title);
    final body = TextEditingController(text: note?.body);
    final cubit = context.read<NotesCubit>();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(note == null ? '메모 추가' : '메모 수정'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              key: K.noteTitleField,
              controller: title,
              decoration: const InputDecoration(labelText: '제목'),
            ),
            TextField(
              key: K.noteBodyField,
              controller: body,
              decoration: const InputDecoration(labelText: '내용'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('취소'),
          ),
          TextButton(
            key: K.noteSaveButton,
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('저장'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    if (note == null) {
      await cubit.add(title.text, body.text);
    } else {
      await cubit.edit(note.id, title.text, body.text);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('메모'),
        actions: [
          IconButton(
            key: K.logoutButton,
            icon: const Icon(Icons.logout),
            tooltip: '로그아웃',
            onPressed: () => context.read<AuthCubit>().logout(),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        key: K.addNoteButton,
        onPressed: () => _edit(context),
        child: const Icon(Icons.add),
      ),
      body: BlocBuilder<NotesCubit, NotesState>(
        builder: (context, state) => Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(8),
              child: Text(
                key: K.syncStatusText,
                state.connected ? '실시간 연결됨' : '오프라인',
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: TextField(
                key: K.searchField,
                decoration: const InputDecoration(labelText: '검색'),
                onChanged: (v) => context.read<NotesCubit>().search(v),
              ),
            ),
            if (state.error != null)
              Text(
                state.error!,
                key: K.errorText,
                style: const TextStyle(color: Colors.red),
              ),
            Expanded(child: _body(context, state)),
          ],
        ),
      ),
    );
  }

  Widget _body(BuildContext context, NotesState state) {
    if (state.status == NotesStatus.loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (state.status == NotesStatus.loaded && state.notes.isEmpty) {
      return const Center(child: Text('메모가 없어요', key: K.emptyText));
    }
    return ListView(
      children: [
        for (final n in state.notes)
          ListTile(
            key: K.noteTile(n.id),
            title: Text(n.title),
            subtitle: Text(n.body),
            onTap: () => _edit(context, note: n),
            trailing: IconButton(
              key: K.deleteNoteButton(n.id),
              icon: const Icon(Icons.delete),
              tooltip: '삭제',
              onPressed: () => context.read<NotesCubit>().remove(n.id),
            ),
          ),
      ],
    );
  }
}
