#!/usr/bin/env bash
# 가용성 탐침을 뒤에서 돌린다 (db02). 결과: results/<이름>.csv, results/<이름>.out
# 사용법: bash bg-probe.sh <이름> <초> <경로> [--write]
set -euo pipefail
NAME=${1:?이름}; SECS=${2:?초}; TARGET=${3:?경로}; EXTRA=${4:-}
cd /opt/jarion/tests
mkdir -p results
# shellcheck disable=SC2086
nohup python3 probe.py "http://192.168.50.10${TARGET}" "results/${NAME}.csv" --seconds "$SECS" --timeout 3 $EXTRA > "results/${NAME}.out" 2>&1 &
echo "$(date '+%F %T') 탐침 시작: ${NAME} (${SECS}초, ${TARGET} ${EXTRA})"
