#!/usr/bin/env bash
# 최근 N분의 SLI(가용성 최저값, p95 최고값)와 발생한 경보를 출력한다 (db02).
# 사용법: bash sli.sh [분, 기본 5]
set -euo pipefail
MIN=${1:-5}
q() {
  curl -s http://127.0.0.1:9090/api/v1/query --data-urlencode "query=$1"
}
echo "--- SLI, 최근 ${MIN}분 ($(date '+%F %T')) ---"
q "min_over_time(jarion:availability:ratio_1m[${MIN}m])" | python3 -c "
import sys, json
r = json.load(sys.stdin)['data']['result']
print('  가용성(1분 창) 최저 :', f\"{float(r[0]['value'][1]) * 100:.3f}%\" if r else '자료 없음')"
q "avg_over_time(jarion:availability:ratio_1m[${MIN}m])" | python3 -c "
import sys, json
r = json.load(sys.stdin)['data']['result']
print('  가용성 평균        :', f\"{float(r[0]['value'][1]) * 100:.3f}%\" if r else '자료 없음')"
q "max_over_time(jarion:latency_p95_seconds:1m[${MIN}m])" | python3 -c "
import sys, json
r = json.load(sys.stdin)['data']['result']
print('  앱 p95 지연 최고   :', f\"{float(r[0]['value'][1]) * 1000:.1f} ms\" if r else '자료 없음')"
echo "--- 최근 ${MIN}분 동안 발생한 경보 ---"
q "max_over_time(ALERTS{alertstate=\"firing\"}[${MIN}m])" | python3 -c "
import sys, json
rows = json.load(sys.stdin)['data']['result']
if not rows:
    print('  (없음)')
for r in sorted(rows, key=lambda r: r['metric'].get('alertname', '')):
    m = r['metric']
    print('  ', m.get('alertname'), m.get('node', ''), m.get('severity', ''))"
