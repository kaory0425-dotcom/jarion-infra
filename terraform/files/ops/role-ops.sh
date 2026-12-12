#!/usr/bin/env bash
# 운영 도구: Prometheus(모니터링), 백업·복구 리허설, 부하 발생기(k6).
# role-db.sh 가 RUN_OPS=true 인 노드에서 source 한다.

apt_install prometheus

# 1) Prometheus 수집 대상
{
  cat <<'YML'
# 자리온 모니터링 설정 (Terraform이 관리한다)
global:
  scrape_interval: 5s
  evaluation_interval: 5s
rule_files:
  - /etc/prometheus/jarion.rules.yml
scrape_configs:
  - job_name: prometheus
    static_configs:
      - targets: ['127.0.0.1:9090']
  - job_name: node
    static_configs:
YML
  for entry in $(echo "$HOSTS_BLOCK" | tr ' ' '=' | tr ';' ' '); do
    ip=${entry%%=*}; name=${entry##*=}
    printf "      - targets: ['%s:9100']\n        labels: {node: '%s'}\n" "$ip" "$name"
  done
  cat <<'YML'
  - job_name: app
    metrics_path: /metrics
    static_configs:
YML
  for entry in $(echo "$HOSTS_BLOCK" | tr ' ' '=' | tr ';' ' '); do
    ip=${entry%%=*}; name=${entry##*=}
    case "$name" in app*) printf "      - targets: ['%s:8000']\n        labels: {node: '%s'}\n" "$ip" "$name" ;; esac
  done
} > /tmp/prometheus.yml

prom_restart=0
put_file "$STAGE/jarion.rules.yml" /etc/prometheus/jarion.rules.yml && prom_restart=1
promtool check config /tmp/prometheus.yml
put_file /tmp/prometheus.yml /etc/prometheus/prometheus.yml && prom_restart=1
# 화면은 이 노드 안에서만 연다. 볼 때는 SSH 터널을 쓴다 (운영 경로 분리)
if ! grep -q 'web.listen-address=127.0.0.1:9090' /etc/default/prometheus; then
  echo 'ARGS="--web.listen-address=127.0.0.1:9090 --storage.tsdb.retention.time=7d"' > /etc/default/prometheus
  prom_restart=1
fi
systemctl enable prometheus >/dev/null 2>&1
if [ "$prom_restart" = "1" ]; then systemctl restart prometheus; fi

# 2) 백업과 복구 리허설
for f in jarion-backup jarion-restore-drill jarion-rpo-check; do
  put_file "$STAGE/$f" "/usr/local/bin/$f" 0755 || true
done
install -d -m 0700 /var/backups/jarion
cat > /etc/cron.d/jarion-backup <<CRON
# ${BACKUP_INTERVAL_MIN}분마다 논리 백업 (백업 RPO 목표)
*/${BACKUP_INTERVAL_MIN} * * * * root /usr/local/bin/jarion-backup >> /var/log/jarion/backup.log 2>&1
CRON
chmod 0644 /etc/cron.d/jarion-backup

# 3) 부하 발생기 k6 (버전 고정, 체크섬 확인 후 설치)
if ! /usr/local/bin/k6 version 2>/dev/null | grep -q "v${K6_VERSION} "; then
  curl -fsSL -m 180 -o /tmp/k6.tgz "https://github.com/grafana/k6/releases/download/v${K6_VERSION}/k6-v${K6_VERSION}-linux-amd64.tar.gz"
  echo "${K6_SHA256}  /tmp/k6.tgz" | sha256sum -c -
  tar -xzf /tmp/k6.tgz -C /tmp
  install -m 0755 "/tmp/k6-v${K6_VERSION}-linux-amd64/k6" /usr/local/bin/k6
  rm -rf /tmp/k6.tgz "/tmp/k6-v${K6_VERSION}-linux-amd64"
fi

# 4) 시험 스크립트
install -d -o ubuntu -g ubuntu /opt/jarion/tests /opt/jarion/tests/results
for f in "$STAGE"/test-*; do
  install -m 0755 -o ubuntu -g ubuntu "$f" "/opt/jarion/tests/$(basename "${f#"$STAGE"/test-}")"
done
