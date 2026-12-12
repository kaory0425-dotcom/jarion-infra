# 이미 있는 값을 읽어 온다 (조회 전용).

data "cloudstack_zone" "this" {
  filter {
    name  = "name"
    value = var.zone_name
  }
}

data "cloudstack_template" "ubuntu" {
  template_filter = var.template_filter

  # filter.value 는 정규식이다. 앵커(^$)가 없으면 Ubuntu_24.04_VSCode 같은 다른 템플릿이 걸린다.
  filter {
    name  = "name"
    value = "^${var.template_name}$"
  }
}

data "cloudstack_service_offering" "by_name" {
  for_each = toset([var.offering_lb, var.offering_app, var.offering_db])

  filter {
    name  = "name"
    value = "^${each.value}$"
  }
}

# 격리 네트워크의 Source NAT 공용 IP.
# provider 0.5.0 은 cloudstack_network 의 source_nat_ip_* 를 null 로 돌려주므로 data source 로 찾는다.
# 이 IP 는 네트워크에 첫 VM 이 올라와야 생기므로 인스턴스 뒤에 조회한다.
data "cloudstack_ipaddress" "public" {
  dynamic "filter" {
    for_each = var.public_ip_address == "" ? {
      zone_name             = "^${var.zone_name}$"
      is_source_nat         = "true"
      associated_network_id = cloudstack_network.main.id
      } : {
      ip_address = "^${replace(var.public_ip_address, ".", "\\.")}$"
    }

    content {
      name  = filter.key
      value = filter.value
    }
  }

  depends_on = [cloudstack_instance.node]
}
