import 'package:flutter_test/flutter_test.dart';
import 'package:patrol/patrol.dart';

import '../test_support/test_kit.dart';

void main() {
  patrolTest('[B6] E2E 사용자가 경비를 등록하면 목록에 보이고 다음 테스트에는 남지 않는다', ($) async {
    // Arrange
    final backend = FakeBackend([FakeExpenseApi()]);
    await $.pumpApp(backend: backend);
    expect($('5,000원'), findsNothing);

    // Act
    await $(K.addExpenseButton).tap();
    await $(K.amountField).enterText('5000');
    await $('기타').tap();
    await $(K.submitButton).tap();

    // Assert
    expect($('5,000원'), findsOneWidget);
    expect(backend.calls('POST /graphql'), 2);
  });
}
