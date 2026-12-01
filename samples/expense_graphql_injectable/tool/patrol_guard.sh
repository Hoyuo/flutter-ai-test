#!/bin/sh
# CI 가드. 사용: tool/patrol_guard.sh   (patrol test ... 출력을 파이프로 받는다)
#   patrol test -d <device> 2>&1 | tee /tmp/patrol.log; tool/patrol_guard.sh /tmp/patrol.log
# 1) Total: 0 은 실패  2) 테스트 이름에 쉼표가 있으면 실패(Orchestrator가 이름을 쪼개 0개로 실행)
set -e
log="${1:-/dev/stdin}"
if [ "$log" != "/dev/stdin" ]; then
  total=$(grep -a "Total:" "$log" | tail -1 | sed 's/[^0-9]*\([0-9][0-9]*\).*/\1/')
  if [ -z "$total" ] || [ "$total" -eq 0 ]; then echo "FAIL: Patrol Total: 0 (또는 없음)"; exit 1; fi
fi
if grep -rnE "patrol(Widget)?Test\('[^']*," patrol_test test; then
  echo "FAIL: 테스트 이름에 쉼표가 있다"; exit 1
fi
echo "OK"
