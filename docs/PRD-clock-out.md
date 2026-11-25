# PRD: 퇴근하기

## 배경
출근한 직원이 앱에서 퇴근을 기록할 수 있어야 한다.

## 요구사항
1. 출퇴근 화면에 '퇴근하기' 버튼을 추가한다.
2. '퇴근하기' 버튼은 **근무 중(WORKING)일 때만** 누를 수 있다. 출근 전이나 이미 퇴근한 상태에서는 비활성화한다.
3. 퇴근하기를 누르면 `POST /attendance/clock-out`을 호출하고, 성공하면 상태 표시가 '퇴근'으로 바뀐다.
4. 퇴근 요청이 실패하면 '퇴근 처리에 실패했어요' 문구를 보여주고 '근무 중' 상태를 유지한다.

## API
- `POST /attendance/clock-out`
  - 200: `{ "result": "OK" }` — 서버 상태가 OFF_WORK로 바뀌고 clockOutAt이 기록됨
  - 409: `{ "code": "NOT_WORKING" }` — 근무 중이 아닐 때
  - 500: `{ "code": "INTERNAL_ERROR" }`
- `GET /attendance/today` 응답에 `clockOutAt`(ISO8601, nullable) 필드 추가. status는 OFF_WORK.
