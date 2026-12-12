#!/usr/bin/env bash
# 오픈 시각 시험. db02 에서 실행. 실행 전에 db primary 에서 jarion-reset 을 해 둔다.
# 사용법: bash rush.sh <이름표>
set -uo pipefail
LABEL=${1:?이름표}
HERE=$(dirname "$(readlink -f "$0")")
cd /opt/jarion/tests || exit 1
echo; echo "######## open-rush / $LABEL ########"
./run.sh open-rush "$LABEL" > /dev/null 2>&1
bash "$HERE/summary.sh" "open-rush-$LABEL"
bash "$HERE/cpu.sh" 2
