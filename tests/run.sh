#!/usr/bin/env bash
# 부하 시험 실행 도우미. db02(운영 노드)의 /opt/jarion/tests 에서 실행한다.
# 결과 요약을 results/ 아래에 텍스트와 JSON 으로 남긴다.
#
# 사용법: ./run.sh <시험> <이름표> [k6 옵션...]
#   ./run.sh smoke check
#   ./run.sh read-ramp baseline -e PEAK=500
#   ./run.sh open-rush tuned -e READ_RATE=300 -e WRITE_RATE=50
#   ./run.sh steady s1-before -e RATE=50 -e DURATION=5m
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"

TEST=${1:?시험 이름(smoke, read-ramp, open-rush, steady)을 지정한다}
LABEL=${2:?이름표(예: baseline, tuned)를 지정한다}
shift 2

VIP=$(grep '^VIP=' /etc/jarion/node.env 2>/dev/null | cut -d'"' -f2 || true)
BASE_URL=${BASE_URL:-http://${VIP:-192.168.50.10}}
TS=$(date '+%Y%m%d-%H%M%S')
OUT="results/${TEST}-${LABEL}-${TS}"
mkdir -p results

echo "시험: ${TEST} / 이름표: ${LABEL} / 대상: ${BASE_URL}"
echo "시작: $(date '+%F %T')" | tee "${OUT}.txt"
set +e
k6 run --no-usage-report -e BASE_URL="${BASE_URL}" --summary-export "${OUT}.json" "$@" "${TEST}.js" 2>&1 | tee -a "${OUT}.txt"
RC=${PIPESTATUS[0]}
set -e
echo "종료: $(date '+%F %T') (k6 종료 코드 ${RC}. 0 = 목표 달성, 99 = 목표 미달)" | tee -a "${OUT}.txt"
echo "결과 파일: ${OUT}.txt, ${OUT}.json"
