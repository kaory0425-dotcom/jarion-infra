#!/usr/bin/env bash
# 로드밸런서 노드: Nginx(부하 분산·캐시·대기열) + Keepalived(VIP).
# setup.sh 가 source 한다.

apt_install nginx keepalived

IFACE=$(ip -o -4 route show to default | awk '{print $5; exit}')
export IFACE

# upstream 서버 줄을 만든다.
UPSTREAM_SERVERS=""
for ip in $APP_IPS; do
  UPSTREAM_SERVERS+="    server ${ip}:8000 max_fails=${UPSTREAM_MAX_FAILS} fail_timeout=${UPSTREAM_FAIL_TIMEOUT};\n"
done
export UPSTREAM_SERVERS

# Nginx가 죽으면 VIP를 넘기도록 하는 감시 스크립트 (HA_TRACK_NGINX=true 일 때만 넣는다)
if [ "$HA_TRACK_NGINX" = "true" ]; then
  TRACK_SCRIPT_DEF='vrrp_script chk_nginx {\n    script "/usr/bin/curl -fsS -m 1 -o /dev/null http://127.0.0.1/lb-health"\n    interval 1\n    fall 2\n    rise 2\n}'
  TRACK_SCRIPT_USE='    track_script {\n        chk_nginx\n    }'
else
  TRACK_SCRIPT_DEF='# vrrp_script 없음: 노드가 꺼질 때만 VIP가 넘어간다'
  TRACK_SCRIPT_USE=''
fi
export TRACK_SCRIPT_DEF TRACK_SCRIPT_USE

install -d -o www-data -g www-data /var/cache/nginx/jarion
rm -f /etc/nginx/sites-enabled/default

render "$STAGE/nginx-jarion.conf.tpl" /tmp/jarion.conf
if put_file /tmp/jarion.conf /etc/nginx/conf.d/jarion.conf; then
  nginx -t
  systemctl enable nginx >/dev/null 2>&1
  systemctl reload nginx 2>/dev/null || systemctl restart nginx
fi
systemctl is-active --quiet nginx || systemctl start nginx

render "$STAGE/keepalived.conf.tpl" /tmp/keepalived.conf
if put_file /tmp/keepalived.conf /etc/keepalived/keepalived.conf 0600; then
  systemctl enable keepalived >/dev/null 2>&1
  # reload 는 VIP를 유지한 채 설정만 다시 읽는다
  systemctl reload keepalived 2>/dev/null || systemctl restart keepalived
fi
systemctl is-active --quiet keepalived || systemctl start keepalived

put_file "$STAGE/jarion-lb-stats" /usr/local/bin/jarion-lb-stats 0755 || true

ufw allow 80/tcp >/dev/null                 # 서비스 포트
ufw allow from "$PEER_IP" >/dev/null        # 짝 LB와 VRRP 광고를 주고받는다
firewall_on

sleep 3
log "VIP 보유 여부: $(ip -4 addr show dev "$IFACE" | grep -q " ${VIP}/" && echo '이 노드가 VIP를 갖고 있다' || echo 'VIP 없음(대기)')"
