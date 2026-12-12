# 자리온 VIP 이중화 (VRRP, 유니캐스트).
# 두 노드 모두 BACKUP + nopreempt 로 시작한다. 우선순위가 높은 쪽이 처음에 VIP를 갖고,
# 한 번 넘어간 VIP는 원래 노드가 살아나도 다시 빼앗지 않는다(불필요한 순단 방지).
global_defs {
    router_id @@NODE_NAME@@
    enable_script_security
    script_user root
}

@@TRACK_SCRIPT_DEF@@

vrrp_instance VI_JARION {
    state BACKUP
    nopreempt
    interface @@IFACE@@
    virtual_router_id 51
    priority @@VRRP_PRIORITY@@
    advert_int 1
    unicast_src_ip @@SELF_IP@@
    unicast_peer {
        @@PEER_IP@@
    }
    authentication {
        auth_type PASS
        auth_pass @@VRRP_AUTH_PASS@@
    }
    virtual_ipaddress {
        @@VIP@@/24
    }
@@TRACK_SCRIPT_USE@@
}
