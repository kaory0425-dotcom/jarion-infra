locals {
  project = "jarion"

  vip = cidrhost(var.network_cidr, 10)

  # 노드 정의. 사설 IP 와 SSH 포트를 고정해 두어 destroy 후 apply 해도 같은 주소가 된다.
  nodes = {
    lb01  = { role = "lb", index = 0, ip = cidrhost(var.network_cidr, 11), ssh_port = 2201, offering = var.offering_lb }
    lb02  = { role = "lb", index = 1, ip = cidrhost(var.network_cidr, 12), ssh_port = 2202, offering = var.offering_lb }
    app01 = { role = "app", index = 0, ip = cidrhost(var.network_cidr, 21), ssh_port = 2211, offering = var.offering_app }
    app02 = { role = "app", index = 1, ip = cidrhost(var.network_cidr, 22), ssh_port = 2212, offering = var.offering_app }
    db01  = { role = "db", index = 0, ip = cidrhost(var.network_cidr, 31), ssh_port = 2221, offering = var.offering_db }
    db02  = { role = "db", index = 1, ip = cidrhost(var.network_cidr, 32), ssh_port = 2222, offering = var.offering_db }
  }

  lb_nodes  = { for k, n in local.nodes : k => n if n.role == "lb" }
  app_nodes = { for k, n in local.nodes : k => n if n.role == "app" }

  lb_ips  = [for k in sort(keys(local.lb_nodes)) : local.nodes[k].ip]
  app_ips = [for k in sort(keys(local.app_nodes)) : local.nodes[k].ip]

  # DB: primary 를 앞에 적는다. Redis 는 db01, 운영 도구(모니터링·백업·k6)는 db02 에 둔다.
  db_standby = var.db_primary == "db01" ? "db02" : "db01"
  db_ips     = [local.nodes[var.db_primary].ip, local.nodes[local.db_standby].ip]
  redis_node = "db01"
  ops_node   = "db02"

  # 프로필별 설정값. 개선 전(baseline)과 후(tuned)를 변수 하나로 오간다.
  perf = {
    baseline = { nginx_cache_zone = "off", nginx_cache_ttl = "1s", cache_enabled = "false", cache_ttl = "2", workers = "2", threads = "2" }
    tuned    = { nginx_cache_zone = "jarion", nginx_cache_ttl = "1s", cache_enabled = "true", cache_ttl = "2", workers = "3", threads = "4" }
  }[var.perf_profile]

  ha = {
    # Nginx·Keepalived 를 거의 기본값으로 둔 상태
    baseline = { connect_timeout = "60s", read_timeout = "60s", next_upstream = "error timeout", tries = "0", max_fails = "1", fail_timeout = "10s", track_nginx = "false" }
    # 빨리 실패하고 다른 노드로 넘기는 설정 + Nginx 프로세스 감시
    tuned = { connect_timeout = "1s", read_timeout = "2s", next_upstream = "error timeout http_502 http_503 http_504", tries = "2", max_fails = "1", fail_timeout = "60s", track_nginx = "true" }
  }[var.ha_profile]

  # --- 노드에 올릴 설정값 (비밀 아님). plan 에서 무엇이 바뀌는지 그대로 보인다 ---
  common_settings = {
    OPS_IP      = local.nodes[local.ops_node].ip
    VIP         = local.vip
    HOSTS_BLOCK = join(";", [for k in sort(keys(local.nodes)) : "${local.nodes[k].ip} ${k}"])
    LB_IPS      = join(" ", local.lb_ips)
    APP_IPS     = join(" ", local.app_ips)
    DB_IPS      = join(" ", local.db_ips)
  }

  role_settings = {
    for name, n in local.nodes : name => merge(
      { for k, v in {
        PEER_IP                   = [for ip in local.lb_ips : ip if ip != n.ip][0]
        VRRP_PRIORITY             = tostring(110 - n.index * 10)
        UPSTREAM_MAX_FAILS        = local.ha.max_fails
        UPSTREAM_FAIL_TIMEOUT     = local.ha.fail_timeout
        PROXY_CONNECT_TIMEOUT     = local.ha.connect_timeout
        PROXY_READ_TIMEOUT        = local.ha.read_timeout
        PROXY_NEXT_UPSTREAM       = local.ha.next_upstream
        PROXY_NEXT_UPSTREAM_TRIES = local.ha.tries
        HA_TRACK_NGINX            = local.ha.track_nginx
        NGINX_CACHE_ZONE          = local.perf.nginx_cache_zone
        NGINX_CACHE_TTL           = local.perf.nginx_cache_ttl
        RESERVE_RATE              = tostring(var.reserve_rate)
        RESERVE_BURST             = tostring(var.reserve_burst)
      } : k => v if n.role == "lb" },
      { for k, v in {
        REDIS_HOST       = local.nodes[local.redis_node].ip
        CACHE_ENABLED    = local.perf.cache_enabled
        CACHE_TTL        = local.perf.cache_ttl
        GUNICORN_WORKERS = local.perf.workers
        GUNICORN_THREADS = local.perf.threads
        DB_POOL_MAX      = "8"
      } : k => v if n.role == "app" },
      { for k, v in {
        DB_INITIAL_ROLE     = name == var.db_primary ? "primary" : "standby"
        DB_PEER_IP          = [for ip in local.db_ips : ip if ip != n.ip][0]
        RUN_REDIS           = tostring(name == local.redis_node)
        RUN_OPS             = tostring(name == local.ops_node)
        BACKUP_INTERVAL_MIN = tostring(var.backup_interval_min)
        K6_VERSION          = var.k6_version
        K6_SHA256           = var.k6_sha256
      } : k => v if n.role == "db" },
    )
  }

  node_settings = {
    for name, n in local.nodes : name => merge(local.common_settings, local.role_settings[name], {
      NODE_NAME  = name
      ROLE       = n.role
      NODE_INDEX = tostring(n.index)
      SELF_IP    = n.ip
    })
  }

  # --- 노드에 올릴 파일 묶음 (이름 => base64 내용) ---
  files_dir = "${path.module}/files"
  common_files = {
    for f in fileset("${local.files_dir}/common", "*") : f => filebase64("${local.files_dir}/common/${f}")
  }
  role_files = {
    lb = { for f in fileset("${local.files_dir}/lb", "*") : f => filebase64("${local.files_dir}/lb/${f}") }
    app = merge(
      { for f in fileset("${local.files_dir}/app", "*") : f => filebase64("${local.files_dir}/app/${f}") },
      { for f in ["app.py", "gunicorn.conf.py"] : f => filebase64("${path.module}/../app/${f}") },
    )
    db = merge(
      { for f in fileset("${local.files_dir}/db", "*") : f => filebase64("${local.files_dir}/db/${f}") },
      { "schema.sql" = filebase64("${path.module}/../app/schema.sql") },
    )
  }
  ops_files = merge(
    { for f in fileset("${local.files_dir}/ops", "*") : f => filebase64("${local.files_dir}/ops/${f}") },
    { for f in fileset("${path.module}/../tests", "*.{js,py,sh}") : "test-${f}" => filebase64("${path.module}/../tests/${f}") },
  )
  node_files = {
    for name, n in local.nodes : name => merge(
      local.common_files,
      local.role_files[n.role],
      { for f, c in local.ops_files : f => c if name == local.ops_node },
    )
  }

  # --- 노드별 비밀값. 역할에 필요한 것만 준다 (최소 권한) ---
  secrets_by_role = {
    lb  = { VRRP_AUTH_PASS = random_password.vrrp.result }
    app = { DB_APP_PASSWORD = random_password.db_app.result, REDIS_PASSWORD = random_password.redis.result }
    db  = { DB_APP_PASSWORD = random_password.db_app.result, DB_REPL_PASSWORD = random_password.db_repl.result, REDIS_PASSWORD = random_password.redis.result }
  }

  tags = {
    project = local.project
    owner   = var.name_prefix
  }
}
