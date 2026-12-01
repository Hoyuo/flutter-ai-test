import 'dart:async';
import 'dart:convert';

import 'package:web_socket_channel/web_socket_channel.dart';

enum SyncEvent { connected, disconnected, noteChanged }

/// 서버 푸시 채널. 테스트에서는 Fake 로 바꾼다.
abstract interface class SyncService {
  Stream<SyncEvent> connect();
}

class WebSocketSyncService implements SyncService {
  @override
  Stream<SyncEvent> connect() {
    late StreamController<SyncEvent> controller;
    WebSocketChannel? channel;
    StreamSubscription<dynamic>? sub;
    controller = StreamController<SyncEvent>(
      onListen: () {
        final ch = WebSocketChannel.connect(
          Uri.parse('wss://api.example.com/sync'),
        );
        channel = ch;
        ch.ready
            .then((_) {
              if (!controller.isClosed) controller.add(SyncEvent.connected);
            })
            .catchError((Object _) {
              if (!controller.isClosed) controller.add(SyncEvent.disconnected);
            });
        sub = ch.stream.listen(
          (message) {
            final data = jsonDecode(message as String);
            if (data is Map && data['type'] == 'note_changed') {
              controller.add(SyncEvent.noteChanged);
            }
          },
          onDone: () {
            if (!controller.isClosed) controller.add(SyncEvent.disconnected);
          },
          onError: (Object _) {
            if (!controller.isClosed) controller.add(SyncEvent.disconnected);
          },
        );
      },
      onCancel: () async {
        await sub?.cancel();
        await channel?.sink.close();
      },
    );
    return controller.stream;
  }
}
