# Todo (http + Riverpod) PRD

- 로그인: POST /auth/login {email,password} -> 200 {accessToken} / 401. 성공 시 shared_preferences 에 토큰 저장.
- 앱 시작: 토큰이 있으면 할 일 화면, 없으면 로그인 화면.
- 할 일 목록: GET /todos -> [{id,title,done}]. 비면 '할 일이 없어요'. 요청 실패 시 에러 문구.
- 추가: POST /todos {title} -> 201 {id,title,done}.
- 완료 토글: PATCH /todos/:id {done}.
- 삭제: DELETE /todos/:id -> 204.
- 모든 /todos 요청에 Authorization: Bearer <token>. 한글 제목 지원.
- 로그아웃: 토큰 삭제 후 로그인 화면.
