#!/usr/bin/env bash
# S4 제거 (의심 노드에서 실행). 재현용 타이머·스크립트·더미 시크릿 파일을 지운다.
# 증거를 먼저 확보(detect.sh 출력 저장)한 뒤 실행한다.
# 사용법: sudo bash cleanup.sh
set -euo pipefail
[ "$(id -u)" = "0" ] || { echo "sudo 로 실행한다" >&2; exit 1; }

echo "$(date '+%F %T') 제거 시작"
systemctl disable --now jarion-sync.timer 2>/dev/null || true
systemctl stop jarion-sync.service 2>/dev/null || true
rm -f /etc/systemd/system/jarion-sync.timer /etc/systemd/system/jarion-sync.service /usr/local/bin/jarion-sync
systemctl daemon-reload
rm -rf /home/ubuntu/debug-notes
echo "$(date '+%F %T') MOCK $(hostname) responder: removed jarion-sync units and debug-notes" >> /var/log/jarion/mock-incident.log
echo "$(date '+%F %T') 제거 완료"
systemctl list-timers --all --no-pager | grep -i jarion-sync || echo "jarion-sync 타이머 없음 (정상)"
