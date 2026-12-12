#!/usr/bin/env bash
# 최근 N분 동안 서버별 최고 CPU 사용률(%)을 출력한다. db02 에서 실행.
# 사용법: bash cpu.sh [분, 기본 5]
set -euo pipefail
MIN=${1:-5}
echo "--- 서버별 최고 CPU 사용률, 최근 ${MIN}분 ($(date '+%F %T')) ---"
curl -s http://127.0.0.1:9090/api/v1/query \
  --data-urlencode "query=max_over_time((1 - avg by (node) (rate(node_cpu_seconds_total{mode=\"idle\"}[30s])))[${MIN}m:10s])" \
  | python3 -c "
import sys, json
rows = sorted(json.load(sys.stdin)['data']['result'], key=lambda r: r['metric']['node'])
for r in rows:
    print(f\"  {r['metric']['node']}: {float(r['value'][1]) * 100:.1f}%\")
"
