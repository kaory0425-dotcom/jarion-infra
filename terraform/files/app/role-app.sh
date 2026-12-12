#!/usr/bin/env bash
# 애플리케이션 노드: Gunicorn으로 예약 API를 띄운다.
# setup.sh 가 source 한다.

apt_install python3-flask gunicorn python3-psycopg2 python3-redis python3-prometheus-client

id jarion >/dev/null 2>&1 || useradd --system --home-dir /opt/jarion --shell /usr/sbin/nologin jarion
install -d -m 0755 /opt/jarion/app

changed=0
put_file "$STAGE/app.py" /opt/jarion/app/app.py && changed=1
put_file "$STAGE/gunicorn.conf.py" /opt/jarion/app/gunicorn.conf.py && changed=1
put_file "$STAGE/jarion-app.service" /etc/systemd/system/jarion-app.service && changed=1

# 앱 환경 파일. DB 주소를 두 개 적어 두면 libpq가 쓰기 가능한 쪽(primary)을 찾아 붙는다.
umask 077
cat > /tmp/app.env <<ENV
NODE_NAME=${NODE_NAME}
DB_DSN=host=${DB_IPS// /,} port=5432 dbname=jarion user=jarion password=${DB_APP_PASSWORD} target_session_attrs=read-write connect_timeout=2
REDIS_URL=redis://:${REDIS_PASSWORD}@${REDIS_HOST}:6379/0
CACHE_ENABLED=${CACHE_ENABLED}
CACHE_TTL=${CACHE_TTL}
GUNICORN_WORKERS=${GUNICORN_WORKERS}
GUNICORN_THREADS=${GUNICORN_THREADS}
DB_POOL_MAX=${DB_POOL_MAX}
ENV
umask 022
put_file /tmp/app.env /etc/jarion/app.env 0640 root:jarion && changed=1
rm -f /tmp/app.env

systemctl daemon-reload
systemctl enable jarion-app >/dev/null 2>&1
if [ "$changed" = "1" ] || ! systemctl is-active --quiet jarion-app; then
  # 두 대가 동시에 재시작하지 않도록 뒤 번호 노드는 조금 기다린다 (롤링 재시작)
  sleep $((NODE_INDEX * 15))
  systemctl restart jarion-app
fi

for _ in $(seq 1 30); do
  if curl -fsS -m 2 -o /dev/null http://127.0.0.1:8000/healthz; then
    break
  fi
  sleep 1
done
if ! curl -fsS -m 2 http://127.0.0.1:8000/healthz; then
  journalctl -u jarion-app -n 30 --no-pager || true
  echo "앱이 뜨지 않았다" >&2
  exit 1
fi
echo
curl -fsS -m 3 http://127.0.0.1:8000/readyz && echo || log "경고: 아직 DB에 붙지 못했다 (DB 노드 설정이 끝나면 자동으로 붙는다)"

for ip in $LB_IPS; do
  ufw allow from "$ip" to any port 8000 proto tcp >/dev/null   # 로드밸런서만 앱 포트에 접근
done
ufw allow from "$OPS_IP" to any port 8000 proto tcp >/dev/null   # 모니터링 노드의 /metrics 수집
firewall_on
