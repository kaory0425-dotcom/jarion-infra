# 정책 단위 시험. 일부러 규칙을 어긴 plan 을 넣어 실제로 걸러지는지 확인한다.
#   conftest verify -p policy
package main

import rego.v1

instance(name, tags) := {
	"address": sprintf("cloudstack_instance.node[%q]", [name]),
	"mode": "managed",
	"type": "cloudstack_instance",
	"change": {"actions": ["create"], "after": {"name": name, "tags": tags}},
}

good_tags := {"project": "jarion", "owner": "20240000", "role": "lb"}

firewall(rules) := {
	"address": "cloudstack_firewall.main",
	"mode": "managed",
	"type": "cloudstack_firewall",
	"change": {"actions": ["create"], "after": {"rule": rules}},
}

port_forward(forwards) := {
	"address": "cloudstack_port_forward.main",
	"mode": "managed",
	"type": "cloudstack_port_forward",
	"change": {"actions": ["create"], "after": {"forward": forwards}},
}

egress(rules) := {
	"address": "cloudstack_egress_firewall.main",
	"mode": "managed",
	"type": "cloudstack_egress_firewall",
	"change": {"actions": ["create"], "after": {"rule": rules}},
}

small_vars := {
	"offering_lb": {"value": "Small"},
	"offering_app": {"value": "Small"},
	"offering_db": {"value": "Small"},
}

good_plan := {
	"variables": small_vars,
	"resource_changes": [
		instance("lb01", good_tags),
		instance("app01", good_tags),
		firewall([
			{"cidr_list": ["10.8.0.0/24"], "protocol": "tcp", "ports": ["2201", "2202"]},
			{"cidr_list": ["0.0.0.0/0"], "protocol": "tcp", "ports": ["80"]},
		]),
		port_forward([
			{"protocol": "tcp", "private_port": 22, "public_port": 2201},
			{"protocol": "tcp", "private_port": 80, "public_port": 80},
		]),
		egress([
			{"cidr_list": ["192.168.50.0/24"], "protocol": "udp", "ports": ["53", "123"]},
			{"cidr_list": ["192.168.50.0/24"], "protocol": "tcp", "ports": ["80", "443"]},
		]),
	],
}

test_good_plan_passes if {
	count(deny) == 0 with input as good_plan
}

test_ssh_open_to_world_denied if {
	bad := {"variables": small_vars, "resource_changes": [firewall([{"cidr_list": ["0.0.0.0/0"], "protocol": "tcp", "ports": ["2201"]}])]}
	some msg in deny with input as bad
	contains(msg, "0.0.0.0/0")
}

test_http_open_to_world_allowed if {
	ok := {"variables": small_vars, "resource_changes": [firewall([{"cidr_list": ["0.0.0.0/0"], "protocol": "tcp", "ports": ["80"]}])]}
	count(deny) == 0 with input as ok
}

test_db_port_forward_denied if {
	bad := {"variables": small_vars, "resource_changes": [port_forward([{"protocol": "tcp", "private_port": 5432, "public_port": 5432}])]}
	some msg in deny with input as bad
	contains(msg, "5432")
}

test_too_many_instances_denied if {
	seven := [instance(sprintf("n%d", [i]), good_tags) | some i in numbers.range(1, 7)]
	some msg in deny with input as {"variables": small_vars, "resource_changes": seven}
	contains(msg, "한도")
}

test_deleted_instances_not_counted if {
	gone := [object.union(instance(sprintf("n%d", [i]), good_tags), {"change": {"actions": ["delete"], "after": null}}) | some i in numbers.range(1, 7)]
	count(deny) == 0 with input as {"variables": small_vars, "resource_changes": gone}
}

test_vcpu_over_quota_denied if {
	vars := object.union(small_vars, {"offering_db": {"value": "Medium"}})
	some msg in deny with input as {"variables": vars, "resource_changes": []}
	contains(msg, "vCPU")
}

test_unknown_offering_denied if {
	vars := object.union(small_vars, {"offering_app": {"value": "XLarge"}})
	some msg in deny with input as {"variables": vars, "resource_changes": []}
	contains(msg, "XLarge")
}

test_missing_tag_denied if {
	bad := {"variables": small_vars, "resource_changes": [instance("lb01", {"project": "jarion", "owner": "20240000"})]}
	some msg in deny with input as bad
	contains(msg, "role")
}

test_wide_egress_denied if {
	bad := {"variables": small_vars, "resource_changes": [egress([{"cidr_list": ["192.168.50.0/24"], "protocol": "tcp", "ports": ["22"]}])]}
	some msg in deny with input as bad
	contains(msg, "TCP 포트 22")
}

test_egress_all_denied if {
	bad := {"variables": small_vars, "resource_changes": [egress([{"cidr_list": ["192.168.50.0/24"], "protocol": "all"}])]}
	some msg in deny with input as bad
	contains(msg, "전부")
}
