#!/usr/bin/env bash
# 사용: tool/ci/patrol_guard.sh <patrol test 출력 로그>
# Patrol이 성공으로 끝나도 테스트가 0개 실행됐으면 실패로 처리한다.
set -euo pipefail
log="${1:?patrol 출력 로그 경로}"
total=$(grep -oE 'Total: [0-9]+' "$log" | tail -1 | grep -oE '[0-9]+' || echo 0)
if [ "${total:-0}" -lt 1 ]; then
  echo "FAIL: Patrol이 테스트를 0개 실행했다 (Total: ${total:-0})" >&2
  exit 1
fi
echo "OK: Patrol Total: $total"
