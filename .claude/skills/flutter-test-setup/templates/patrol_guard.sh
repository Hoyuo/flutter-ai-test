#!/usr/bin/env bash
# CI 가드. 프로젝트 루트에서 실행한다.
#   set -o pipefail; patrol test -d <device> 2>&1 | tee patrol.log   # 종료 코드 0도 따로 본다
#   tool/patrol_guard.sh patrol.log
# 1) Total: 0 이거나 Successful 이 Total 과 다르면 실패 (patrol 은 실패해도 Failed: 0 으로 요약할 때가 있다)
# 2) 테스트 이름에 쉼표가 있으면 실패 (Android Orchestrator 가 이름을 쪼개 0개로 실행하고 성공으로 보고한다)
# 로그 없이 실행하면 2)만 검사한다.
set -u
fail=0

if [ $# -ge 1 ]; then
  log="$1"
  total=$(grep -aoE 'Total: [0-9]+' "$log" | tail -1 | grep -oE '[0-9]+' || true)
  ok=$(grep -aoE 'Successful: [0-9]+' "$log" | tail -1 | grep -oE '[0-9]+' || true)
  if [ -z "$total" ] || [ "$total" -eq 0 ]; then
    echo "FAIL: Patrol 이 테스트를 0개 실행했다 (Total: ${total:-없음})"
    fail=1
  elif [ "${ok:-0}" -ne "$total" ]; then
    echo "FAIL: Successful ${ok:-0} / Total $total"
    fail=1
  else
    echo "OK: Patrol Successful $ok / Total $total"
  fi
fi

# 작은따옴표 이름과 큰따옴표 이름, 이름이 다음 줄에 오는 경우 모두 잡는다.
dirs=""
for d in test patrol_test; do [ -d "$d" ] && dirs="$dirs $d"; done
if [ -n "$dirs" ]; then
  # shellcheck disable=SC2086
  hits=$(find $dirs -name '*.dart' -print0 | xargs -0 perl -0777 -ne \
    'while (/patrol(?:Widget)?Test\(\s*(\x27[^\x27]*,[^\x27]*\x27|"[^"]*,[^"]*")/g) { print "$ARGV: $1\n" }' || true)
  if [ -n "$hits" ]; then
    echo "FAIL: 테스트 이름에 쉼표(,)가 있다"
    echo "$hits"
    fail=1
  else
    echo "OK: 테스트 이름에 쉼표 없음"
  fi
fi

exit $fail
