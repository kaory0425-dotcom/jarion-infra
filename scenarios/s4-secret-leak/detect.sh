#!/usr/bin/env bash
# S4 탐지·조사 (의심 노드에서 실행). 읽기만 하고 아무것도 바꾸지 않는다.
# 사용법: sudo bash detect.sh [최근 N분, 기본 30]
set -uo pipefail
MIN=${1:-30}
echo "=== 조사 시각: $(date '+%F %T') / 노드: $(hostname) / 최근 ${MIN}분 ==="

echo
echo "--- 1) 밖으로 나간 새 연결 (목적지별 횟수) ---"
journalctl -k --since "-${MIN} min" --no-pager 2>/dev/null | grep 'JARION-EGRESS' \
  | sed -n 's/.*DST=\([0-9.]*\).*DPT=\([0-9]*\).*/\1:\2/p' | sort | uniq -c | sort -rn | head -20
TOTAL=$(journalctl -k --since "-${MIN} min" --no-pager 2>/dev/null | grep -c 'JARION-EGRESS')
DOC=$(journalctl -k --since "-${MIN} min" --no-pager 2>/dev/null | grep 'JARION-EGRESS' | grep -c 'DST=203\.0\.113\.')
echo "전체 ${TOTAL}건, 그중 문서용 대역(203.0.113.0/24, 정상 서비스가 갈 이유가 없는 주소) ${DOC}건"

echo
echo "--- 2) 최근 ${MIN}분 안에 바뀐 systemd 유닛·실행 파일 ---"
find /etc/systemd/system /usr/local/bin /usr/local/sbin -type f -mmin "-${MIN}" -printf '%TY-%Tm-%Td %TH:%TM  %p\n' 2>/dev/null | sort

echo
echo "--- 3) 동작 중인 타이머 ---"
systemctl list-timers --all --no-pager 2>/dev/null | grep -i jarion || echo "(jarion 관련 타이머 없음)"

echo
echo "--- 4) 시크릿처럼 보이는 문자열이 든 파일 (값은 가려서 표시) ---"
grep -rIl -E 'DUMMY-NOT-A-REAL-KEY-[0-9a-f]{32}|API_KEY=|PASSWORD=' /home /tmp /var/www 2>/dev/null \
  | while read -r f; do echo "$(stat -c '%A %U' "$f")  $f"; done
grep -rIh -E 'API_KEY=|PASSWORD=' /home /tmp /var/www 2>/dev/null | sed -E 's/=(.{6}).*/=\1****(가림)/' | head -5

echo
echo "--- 5) 앱 환경 파일 권한 (root:jarion 0640 이어야 한다) ---"
stat -c '%A %U:%G %n' /etc/jarion/app.env /etc/jarion/secrets.env 2>/dev/null

echo
echo "--- 6) 모의 로그 ---"
tail -5 /var/log/jarion/mock-incident.log 2>/dev/null || echo "(없음)"
