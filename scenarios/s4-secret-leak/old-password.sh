#!/usr/bin/env bash
# 비밀번호 교체가 실제로 됐는지 확인한다 (앱 노드에서 실행). 비밀번호는 화면에 찍지 않는다.
# 사용법
#   sudo bash old-password.sh save    # 교체 전에: 지금 접속 정보를 root 만 읽는 곳에 보관
#   sudo bash old-password.sh check   # 교체 후에: 보관한 옛 접속 정보로 접속을 시도하고 보관본을 지운다
set -euo pipefail
[ "$(id -u)" = "0" ] || { echo "sudo 로 실행한다" >&2; exit 1; }
KEEP=/root/jarion-old.env

try_connect() {
  python3 - "$1" <<'PY'
import sys
import psycopg2

dsn = [l.split("=", 1)[1].strip() for l in open(sys.argv[1]) if l.startswith("DB_DSN=")][0]
try:
    psycopg2.connect(dsn).close()
    print("접속 성공")
except Exception as exc:
    print("접속 실패:", str(exc).strip().splitlines()[-1])
PY
}

case "${1:-}" in
  save)
    install -m 0600 /etc/jarion/app.env "$KEEP"
    echo "$(date '+%F %T') 현재 접속 정보로 시험: $(try_connect "$KEEP")"
    ;;
  check)
    echo "$(date '+%F %T') 옛 비밀번호로 시험: $(try_connect "$KEEP")"
    echo "$(date '+%F %T') 새 비밀번호로 시험: $(try_connect /etc/jarion/app.env)"
    shred -u "$KEEP"
    ;;
  *) echo "사용법: sudo bash old-password.sh save|check" >&2; exit 1 ;;
esac
