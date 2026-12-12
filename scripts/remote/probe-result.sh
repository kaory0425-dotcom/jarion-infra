#!/usr/bin/env bash
# 탐침 결과 요약을 보여 준다 (db02).
# 사용법: bash probe-result.sh <이름>
set -euo pipefail
NAME=${1:?이름}
cd /opt/jarion/tests/results
echo "--- 탐침 ${NAME} ---"
cat "${NAME}.out"
# 응답에 3초(타임아웃) 가까이 걸린 느린 요청 수도 센다
awk -F, 'NR > 1 { n++; if ($4 > 1000) slow++ } END { printf "1초 넘게 걸린 요청 : %d / %d\n", slow + 0, n }' "${NAME}.csv"
