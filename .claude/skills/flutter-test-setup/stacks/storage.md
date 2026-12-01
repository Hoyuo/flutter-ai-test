# 로컬 저장소

목표는 두 가지다: 테스트마다 **깨끗한 상태**로 시작하고, 시작 상태(저장된 토큰, 온보딩 완료 여부)를 **Arrange에서 지정**할 수 있다.
저장소는 대부분 플랫폼 채널이나 파일을 쓴다. 위젯 테스트에는 플랫폼이 없고, E2E에는 실제 플랫폼이 있다. 둘 다에서 도는 방법을 골라야 한다.

우선순위:
1. 앱이 저장소를 **인터페이스 뒤에** 두고 있으면(`TokenStorage` 등) 메모리 구현을 주입한다. 위젯 테스트와 E2E에서 똑같이 돈다. 가장 단순하다.
2. 인터페이스가 없으면 플러그인의 테스트용 구현을 쓴다(아래).
3. 둘 다 안 되면 인터페이스를 추출한다. 보통 메서드 3개(read/write/delete)다.

## 공통 주의

- `setMockInitialValues`류는 `@visibleForTesting`이다. `test_support/`는 `test/` 밖이라 analyzer가 `invalid_use_of_visible_for_testing_member` 경고를 낸다. 해당 줄 위에 `// ignore: invalid_use_of_visible_for_testing_member`를 붙인다.
- 저장 키 이름(`'accessToken'` 등)을 키트에 다시 적지 않는다. 앱의 키 상수를 공개(private이면 `@visibleForTesting`으로)해서 가져다 쓴다. 복제하면 앱이 키를 바꿀 때 테스트가 조용히 다른 상태에서 시작한다.
- 앱이 `runApp` 전에 저장소를 읽으면, 키트는 **저장소 시작 상태 설정 → bootstrap** 순서로 부른다: `di.md`의 "runApp 전에 초기화가 있는 앱".
- 저장된 값을 Assert할 때(로그아웃 후 토큰 삭제 등)는 앱과 같은 API로 읽는다. 위젯 테스트에서 플러그인의 비동기 호출이 끝나지 않으면 `await $.tester.runAsync(() => storage.read(...))`로 감싼다.

## shared_preferences

`SharedPreferences.setMockInitialValues({'token': 'abc'})`를 `pumpApp`에서 앱을 띄우기 전에 부른다. 위젯 테스트와 E2E 모두에서 메모리 저장소로 바뀐다.
`SharedPreferencesAsync`/`WithCache`(신형 API)를 쓰는 앱은 설치된 버전의 `shared_preferences_platform_interface`에 있는 in-memory 구현을 플랫폼 인스턴스로 설정한다. 소스에서 클래스 이름을 확인한다.

## flutter_secure_storage

`FlutterSecureStorage.setMockInitialValues({...})`가 있으면 그것을 쓴다(버전에서 확인). 없으면 1번 방식으로 `TokenStorage` 인터페이스를 주입한다.

## hive / isar / drift / sqflite

DB를 여는 곳이 주입 가능해야 한다. `di.md`의 방식으로 DB 인스턴스(또는 executor)를 넘긴다.
DB I/O는 진짜 비동기라 위젯 테스트의 가짜 시간에서 안 끝난다. 열기, 시드, 쓰기, close를 `tester.runAsync`로 감싼다.

### hive / hive_ce

`Hive.openBox<T>(이름, bytes: Uint8List(0))`는 디스크 없이 메모리 박스를 연다. `Hive.initFlutter()`도 필요 없다.
같은 이름이면 열린 박스를 재사용하므로 테스트마다 이름을 다르게 한다. 앱은 박스(또는 박스를 감싼 클래스)를 주입받는다.

```dart
var _boxSeq = 0;
// pumpApp 안
final box = await tester.runAsync(() => Hive.openBox<String>('drafts_test_${_boxSeq++}', bytes: Uint8List(0)));
addTearDown(() => tester.runAsync(box!.close));
if (draft.isNotEmpty) await tester.runAsync(() => box!.putAll(draft));   // 시작 상태
```

### drift

`QueryExecutor?`를 주입받는다. `NativeDatabase.memory()`는 호스트 위젯 테스트와 Android 기기 E2E 양쪽에서 동작을 확인했다.

```dart
// 앱
AppDatabase([QueryExecutor? executor]) : super(executor ?? driftDatabase(name: 'app'));
// 키트 (pumpApp 안)
// ignore: invalid_use_of_visible_for_testing_member
driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;   // 테스트마다 새 DB를 여는 것이 의도다
final db = AppDatabase(NativeDatabase.memory());
addTearDown(() => tester.runAsync(db.close));
if (cached.isNotEmpty) await tester.runAsync(() => db.replaceExpenses(cached));  // 캐시 시드는 pumpApp 인자로 받는다
```
injectable이면 `di.md`처럼 `QueryExecutor`를 `init()` 전에 등록하고 DB 생성자가 `getIt.isRegistered<QueryExecutor>()`일 때 쓰게 한다.

### isar / sqflite

- 위젯 테스트: sqflite는 `sqflite_common_ffi`의 `inMemoryDatabasePath`, isar는 테스트마다 새 임시 디렉터리.
- E2E: 실제 기기 저장소를 쓴다. Patrol의 `clearPackageData`가 **테스트 파일 간**에는 지워 주지만 같은 파일 안의 테스트 간에는 지우지 않는다. `pumpApp`에서 DB를 비우거나 테스트마다 다른 DB 이름을 쓴다.

## 격리 확인

값을 저장하는 테스트를 같은 파일에 두 번 넣는다. 두 번째 테스트가 첫 번째의 값을 보면 격리가 안 된 것이다.
