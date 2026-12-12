#!/usr/bin/env bash
# 성능 측정 묶음. db02 에서 실행.
# 사용법: bash perf.sh <이름표> <full|rest>
#   full: 500 / 2000 / 4000 RPS 조회 시험을 차례로 실행
#   rest: 4000 RPS 만 실행 (500, 2000 은 이미 한 경우)
set -uo pipefail
LABEL=${1:?이름표}
MODE=${2:-full}
HERE=$(dirname "$(readlink -f "$0")")
cd /opt/jarion/tests || exit 1

run() {  # run <시험> <이름표> <CPU 조회 분> [k6 옵션...]
  local test=$1 label=$2 min=$3; shift 3
  echo; echo "######## $test / $label / $* ########"
  ./run.sh "$test" "$label" "$@" > /dev/null 2>&1
  bash "$HERE/summary.sh" "$test-$label"
  bash "$HERE/cpu.sh" "$min"
  sleep 20
}

if [ "$MODE" = "full" ]; then
  run read-ramp "$LABEL" 7 -e PEAK=500
  run read-ramp "$LABEL-2000" 4 -e PEAK=2000 -e STEP=30s
fi
run read-ramp "$LABEL-4000" 3 -e PEAK=4000 -e STEP=20s
