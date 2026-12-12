#!/usr/bin/env bash
# 일정 부하(k6 steady)를 뒤에서 돌린다 (db02).
# 사용법: bash bg-steady.sh <이름표> <초당 요청> <기간> <경로>
set -euo pipefail
LABEL=${1:?이름표}; RATE=${2:?RATE}; DUR=${3:?기간}; TARGET=${4:-/}
cd /opt/jarion/tests
nohup ./run.sh steady "$LABEL" -e RATE="$RATE" -e DURATION="$DUR" -e TARGET="$TARGET" > /dev/null 2>&1 &
echo "$(date '+%F %T') 배경 부하 시작: ${LABEL} (${RATE} RPS, ${DUR}, ${TARGET})"
