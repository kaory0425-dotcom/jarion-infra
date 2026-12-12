#!/usr/bin/env bash
# 노드 설정 진입점. Terraform이 파일 묶음을 올린 뒤 이 스크립트를 실행한다.
# 여러 번 실행해도 같은 상태가 되도록(멱등) 작성했다.
set -euo pipefail

STAGE=/opt/jarion/stage
cd "$STAGE"

# node.env: 비밀이 아닌 설정값, secrets.env: 비밀번호 (root만 읽을 수 있다)
set -a
# shellcheck disable=SC1091
. "$STAGE/node.env"
# shellcheck disable=SC1091
. "$STAGE/secrets.env"
set +a

install -d -m 0755 /etc/jarion /var/log/jarion
install -m 0600 -o root -g root "$STAGE/secrets.env" /etc/jarion/secrets.env
install -m 0644 "$STAGE/node.env" /etc/jarion/node.env
rm -f "$STAGE/secrets.env"

# shellcheck disable=SC1091
. "$STAGE/common.sh"

log "노드 ${NODE_NAME} (역할 ${ROLE}) 설정 시작"
common_base

case "$ROLE" in
  lb)  . "$STAGE/role-lb.sh" ;;
  app) . "$STAGE/role-app.sh" ;;
  db)  . "$STAGE/role-db.sh" ;;
  *)   echo "알 수 없는 역할: $ROLE" >&2; exit 1 ;;
esac

log "노드 ${NODE_NAME} 설정 완료"
