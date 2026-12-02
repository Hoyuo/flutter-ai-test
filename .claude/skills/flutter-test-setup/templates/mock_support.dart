// patrol_test/support/app.dart 로 복사한다. TODO(setup) 을 모두 채운다.
// 앱마다 다른 코드는 이 파일 하나다. 테스트는 이 파일만 import 한다.
import 'package:mock_server_flutter/mock_server_flutter.dart';
import 'package:patrol/patrol.dart';

// TODO(setup): 앱의 진입점과 의존성 설정을 import 한다.
// import 'package:my_app/app.dart';
// import 'package:my_app/di.dart';

// TODO(setup): 앱의 Key 상수 파일을 export 한다.
// export 'package:my_app/keys.dart';
export 'package:mock_server_flutter/mock_server_flutter.dart';

/// 테스트 시작 때 부른다. 이 티켓의 목만 쓰게 하고 서버 상태(시나리오, _sequence)를 처음으로 되돌린다.
/// [scenario] 를 주면 그 시나리오(`e2e/mocks/<티켓>/_scenarios/<이름>/`)에서 시작한다.
Future<void> useMock(String ticket, {String? scenario}) async {
  mock.useTicket(ticket);
  mockRequests.clear();
  await mock.reset();
  if (scenario != null) await mock.scenario(scenario);
}

/// 실제 앱을 목 서버에 연결해 띄운다.
/// TODO(setup): 시작 상태 인자를 앱에 맞게 정한다(예: 로그인한 역할). 없으면 인자를 지운다.
Future<void> pumpApp(PatrolIntegrationTester $, {String? signedInAs}) async {
  // TODO(setup): 이전 테스트가 남긴 앱 저장소(토큰, 설정)를 지운다.
  // Android 는 clearPackageData 로 지워지지만 iOS 는 지워지지 않는다.
  // 예: SharedPreferences.setMockInitialValues 가 아니라 실제 인스턴스의 clear():
  //   (await SharedPreferences.getInstance()).clear();

  // TODO(setup): 앱이 쓰는 Dio 를 목 서버 주소와 mockInterceptor() 로 만들게 한다.
  // await configureDependencies(baseUrl: mockBaseUrl.toString(), interceptors: [mockInterceptor()]);

  // TODO(setup): signedInAs 가 있으면 그 상태로 시작하게 저장소나 세션에 넣는다.

  // TODO(setup): 운영과 같은 루트 위젯을 띄운다.
  // await $.pumpWidgetAndSettle(const App());
}
