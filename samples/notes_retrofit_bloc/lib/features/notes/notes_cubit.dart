import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/api_client.dart';
import '../../core/models.dart';
import '../../core/sync_service.dart';

enum NotesStatus { loading, loaded, error }

class NotesState {
  const NotesState({
    this.status = NotesStatus.loading,
    this.notes = const [],
    this.query = '',
    this.connected = false,
    this.error,
  });
  final NotesStatus status;
  final List<Note> notes;
  final String query;
  final bool connected;
  final String? error;

  NotesState copyWith({
    NotesStatus? status,
    List<Note>? notes,
    String? query,
    bool? connected,
    String? error,
  }) => NotesState(
    status: status ?? this.status,
    notes: notes ?? this.notes,
    query: query ?? this.query,
    connected: connected ?? this.connected,
    error: error,
  );
}

class NotesCubit extends Cubit<NotesState> {
  NotesCubit(this.api, SyncService sync) : super(const NotesState()) {
    load();
    _sub = sync.connect().listen((event) {
      switch (event) {
        case SyncEvent.connected:
          if (!isClosed)
            emit(state.copyWith(connected: true, error: state.error));
        case SyncEvent.disconnected:
          if (!isClosed)
            emit(state.copyWith(connected: false, error: state.error));
        case SyncEvent.noteChanged:
          load();
      }
    });
  }

  final ApiClient api;
  StreamSubscription<SyncEvent>? _sub;

  Future<void> load() async {
    try {
      final notes = await api.getNotes(
        state.query.isEmpty ? null : state.query,
      );
      if (!isClosed)
        emit(state.copyWith(status: NotesStatus.loaded, notes: notes));
    } on DioException {
      if (!isClosed) {
        emit(state.copyWith(status: NotesStatus.error, error: '메모를 불러오지 못했어요'));
      }
    }
  }

  Future<void> search(String query) {
    emit(state.copyWith(query: query, error: state.error));
    return load();
  }

  Future<void> add(String title, String body) =>
      _mutate(() => api.createNote(NoteInput(title: title, body: body)));

  Future<void> edit(int id, String title, String body) =>
      _mutate(() => api.updateNote(id, NoteInput(title: title, body: body)));

  Future<void> remove(int id) => _mutate(() => api.deleteNote(id));

  Future<void> _mutate(Future<void> Function() action) async {
    try {
      await action();
      await load();
    } on DioException {
      if (!isClosed) emit(state.copyWith(error: '요청에 실패했어요'));
    }
  }

  @override
  Future<void> close() {
    _sub?.cancel();
    return super.close();
  }
}
