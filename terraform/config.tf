# 노드 설정 배포. 순서: DB primary -> DB standby -> 앱 -> 로드밸런서.
# 포트포워딩과 방화벽이 먼저 있어야 SSH 로 들어갈 수 있다.

locals {
  # 키 파일이 없으면 빈 문자열이 되고, 아래 모듈의 입력 검사가 알기 쉬운 오류로 막는다.
  # (file() 을 그대로 쓰면 키가 없는 CI 환경에서 tflint 가 실패한다)
  ssh_private_key = sensitive(try(file(pathexpand(var.ssh_private_key_path)), ""))
  ssh_host        = data.cloudstack_ipaddress.public.ip_address
}

module "config_db_primary" {
  source = "./modules/node-config"

  instance_id = cloudstack_instance.node[var.db_primary].id
  host        = local.ssh_host
  port        = local.nodes[var.db_primary].ssh_port
  private_key = local.ssh_private_key
  settings    = local.node_settings[var.db_primary]
  files       = local.node_files[var.db_primary]
  secrets     = local.secrets_by_role["db"]

  depends_on = [cloudstack_port_forward.main, cloudstack_firewall.main, cloudstack_egress_firewall.main]
}

module "config_db_standby" {
  source = "./modules/node-config"

  instance_id = cloudstack_instance.node[local.db_standby].id
  host        = local.ssh_host
  port        = local.nodes[local.db_standby].ssh_port
  private_key = local.ssh_private_key
  settings    = local.node_settings[local.db_standby]
  files       = local.node_files[local.db_standby]
  secrets     = local.secrets_by_role["db"]

  depends_on = [module.config_db_primary]
}

module "config_app" {
  source   = "./modules/node-config"
  for_each = local.app_nodes

  instance_id = cloudstack_instance.node[each.key].id
  host        = local.ssh_host
  port        = each.value.ssh_port
  private_key = local.ssh_private_key
  settings    = local.node_settings[each.key]
  files       = local.node_files[each.key]
  secrets     = local.secrets_by_role["app"]

  depends_on = [module.config_db_primary]
}

module "config_lb" {
  source   = "./modules/node-config"
  for_each = local.lb_nodes

  instance_id = cloudstack_instance.node[each.key].id
  host        = local.ssh_host
  port        = each.value.ssh_port
  private_key = local.ssh_private_key
  settings    = local.node_settings[each.key]
  files       = local.node_files[each.key]
  secrets     = local.secrets_by_role["lb"]

  depends_on = [module.config_app]
}
