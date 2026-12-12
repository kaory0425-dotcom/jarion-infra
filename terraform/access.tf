# 접근 경로.
#   서비스 경로: 공용 IP:80  -> VIP(Keepalived) -> Nginx
#   운영 경로  : 공용 IP:22xx -> 각 노드 22 (SSH 키 인증, VPN 대역에서만)
# DB·Redis·앱 포트는 밖으로 포워딩하지 않는다.

# VIP 를 CloudStack 에 lb01 의 보조 IP 로 등록한다.
# 이렇게 해야 포트포워딩 대상으로 지정할 수 있고, DHCP 가 이 주소를 다른 VM 에 주지 않는다.
# 실제 VIP 는 Keepalived 가 두 LB 사이에서 옮긴다(가상 라우터는 ARP 로 현재 주인을 찾는다).
resource "cloudstack_secondary_ipaddress" "vip" {
  count = var.entry_mode == "vip" ? 1 : 0

  ip_address         = local.vip
  virtual_machine_id = cloudstack_instance.node["lb01"].id
}

resource "cloudstack_port_forward" "main" {
  ip_address_id = data.cloudstack_ipaddress.public.id

  # 운영 경로: 노드마다 SSH 포트 하나
  dynamic "forward" {
    for_each = local.nodes

    content {
      protocol           = "tcp"
      private_port       = 22
      public_port        = forward.value.ssh_port
      virtual_machine_id = cloudstack_instance.node[forward.key].id
    }
  }

  # 서비스 경로: 80 -> VIP
  dynamic "forward" {
    for_each = var.entry_mode == "vip" ? [1] : []

    content {
      protocol           = "tcp"
      private_port       = 80
      public_port        = 80
      virtual_machine_id = cloudstack_instance.node["lb01"].id
      vm_guest_ip        = cloudstack_secondary_ipaddress.vip[0].ip_address
    }
  }
}

# 대안 진입 방식: 가상 라우터의 로드밸런서 규칙이 두 LB 노드로 나눠 보낸다.
resource "cloudstack_loadbalancer_rule" "http" {
  count = var.entry_mode == "vr_lb" ? 1 : 0

  name          = "${local.project}-${var.name_prefix}-http"
  description   = "JariOn HTTP entry (virtual router LB)"
  ip_address_id = data.cloudstack_ipaddress.public.id
  network_id    = cloudstack_network.main.id
  algorithm     = "roundrobin"
  private_port  = 80
  public_port   = 80
  member_ids    = [for k in sort(keys(local.lb_nodes)) : cloudstack_instance.node[k].id]
}

# 공용 IP 로 들어오는 트래픽 방화벽.
resource "cloudstack_firewall" "main" {
  ip_address_id = data.cloudstack_ipaddress.public.id

  # SSH 는 VPN 대역에서만
  rule {
    cidr_list = var.admin_allowed_cidrs
    protocol  = "tcp"
    ports     = [for k in sort(keys(local.nodes)) : tostring(local.nodes[k].ssh_port)]
  }

  # 서비스 포트
  rule {
    cidr_list = var.service_allowed_cidrs
    protocol  = "tcp"
    ports     = ["80"]
  }
}
