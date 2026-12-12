# 자리온 로드밸런서 설정. @@이름@@ 은 배포 때 node.env 값으로 바뀐다.

log_format jarion '$time_iso8601 $remote_addr "$request" $status $body_bytes_sent '
                  'rt=$request_time urt=$upstream_response_time ua=$upstream_addr cache=$upstream_cache_status';

# 조회 응답을 아주 짧게(1초) 저장해 두는 마이크로 캐시
proxy_cache_path /var/cache/nginx/jarion levels=1:2 keys_zone=jarion:10m max_size=100m
                 inactive=1m use_temp_path=off;

# 예약 요청 대기열: 초당 처리량을 넘는 요청은 줄을 세우고, 줄이 다 차면 429로 돌려보낸다
limit_req_zone $server_name zone=reserve:1m rate=@@RESERVE_RATE@@r/s;
limit_req_status 429;

upstream jarion_app {
    # 실패 횟수를 워커 프로세스끼리 공유한다 (없으면 워커마다 따로 세어 판단이 늦어진다)
    zone jarion_app 64k;
@@UPSTREAM_SERVERS@@
    keepalive 64;
}

server {
    listen 80 default_server;
    server_name _;
    server_tokens off;

    access_log /var/log/nginx/jarion_access.log jarion;
    error_log  /var/log/nginx/jarion_error.log warn;

    proxy_http_version 1.1;
    proxy_set_header Connection "";
    proxy_set_header Host $host;
    proxy_set_header X-Real-IP $remote_addr;
    proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;

    proxy_connect_timeout @@PROXY_CONNECT_TIMEOUT@@;
    proxy_read_timeout    @@PROXY_READ_TIMEOUT@@;
    proxy_send_timeout    @@PROXY_READ_TIMEOUT@@;
    # 한 대가 실패하면 다른 한 대로 한 번 더 보낸다 (POST는 nginx 기본 동작대로 재시도하지 않는다)
    proxy_next_upstream @@PROXY_NEXT_UPSTREAM@@;
    proxy_next_upstream_tries @@PROXY_NEXT_UPSTREAM_TRIES@@;

    add_header X-LB-Node @@NODE_NAME@@ always;

    # Keepalived가 이 주소로 Nginx 생존을 확인한다
    location = /lb-health {
        access_log off;
        default_type text/plain;
        return 200 "ok\n";
    }

    location = /nginx_status {
        stub_status;
        allow 127.0.0.1;
        allow @@OPS_IP@@;
        deny all;
    }

    # 내부 지표와 상태 확인 주소는 밖에 내보내지 않는다
    location = /metrics { return 404; }
    location = /readyz  { return 404; }

    # 예약(쓰기): 캐시하지 않고 대기열을 거친다
    location ~ ^/api/events/[0-9]+/reserve$ {
        limit_req zone=reserve burst=@@RESERVE_BURST@@;
        add_header X-LB-Node @@NODE_NAME@@ always;
        proxy_pass http://jarion_app;
    }

    # 조회(읽기): 마이크로 캐시
    location /api/ {
        proxy_cache @@NGINX_CACHE_ZONE@@;
        proxy_cache_valid 200 @@NGINX_CACHE_TTL@@;
        proxy_cache_lock on;
        proxy_cache_lock_timeout 2s;
        proxy_cache_use_stale updating error timeout http_502 http_503 http_504;
        proxy_cache_background_update on;
        add_header X-Cache-Status $upstream_cache_status always;
        add_header X-LB-Node @@NODE_NAME@@ always;
        proxy_pass http://jarion_app;
    }

    location / {
        proxy_pass http://jarion_app;
    }
}
