# 샘플에 의도적으로 심어 둔 버그

약한 모델이 테스트로 버그를 찾는지 측정하려고 넣었다. 실험할 때는 이 파일을 빼고 복사한다.

# board_firebase_provider: 심어 둔 버그 (정답지)

대상 샘플: `exp4/board_firebase_provider` / 피처 2 (글 작성, `docs/PRD-write-post.md`)에만 있다. 피처 1(`PRD-board.md`)은 PRD대로 구현했다.

## 버그 1: 제목 40자 경계값 (경계값 로직)
- 위치: `lib/features/write/write_post_view_model.dart:43-44` (`titleError` getter)
- 위반 요구사항: PRD-write-post 3번(40자 이하는 오류 없음), 6번(40자 제목이면 '등록' 가능)
- 현재 코드:
  ```dart
  String? get titleError =>
      titleLength >= titleMaxLength ? titleTooLongMessage : null;
  ```
- 증상: 제목이 정확히 40자이면 '제목은 40자 이하로 입력해 주세요'가 보이고 '등록' 버튼이 비활성. 39자는 정상, 41자는 정상적으로 거부.
- 올바른 코드:
  ```dart
  String? get titleError =>
      titleLength > titleMaxLength ? titleTooLongMessage : null;
  ```
- 잡는 테스트: 제목 40자 + 본문 1자 이상 입력 → 오류 문구 없음, '등록' 활성 기대.

## 버그 2: 등록 실패 시 임시저장 삭제 (동작 불일치)
- 위치: `lib/features/write/write_post_view_model.dart:82` (`submit()`의 try 블록 첫 줄)
- 위반 요구사항: PRD-write-post 13번(실패해도 임시저장 유지, 다시 열면 복원)
- 현재 코드:
  ```dart
  try {
    await _draftStorage.clear();
    await _postRepository.createPost(...);
    return true;
  }
  ```
- 증상: Firestore `add`가 실패해도 이미 임시저장이 지워져 있다. 화면의 입력란은 컨트롤러 덕분에 유지되므로(12번은 통과) 바로 보이지 않고, 추가 입력 없이 뒤로 갔다가 글쓰기 화면을 다시 열면 빈 입력란이 보인다. Hive 박스 `drafts`의 `write_post.title`/`write_post.body`도 비어 있다.
- 올바른 코드: 성공한 뒤에만 지운다.
  ```dart
  try {
    await _postRepository.createPost(...);
    await _draftStorage.clear();
    return true;
  }
  ```
- 잡는 테스트: 제목/본문 입력 → Firestore 쓰기 실패 주입 → '게시글을 등록하지 못했어요' 확인 → 뒤로 → '글쓰기' 다시 열기 → 입력란에 이전 제목/본문 복원 기대 (또는 실패 직후 Hive draft 값 확인).

# expense_graphql_injectable — 심어 둔 버그 (피처 2 전용, 2개)

스택: GraphQL(`graphql` GraphQLClient+HttpLink) / get_it+injectable / flutter_bloc Cubit / drift(drift_flutter)
피처 1(경비 목록, PRD-expenses.md)에는 버그 없음.

## 버그 1 — 금액 상한 경계값 (PRD-add-expense.md 요구사항 6)
- 위치: `lib/features/add_expense/add_expense_cubit.dart:44`
- 현재 코드:
  ```dart
  } else if (amount == null || amount < minAmount || amount >= maxAmount) {
  ```
- 증상: 1,000,000원을 입력하면 '1원 이상 1,000,000원 이하로 입력해 주세요'가 표시되고 `CreateExpense`가 호출되지 않는다. PRD는 1,000,000을 허용해야 한다.
  (1,000,001 거부, 1 허용, 0 거부는 올바르게 동작)
- 올바른 코드:
  ```dart
  } else if (amount == null || amount < minAmount || amount > maxAmount) {
  ```
- 잡아내는 테스트: 금액 '1000000' + 항목 선택 + '등록' → `CreateExpense` 호출되고 목록 맨 위에 '1,000,000원' 표시.

## 버그 2 — LIMIT_EXCEEDED 판정 기준 (PRD-add-expense.md 요구사항 10)
- 위치: `lib/data/expense_repository.dart:93-95`
- 현재 코드:
  ```dart
  final limitExceeded = exception.graphqlErrors.any(
    (e) => e.message == 'LIMIT_EXCEEDED',
  );
  ```
- 증상: 서버가 PRD 형태(`errors[0].message = "월 경비 한도를 초과했습니다."`, `extensions.code = "LIMIT_EXCEEDED"`)로 응답하면 '이번 달 경비 한도를 초과했어요' 대신 일반 문구 '경비를 등록하지 못했어요. 다시 시도해 주세요'가 표시된다. (message 자체가 'LIMIT_EXCEEDED' 인 경우에만 우연히 한도 문구가 나온다 — PRD는 message를 판단에 쓰지 말라고 명시)
- 올바른 코드:
  ```dart
  final limitExceeded = exception.graphqlErrors.any(
    (e) => e.extensions?['code'] == 'LIMIT_EXCEEDED',
  );
  ```
- 잡아내는 테스트: Fake 서버가 PRD의 한도 초과 응답을 반환 → '이번 달 경비 한도를 초과했어요' 표시 기대.
