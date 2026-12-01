# HTTP가 아닌 외부 의존성

Firebase, WebSocket, gRPC, 결제·지도·소셜 로그인 SDK는 Dart에서 전송 계층을 바꿀 수 없다. `FakeBackend`로 가로채지 못한다.
이때는 경계를 한 칸 안쪽으로 옮겨 **앱의 Repository/Service 인터페이스**에서 Fake한다.

잃는 것을 분명히 안다: 인터페이스 아래(SDK 호출, 직렬화, 보안 규칙)는 테스트되지 않는다. 보고의 "확인 못 한 것"에 적는다.

## 방법

1. SDK를 직접 부르는 코드를 찾는다(`FirebaseAuth.instance`, `FirebaseFirestore.instance`, `WebSocketChannel.connect` 등). 위젯이나 Bloc에서 직접 부르면 먼저 Repository로 모은다.
2. Repository에 인터페이스를 둔다. 메서드는 앱이 실제로 쓰는 것만.
   - 입출력에 SDK 타입(`User`, `DocumentSnapshot`, `QuerySnapshot`, `Timestamp`)을 쓰지 않는다. 앱 모델(`AppUser`, `Post`, `DateTime`)로 바꾼다. Firebase `User`는 생성자가 없어 Fake가 만들 수 없다.
   - 에러는 SDK 예외를 그대로 써도 된다. `FirebaseAuthException(code: 'invalid-credential')`은 Fake에서 던질 수 있다.
   - 기존 구체 클래스 이름은 인터페이스가 가져가고 구현체를 `Firebase…`로 바꾼다. 호출부(`context.read<AuthRepository>()`)가 안 바뀐다.

   ```dart
   abstract class AuthRepository {          // 원래 구체 클래스 이름
     AppUser? get currentUser;
     Stream<AppUser?> authStateChanges();
     Future<void> signIn({required String email, required String password});
   }
   class FirebaseAuthRepository implements AuthRepository { ... }   // 기존 코드, User → AppUser 변환
   ```
3. `test_support/fake_<domain>_repository.dart`에 Fake를 만든다. HTTP Fake와 **같은 규칙**을 따른다.
   - 상태는 필드. 쓰기가 필드를 바꾸면 읽기가 바뀐 값을 준다.
   - 케이스는 named constructor.
   - 실시간 스트림(Firestore snapshots, WebSocket 메시지)은 `StreamController`로 만들고, 테스트가 `fake.emit(...)`으로 서버 푸시를 흉내 낸다.
   - 호출 기록(`calls`)을 남겨 Assert에서 쓴다.
4. `di.md`의 방식으로 주입한다.

WebSocket처럼 연결 상태와 메시지가 함께 오는 경우, 인터페이스는 이벤트 스트림 하나로 충분하다.

```dart
sealed class SyncEvent {}   // SyncConnected / SyncDisconnected / NoteChanged
abstract class SyncService {
  Stream<SyncEvent> get events;
  void dispose();
}
// 운영: WebSocketSyncService (연결, 재연결, JSON 파싱)  ← 테스트되지 않는 부분
// 테스트: FakeSyncService { void emit(SyncEvent e); }   ← 테스트가 서버 푸시를 흉내 낸다
```
5. `runApp` 전의 SDK 초기화(`Firebase.initializeApp`)는 테스트에서 건너뛸 수 있게 `bootstrap`으로 묶는다. 위젯 테스트에는 네이티브가 없어서 초기화가 실패한다.
   Firebase + provider 완성 예시(인자로 받은 Repository가 있으면 초기화 생략, `Provider<T>.value`): `di.md`의 "Repository/Service를 주입받는 경우".
   실시간 목록은 Fake의 `emit`으로 서버 푸시를 흉내 낸다.

   ```dart
   void emit(List<Post> posts) { _posts..clear()..addAll(posts); _controller.add(posts); }
   ```

한계(보고에 적는다): 인터페이스 아래의 Firestore 쿼리(정렬, 필터), `serverTimestamp`, 보안 규칙, 구현체 안에서 SDK 에러 코드를 바꾸는 매핑은 테스트되지 않는다.

## 대안 (참고)

- `fake_cloud_firestore`, `firebase_auth_mocks` 같은 패키지는 SDK 인스턴스 자체를 메모리 구현으로 바꾼다. 앱이 `FirebaseFirestore.instance` 대신 주입받은 인스턴스를 쓰고 있으면 Repository 코드까지 테스트할 수 있어 더 낫다. 쿼리 동작이 실제와 다른 부분이 있으므로 보고에 적는다.
- Firebase Emulator Suite는 실제 SDK를 쓰지만 별도 프로세스와 네트워크가 필요하다. 이 스킬의 범위(in-process) 밖이다.

## E2E에서만 실제로 다뤄야 하는 것

권한 팝업, 알림, 딥링크, 시스템 설정은 Fake하지 않고 Patrol의 네이티브 조작(`$.platform.mobile.*`)으로 실제 UI를 누른다.
결제·소셜 로그인의 네이티브 화면은 테스트 계정이 필요하고 불안정하다. 기본은 Repository에서 Fake하고, 실제 연동은 사람이 릴리스 전에 확인한다.
