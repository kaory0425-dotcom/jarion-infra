#!/usr/bin/env bash
# 데이터 노드: PostgreSQL(primary 또는 standby), 필요하면 Redis와 운영 도구.
# setup.sh 가 source 한다.

apt_install postgresql

PGVER=$(ls /etc/postgresql | sort -V | tail -1)
PG_CONF_DIR=/etc/postgresql/${PGVER}/main
export PGVER

psql_su() { sudo -u postgres psql -v ON_ERROR_STOP=1 -qAt "$@"; }
in_recovery() { [ "$(psql_su -c 'select pg_is_in_recovery()')" = "t" ]; }

# 운영 명령 (승격, 재합류, 상태 확인, 데이터 초기화)
for f in jarion-db-status jarion-pg-promote jarion-pg-rejoin jarion-reset; do
  put_file "$STAGE/$f" "/usr/local/bin/$f" 0755 || true
done

# 1) 서버 설정
cat > /tmp/jarion-pg.conf <<CONF
# 자리온 PostgreSQL 설정 (Terraform이 관리한다)
listen_addresses = '*'
max_connections = 100
shared_buffers = 256MB
wal_level = replica
max_wal_senders = 5
wal_keep_size = 256MB
hot_standby = on
password_encryption = scram-sha-256
log_connections = on
log_disconnections = on
log_line_prefix = '%m [%p] %u@%d %h '
CONF
pg_restart=0
put_file /tmp/jarion-pg.conf "${PG_CONF_DIR}/conf.d/jarion.conf" 0644 postgres:postgres && pg_restart=1

# 2) 접속 허용 목록: 앱 노드와 DB 노드만, 비밀번호(SCRAM) 인증
HBA=${PG_CONF_DIR}/pg_hba.conf
cp "$HBA" /tmp/pg_hba.before
sed -i '/# jarion-begin/,/# jarion-end/d' "$HBA"
{
  echo "# jarion-begin"
  for ip in $APP_IPS $DB_IPS; do
    echo "host    jarion          jarion          ${ip}/32        scram-sha-256"
  done
  for ip in $DB_IPS; do
    echo "host    replication     replicator      ${ip}/32        scram-sha-256"
  done
  echo "# jarion-end"
} >> "$HBA"
cmp -s "$HBA" /tmp/pg_hba.before || pg_restart=1

systemctl enable postgresql >/dev/null 2>&1
if [ "$pg_restart" = "1" ]; then
  systemctl restart postgresql
fi
for _ in $(seq 1 30); do
  sudo -u postgres pg_isready -q && break
  sleep 1
done

# 3) 처음 한 번: standby 로 지정된 노드는 primary 를 복제해 온다
if [ ! -f /etc/jarion/pg-initialized ]; then
  if [ "$DB_INITIAL_ROLE" = "standby" ]; then
    log "primary(${DB_PEER_IP})가 준비될 때까지 기다린다"
    for _ in $(seq 1 60); do
      pg_isready -q -h "$DB_PEER_IP" -p 5432 && break
      sleep 5
    done
    /usr/local/bin/jarion-pg-rejoin "$DB_PEER_IP" --yes
  fi
  touch /etc/jarion/pg-initialized
fi

# 4) 지금 역할에 맞는 작업
if in_recovery; then
  log "이 노드는 standby 다. 복제 접속 정보를 최신 비밀번호로 맞춘다"
  psql_su -v pw="$DB_REPL_PASSWORD" -v peer="$DB_PEER_IP" -v me="$NODE_NAME" <<'SQL'
SELECT format('ALTER SYSTEM SET primary_conninfo = %L',
              format('host=%s port=5432 user=replicator password=%s application_name=%s', :'peer', :'pw', :'me')) \gexec
SELECT pg_reload_conf();
SQL
else
  log "이 노드는 primary 다. 계정·DB·스키마를 맞춘다"
  psql_su -v app_pw="$DB_APP_PASSWORD" -v repl_pw="$DB_REPL_PASSWORD" <<'SQL'
SELECT 'CREATE ROLE jarion LOGIN' WHERE NOT EXISTS (SELECT FROM pg_roles WHERE rolname = 'jarion') \gexec
SELECT 'CREATE ROLE replicator LOGIN REPLICATION' WHERE NOT EXISTS (SELECT FROM pg_roles WHERE rolname = 'replicator') \gexec
ALTER ROLE jarion PASSWORD :'app_pw';
ALTER ROLE replicator PASSWORD :'repl_pw';
SELECT 'CREATE DATABASE jarion OWNER jarion' WHERE NOT EXISTS (SELECT FROM pg_database WHERE datname = 'jarion') \gexec
SQL
  PGPASSWORD="$DB_APP_PASSWORD" psql -h 127.0.0.1 -U jarion -d jarion -v ON_ERROR_STOP=1 -q -f "$STAGE/schema.sql"
fi

# 5) Redis (캐시 전용, 디스크에 저장하지 않는다)
if [ "$RUN_REDIS" = "true" ]; then
  apt_install redis-server
  umask 027
  cat > /tmp/jarion-redis.conf <<CONF
bind 127.0.0.1 ${SELF_IP}
protected-mode yes
requirepass ${REDIS_PASSWORD}
maxmemory 256mb
maxmemory-policy allkeys-lru
save ""
appendonly no
CONF
  umask 022
  redis_restart=0
  put_file /tmp/jarion-redis.conf /etc/redis/jarion.conf 0640 redis:redis && redis_restart=1
  rm -f /tmp/jarion-redis.conf
  if ! grep -q '^include /etc/redis/jarion.conf' /etc/redis/redis.conf; then
    echo 'include /etc/redis/jarion.conf' >> /etc/redis/redis.conf
    redis_restart=1
  fi
  systemctl enable redis-server >/dev/null 2>&1
  if [ "$redis_restart" = "1" ]; then systemctl restart redis-server; fi
  for ip in $APP_IPS; do
    ufw allow from "$ip" to any port 6379 proto tcp >/dev/null
  done
fi

for ip in $APP_IPS $DB_IPS; do
  ufw allow from "$ip" to any port 5432 proto tcp >/dev/null   # 앱 노드와 DB 노드만 DB 포트에 접근
done

# 6) 운영 도구 (모니터링, 백업, 부하 발생기)
if [ "$RUN_OPS" = "true" ]; then
  . "$STAGE/role-ops.sh"
fi

firewall_on
/usr/local/bin/jarion-db-status || true
