#!/usr/bin/env bash
# k6 결과 파일에서 핵심 수치만 뽑는다. db02 에서 실행.
# 사용법: bash summary.sh <결과 파일 접두어, 예: read-ramp-baseline>
set -euo pipefail
cd /opt/jarion/tests/results
for f in $(ls -1t "$1"-[0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9]-[0-9]*.txt 2>/dev/null | head -1); do
  echo "--- $f ---"
  grep -E "checks\.|dropped_iterations|errors\.|http_req_duration|name:|http_reqs|reserved_|rate_limited|종료" "$f" | sed 's/^[^a-zA-Z{종]*//'
done
