output "public_ip" {
  description = "가상 라우터 공용 IP (서비스와 SSH 의 진입 주소)"
  value       = data.cloudstack_ipaddress.public.ip_address
}

output "service_url" {
  description = "서비스 주소"
  value       = "http://${data.cloudstack_ipaddress.public.ip_address}/"
}

output "vip" {
  description = "내부 서비스 주소(Keepalived VIP). 부하 시험은 db02 에서 이 주소로 보낸다"
  value       = local.vip
}

output "ssh" {
  description = "노드별 SSH 접속 명령"
  value = {
    for k in sort(keys(local.nodes)) :
    k => "ssh -p ${local.nodes[k].ssh_port} ubuntu@${data.cloudstack_ipaddress.public.ip_address}"
  }
}

output "ssh_ports" {
  description = "노드별 SSH 포트"
  value       = { for k in sort(keys(local.nodes)) : k => local.nodes[k].ssh_port }
}

output "private_ips" {
  description = "노드별 사설 IP"
  value       = { for k in sort(keys(local.nodes)) : k => local.nodes[k].ip }
}

output "prometheus_tunnel" {
  description = "Prometheus 화면을 보려면 이 명령을 실행해 두고 브라우저에서 http://localhost:9090 을 연다"
  value       = "ssh -N -L 9090:127.0.0.1:9090 -p ${local.nodes[local.ops_node].ssh_port} ubuntu@${data.cloudstack_ipaddress.public.ip_address}"
}

output "profiles" {
  description = "지금 적용된 동작 프로필"
  value = {
    perf_profile    = var.perf_profile
    ha_profile      = var.ha_profile
    db_primary      = var.db_primary
    entry_mode      = var.entry_mode
    egress_lockdown = var.egress_lockdown
  }
}
