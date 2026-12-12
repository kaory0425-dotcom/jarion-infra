#!/usr/bin/env bash
# S4 보안 사고 재현 (app02 에서 실행). 본인 환경 안에서만, 가짜 값으로만 재현한다.
#
# 만드는 것
#   1) 더미 시크릿: 실제 키가 아닌 가짜 문자열을 "실수로 남긴 디버그 폴더"에 넣는다
#   2) 비정상 외부 통신: 20초마다 문서용 주소(203.0.113.10, RFC 5737)로 접속을 시도하는 타이머
#      이 주소는 어디에도 연결되지 않는 예약 대역이라 실제 시스템에 닿지 않는다
#   3) 모의 로그: /var/log/jarion/mock-incident.log
#
# 사용법: sudo bash plant.sh
set -euo pipefail
[ "$(id -u)" = "0" ] || { echo "sudo 로 실행한다" >&2; exit 1; }

DUMMY="DUMMY-NOT-A-REAL-KEY-$(head -c 16 /dev/urandom | od -An -tx1 | tr -d ' \n')"
NOTE_DIR=/home/ubuntu/debug-notes
install -d -o ubuntu -g ubuntu "$NOTE_DIR"
cat > "$NOTE_DIR/env-backup.txt" <<TXT
# 디버깅하다가 남긴 메모 (재현용 가짜 파일)
JARION_PARTNER_API_KEY=${DUMMY}
TXT
chown ubuntu:ubuntu "$NOTE_DIR/env-backup.txt"
chmod 0644 "$NOTE_DIR/env-backup.txt"

cat > /usr/local/bin/jarion-sync <<'SH'
#!/usr/bin/env bash
# 재현용 스크립트: 밖으로 접속을 시도만 한다. 아무 데이터도 보내지 않는다.
timeout 3 bash -c 'exec 3<>/dev/tcp/203.0.113.10/443' 2>/dev/null || true
SH
chmod 0755 /usr/local/bin/jarion-sync

cat > /etc/systemd/system/jarion-sync.service <<'UNIT'
[Unit]
Description=sync helper (S4 scenario mock beacon)

[Service]
Type=oneshot
ExecStart=/usr/local/bin/jarion-sync
UNIT
cat > /etc/systemd/system/jarion-sync.timer <<'UNIT'
[Unit]
Description=sync helper timer (S4 scenario mock beacon)

[Timer]
OnBootSec=20
OnUnitActiveSec=20
AccuracySec=1

[Install]
WantedBy=timers.target
UNIT
systemctl daemon-reload
systemctl enable --now jarion-sync.timer >/dev/null

install -d /var/log/jarion
{
  echo "$(date '+%F %T') MOCK app02 sshd: Accepted publickey for ubuntu from 10.8.0.99 port 51022"
  echo "$(date '+%F %T') MOCK app02 sudo: ubuntu : COMMAND=/usr/bin/cp /etc/jarion/app.env /home/ubuntu/debug-notes/"
  echo "$(date '+%F %T') MOCK app02 systemd: Created unit jarion-sync.timer"
} >> /var/log/jarion/mock-incident.log

echo "$(date '+%F %T') 재현 상태를 만들었다 (이 시각을 타임라인의 사고 시작 시각으로 적는다)"
echo "더미 시크릿 위치: $NOTE_DIR/env-backup.txt"
