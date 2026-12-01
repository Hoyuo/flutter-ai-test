#!/usr/bin/env bash
# 테스트 이름에 쉼표가 있으면 Android Orchestrator가 이름을 쪼개 0개로 실행한다.
if grep -rnE "patrol(Widget)?Test\('[^']*," test patrol_test 2>/dev/null; then
  echo "FAIL: 테스트 이름에 쉼표(,)가 있다" >&2
  exit 1
fi
echo "OK: 테스트 이름에 쉼표 없음"
