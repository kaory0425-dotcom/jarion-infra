#!/usr/bin/env bash
# 모든 노드가 공통으로 쓰는 함수.

log() { echo "[jarion $(date '+%H:%M:%S')] $*"; }

# apt 잠금이 풀릴 때까지 기다리고, 실패하면 몇 번 다시 시도한다.
apt_install() {
  local i
  for i in 1 2 3 4 5; do
    if DEBIAN_FRONTEND=noninteractive apt-get -o DPkg::Lock::Timeout=300 install -y --no-install-recommends "$@"; then
      return 0
    fi
    log "apt install 실패, ${i}번째 재시도"
    sleep 10
    apt-get -o DPkg::Lock::Timeout=300 update || true
  done
  return 1
}

# 내용이 바뀌었을 때만 파일을 교체한다. 바뀌었으면 0, 그대로면 1을 돌려준다.
put_file() {
  local src=$1 dst=$2 mode=${3:-0644} owner=${4:-root:root}
  if [ -f "$dst" ] && cmp -s "$src" "$dst"; then
    return 1
  fi
  install -m "$mode" -o "${owner%%:*}" -g "${owner##*:}" "$src" "$dst"
  return 0
}

# 템플릿의 @@이름@@ 자리를 같은 이름의 환경변수 값으로 바꾼다.
render() {
  local src=$1 dst=$2 name
  cp "$src" "$dst"
  for name in $(grep -o '@@[A-Z0-9_]*@@' "$src" | sort -u | tr -d '@'); do
    sed -i "s|@@${name}@@|${!name}|g" "$dst"
  done
}

common_base() {
  if [ ! -f /etc/jarion/apt-updated ]; then
    apt-get -o DPkg::Lock::Timeout=300 update
    touch /etc/jarion/apt-updated
  fi
  apt_install curl ufw nftables prometheus-node-exporter

  # 노드 이름으로 서로 찾을 수 있게 hosts에 적어 둔다.
  sed -i '/# jarion-begin/,/# jarion-end/d' /etc/hosts
  {
    echo "# jarion-begin"
    echo "$HOSTS_BLOCK" | tr ';' '\n'
    echo "# jarion-end"
  } >> /etc/hosts

  # 호스트 방화벽 기본값: 들어오는 것은 막고 필요한 것만 연다.
  ufw --force reset >/dev/null
  ufw default deny incoming >/dev/null
  ufw default allow outgoing >/dev/null
  ufw allow 22/tcp >/dev/null                                  # SSH. 바깥쪽은 클라우드 방화벽이 VPN 대역으로 제한한다
  ufw allow from "$OPS_IP" to any port 9100 proto tcp >/dev/null  # node exporter는 모니터링 노드만

  # 밖으로 나가는 새 연결을 커널 로그에 남긴다 (S4 탐지용).
  put_file "$STAGE/egress-audit.nft" /etc/jarion/egress-audit.nft || true
  put_file "$STAGE/jarion-egress-audit.service" /etc/systemd/system/jarion-egress-audit.service || true
  systemctl daemon-reload
  systemctl enable jarion-egress-audit.service >/dev/null 2>&1 || true
  systemctl restart jarion-egress-audit.service || log "경고: egress 감사 규칙을 올리지 못했다"

  systemctl enable --now prometheus-node-exporter >/dev/null 2>&1 || true
}

# 역할별 스크립트가 방화벽 규칙을 다 넣은 뒤 마지막에 부른다.
firewall_on() {
  ufw --force enable >/dev/null
  ufw status verbose | sed 's/^/  /'
}
