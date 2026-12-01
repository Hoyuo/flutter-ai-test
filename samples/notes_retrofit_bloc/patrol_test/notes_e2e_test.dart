import 'package:flutter_test/flutter_test.dart';
import 'package:patrol/patrol.dart';

import '../test_support/test_kit.dart';

void main() {
  patrolTest('[E1] E2E 저장된 토큰으로 시작해 한글 메모를 추가하고 검색한 뒤 삭제하면 메모가 없어요가 표시된다', (
    $,
  ) async {
    // Arrange
    final api = FakeNotesApi.empty();
    final backend = FakeBackend([api]);
    await $.pumpApp(backend: backend, token: FakeNotesApi.validToken);
    expect($(K.emptyText).text, '메모가 없어요');

    // Act
    await $(K.addNoteButton).tap();
    await $(K.noteTitleField).enterText('병원 예약');
    await $(K.noteBodyField).enterText('금요일 오후 세 시');
    await $(K.noteSaveButton).tap();
    await $(K.searchField).enterText('병원');
    await $('병원 예약').waitUntilVisible();
    await $(K.deleteNoteButton(100)).tap();

    // Assert
    await $(K.emptyText).waitUntilVisible();
    expect($(K.emptyText).text, '메모가 없어요');
    expect(backend.last('GET /notes').query['query'], '병원');
    expect(backend.calls('DELETE /notes/100'), 1);
    expect(api.notes, isEmpty);
  });
}
