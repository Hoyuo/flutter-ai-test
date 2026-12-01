import 'dart:async';

import 'package:notes_retrofit_bloc/core/sync_service.dart';

/// 실시간 채널 Fake. 서버 푸시는 [emit] 으로 흉내 낸다.
class FakeSyncService implements SyncService {
  /// case1: 연결됨
  FakeSyncService() {
    _controller.add(SyncEvent.connected);
  }

  /// case2: 연결 실패 (오프라인)
  FakeSyncService.offline() {
    _controller.add(SyncEvent.disconnected);
  }

  final _controller = StreamController<SyncEvent>();
  int connectCalls = 0;

  void emit(SyncEvent event) => _controller.add(event);

  /// 서버가 note_changed 를 보낸 것처럼.
  void pushNoteChanged() => emit(SyncEvent.noteChanged);

  @override
  Stream<SyncEvent> connect() {
    connectCalls++;
    return _controller.stream;
  }
}
