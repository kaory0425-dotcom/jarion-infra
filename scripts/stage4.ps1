# Stage 4: availability. LB failover, app failure, DB failover + RPO, backup/restore, SLO.
# Run:  powershell -ExecutionPolicy Bypass -File .\scripts\stage4.ps1
. (Join-Path $PSScriptRoot "common.ps1")
$script:LogFile = Join-Path $script:LogDir "stage4-availability.txt"
Log "=== stage 4 start ==="
Push-Remote "db02"

# why did the uncached 4000 RPS run fail? look at the nginx error logs on both load balancers
foreach ($n in @("lb01", "lb02")) {
    Node $n "echo worker_connections-not-enough: `$(sudo grep -c 'worker_connections are not enough' /var/log/nginx/error.log); echo upstream-timed-out: `$(sudo grep -c 'upstream timed out' /var/log/nginx/jarion_error.log); grep -E 'worker_connections|worker_processes' /etc/nginx/nginx.conf; sudo tail -n 3 /var/log/nginx/error.log | cut -c1-200"
}

# make sure the final design is applied (perf tuned, ha tuned)
Apply-TF "stage4-final-design" (Vars)
Wait-Sec 20 "settle"

# --- 4-1 LB failover x3: stop nginx on the VIP holder ---
foreach ($i in 1..3) {
    $holder = Get-VipHolder
    Log "--- 4-1 LB failover run $i (VIP holder: $holder) ---"
    Node "db02" "bash /tmp/jarion-remote/bg-probe.sh lb-failover-$i 40 /"
    Wait-Sec 8 "baseline before injection"
    Node $holder "date '+%F %T.%3N INJECT: stop nginx on VIP holder'; sudo systemctl stop nginx"
    Wait-Sec 36 "observe"
    Node "db02" "bash /tmp/jarion-remote/probe-result.sh lb-failover-$i"
    Node $holder "sudo systemctl start nginx; date '+%F %T cleanup: nginx started again'"
    Log "VIP holder after run ${i}: $(Get-VipHolder)"
    Wait-Sec 10 "settle"
}

# --- 4-2 app failure x3: freeze the app process on app01 ---
foreach ($i in 1..3) {
    Log "--- 4-2 app failure run $i ---"
    Node "db02" "bash /tmp/jarion-remote/bg-probe.sh app-failover-$i 40 /"
    Wait-Sec 8 "baseline before injection"
    Node "app01" "date '+%F %T.%3N INJECT: freeze jarion-app (SIGSTOP)'; sudo systemctl kill -s STOP jarion-app"
    Wait-Sec 36 "observe"
    Node "db02" "bash /tmp/jarion-remote/probe-result.sh app-failover-$i"
    Node "app01" "sudo systemctl kill -s CONT jarion-app; date '+%F %T cleanup: app resumed'"
    Wait-Sec 75 "nginx puts app01 back after fail_timeout (60s)"
}

# --- 4-3 DB failover: stop primary, promote standby, check lost writes ---
Log "--- 4-3 DB failover ---"
Node "db01" "sudo jarion-reset"
Node "db02" "bash /tmp/jarion-remote/bg-probe.sh db-failover 90 /api/events/3/reserve --write"
Wait-Sec 12 "baseline before injection"
Node "db01" "date '+%F %T.%3N INJECT: stop postgresql on primary'; sudo systemctl stop postgresql"
Wait-Sec 5 "operator reaction time (scripted)"
Node "db02" "sudo jarion-pg-promote"
Wait-Sec 75 "observe until probe ends"
Node "db02" "bash /tmp/jarion-remote/probe-result.sh db-failover"
Node "db02" "sudo jarion-rpo-check /opt/jarion/tests/results/db-failover.csv"
Node "db02" "sudo jarion-db-status"

# switch back so that db01 is primary again (planned switchover, no data loss)
Log "--- 4-3b switch back to db01 ---"
Node "db01" "sudo jarion-pg-rejoin 192.168.50.32 --yes"
Wait-Sec 10 "db01 catches up as standby"
Node "db02" "date '+%F %T planned switchover: stop db02'; sudo systemctl stop postgresql"
Node "db01" "sudo jarion-pg-promote"
Node "db02" "sudo jarion-pg-rejoin 192.168.50.31 --yes"
Wait-Sec 5 "settle"
Node "db01" "sudo jarion-db-status"
Node "db02" "sudo jarion-db-status"

# --- 4-4 backup and restore drill ---
Log "--- 4-4 backup / restore drill ---"
Node "db02" "sudo jarion-backup"
Node "db02" "sudo jarion-restore-drill"
Node "db02" "sudo tail -n 5 /var/log/jarion/backup.log; ls -la /var/backups/jarion | tail -n 6"

# --- 4-5 SLO: 5 minutes of steady load ---
Log "--- 4-5 SLO steady load (5 min) ---"
Node "db02" "cd /opt/jarion/tests && ./run.sh steady slo -e RATE=50 -e DURATION=5m > /dev/null 2>&1; bash /tmp/jarion-remote/summary.sh steady-slo"
Node "db02" "bash /tmp/jarion-remote/sli.sh 5"
Node "db02" "bash /tmp/jarion-remote/cpu.sh 5"
Log "=== stage 4 done. Log: $($script:LogFile) ==="
