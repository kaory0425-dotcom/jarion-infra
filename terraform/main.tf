# 자리온 핵심 자원: 네트워크, Egress 규칙, 인스턴스.
# 접근 경로는 access.tf, 설정 배포는 config.tf, 비밀번호는 secrets.tf 에 있다.

# 서비스 전용 격리 네트워크. 가상 라우터가 게이트웨이·DHCP·DNS·방화벽·포트포워딩을 맡는다.
resource "cloudstack_network" "main" {
  name             = "${local.project}-${var.name_prefix}-net"
  display_text     = "JariOn service network (Terraform)"
  cidr             = var.network_cidr
  network_offering = var.network_offering
  zone             = data.cloudstack_zone.this.name
  tags             = local.tags
}

# 밖으로 나가는 트래픽(Egress). 이 플랫폼은 기본이 차단이라 필요한 것만 연다.
# 참고: provider 0.5.0 의 egress 규칙은 목적지 대역을 지정할 수 없어 cidr_list 는 출발지(내부) 기준이다.
resource "cloudstack_egress_firewall" "main" {
  network_id = cloudstack_network.main.id

  # 가상 라우터는 첫 VM 이 올라올 때 함께 켜진다. 그 전에 규칙을 넣으면
  # "Failed to create firewall rule" 로 실패할 수 있어(재배포 때 실제로 발생) 인스턴스 뒤에 만든다.
  depends_on = [cloudstack_instance.node]

  # 이름 풀이(DNS)와 시각 동기화(NTP)
  rule {
    cidr_list = [var.network_cidr]
    protocol  = "udp"
    ports     = ["53", "123"]
  }

  # 패키지 설치용 HTTP/HTTPS. 보안 사고 격리(egress_lockdown = true) 때는 이 규칙이 빠진다.
  dynamic "rule" {
    for_each = var.egress_lockdown ? [] : [1]

    content {
      cidr_list = [var.network_cidr]
      protocol  = "tcp"
      ports     = ["80", "443"]
    }
  }
}

# 같은 역할의 두 노드를 다른 물리 호스트에 두기 위한 그룹 (선택).
resource "cloudstack_affinity_group" "role" {
  for_each = var.enable_anti_affinity ? toset(["lb", "app", "db"]) : toset([])

  name        = "${local.project}-${var.name_prefix}-${each.key}"
  description = "JariOn ${each.key} nodes on different hosts"
  type        = "host anti-affinity"
}

locals {
  ssh_public_key = try(trimspace(file(pathexpand(var.ssh_public_key_path))), "")
}

resource "cloudstack_instance" "node" {
  for_each = local.nodes

  name             = "${each.key}-${var.name_prefix}"
  display_name     = "${each.key}-${var.name_prefix}"
  service_offering = data.cloudstack_service_offering.by_name[each.value.offering].id
  network_id       = cloudstack_network.main.id
  ip_address       = each.value.ip
  template         = data.cloudstack_template.ubuntu.id
  zone             = data.cloudstack_zone.this.name
  root_disk_size   = var.root_disk_size
  expunge          = true

  affinity_group_ids = var.enable_anti_affinity ? [cloudstack_affinity_group.role[each.value.role].id] : null

  # 첫 부팅 때 SSH 키 등록, 비밀번호 로그인 차단, 설정 수신 폴더 준비만 한다.
  # 패키지 설치와 서비스 설정은 config.tf 가 SSH 로 올린다.
  user_data = templatefile("${path.module}/templates/cloud-init.tftpl", {
    hostname       = each.key
    role           = each.value.role
    ssh_public_key = local.ssh_public_key
  })

  tags = merge(local.tags, { role = each.value.role })

  lifecycle {
    precondition {
      condition     = startswith(local.ssh_public_key, "ssh-")
      error_message = "SSH 공개키를 읽지 못했다. ssh-keygen -t ed25519 로 키를 만들거나 ssh_public_key_path 를 확인한다."
    }
  }
}
