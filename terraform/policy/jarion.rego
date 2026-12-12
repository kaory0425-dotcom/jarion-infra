# 자리온 인프라 정책 (Policy as Code).
# terraform plan 결과(JSON)를 검사해 규칙을 어기면 apply 전에 막는다.
#
#   terraform plan -out tfplan
#   terraform show -json tfplan > plan.json
#   conftest test plan.json -p policy
package main

import rego.v1

# 누구에게나 열어도 되는 서비스 포트
public_ports := {"80", "443"}

# 밖으로 포워딩하면 안 되는 내부 포트 (DB, Redis, 앱, 모니터링)
internal_ports := {5432, 6379, 8000, 9090, 9100}

# 오퍼링별 vCPU. 학생 계정 한도는 동시 6 vCPU 다.
offering_vcpu := {"Small": 1, "Medium": 2}

max_vcpu := 6

max_instances := 6

required_tags := {"project", "owner", "role"}

# 삭제되지 않고 남는(만들어지거나 유지되는) 자원만 본다
planned(type) := [rc |
	some rc in input.resource_changes
	rc.type == type
	rc.mode == "managed"
	rc.change.actions != ["delete"]
]

# 규칙 1: 서비스 포트가 아닌 포트(SSH 등)는 0.0.0.0/0 에 열 수 없다
deny contains msg if {
	some rc in planned("cloudstack_firewall")
	some rule in rc.change.after.rule
	some port in rule.ports
	not port in public_ports
	"0.0.0.0/0" in rule.cidr_list
	msg := sprintf("%s: 포트 %s 를 0.0.0.0/0 에 열 수 없다 (SSH 등 관리 포트는 VPN 대역만 허용)", [rc.address, port])
}

# 규칙 2: DB·Redis·앱·모니터링 포트는 밖으로 포워딩할 수 없다
deny contains msg if {
	some rc in planned("cloudstack_port_forward")
	some fwd in rc.change.after.forward
	fwd.private_port in internal_ports
	msg := sprintf("%s: 내부 포트 %d 를 공용 IP 로 포워딩할 수 없다", [rc.address, fwd.private_port])
}

# 규칙 3: 인스턴스 수와 vCPU 합계가 계정 한도를 넘으면 안 된다
deny contains msg if {
	n := count(planned("cloudstack_instance"))
	n > max_instances
	msg := sprintf("인스턴스 %d대는 한도(%d대)를 넘는다", [n, max_instances])
}

deny contains msg if {
	some name in ["offering_lb", "offering_app", "offering_db"]
	value := input.variables[name].value
	not offering_vcpu[value]
	msg := sprintf("변수 %s = %q: 오퍼링은 Small 또는 Medium 만 허용한다", [name, value])
}

deny contains msg if {
	# 역할마다 노드가 2대씩이다
	total := sum([vcpu |
		some name in ["offering_lb", "offering_app", "offering_db"]
		vcpu := 2 * offering_vcpu[input.variables[name].value]
	])
	total > max_vcpu
	msg := sprintf("vCPU 합계 %d 는 한도(%d)를 넘는다", [total, max_vcpu])
}

# 규칙 4: 모든 인스턴스에 project, owner, role 태그가 있어야 한다
deny contains msg if {
	some rc in planned("cloudstack_instance")
	some tag in required_tags
	not rc.change.after.tags[tag]
	msg := sprintf("%s: 필수 태그 %q 가 없다", [rc.address, tag])
}

# 규칙 5: 밖으로 나가는 TCP 는 80, 443 만 열 수 있다
deny contains msg if {
	some rc in planned("cloudstack_egress_firewall")
	some rule in rc.change.after.rule
	rule.protocol == "tcp"
	some port in rule.ports
	not port in public_ports
	msg := sprintf("%s: 밖으로 나가는 TCP 포트 %s 는 허용하지 않는다 (80, 443 만)", [rc.address, port])
}

deny contains msg if {
	some rc in planned("cloudstack_egress_firewall")
	some rule in rc.change.after.rule
	rule.protocol == "all"
	msg := sprintf("%s: 밖으로 나가는 트래픽을 전부 허용할 수 없다", [rc.address])
}
