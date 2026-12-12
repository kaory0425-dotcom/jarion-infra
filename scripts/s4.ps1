# Scenario S4: suspicious outbound traffic and a leaked secret (dummy secret, documentation address only).
# Run:  powershell -ExecutionPolicy Bypass -File .\scripts\s4.ps1
. (Join-Path $PSScriptRoot "common.ps1")
$script:LogFile = Join-Path $script:LogDir "s4-secret-leak.txt"
Log "=== S4 start ==="
Push-Remote "db02"
# scenario scripts go to the app nodes
foreach ($n in @("app01", "app02")) {
    & ssh @script:SshOpts -p $script:Ports[$n] "ubuntu@$($script:IP)" "mkdir -p /tmp/jarion-s4" 2>&1 | Out-Null
    Get-ChildItem (Join-Path $script:Root "scenarios\s4-secret-leak") -Filter *.sh | ForEach-Object {
        & scp @script:SshOpts -P $script:Ports[$n] $_.FullName "ubuntu@$($script:IP):/tmp/jarion-s4/" 2>&1 | Out-Null
    }
}

Apply-TF "s4-start-final-design" (Vars)
Node "db02" "bash /tmp/jarion-remote/bg-probe.sh s4-service 900 /api/events"

Log "--- 1 reproduce (incident start) ---"
Node "app02" "sudo bash /tmp/jarion-s4/plant.sh | sed -E 's/(DUMMY-NOT-A-REAL-KEY-.{6}).*/\1****/'"
Wait-Sec 200 "let outbound attempts accumulate"

Log "--- 2 detect and investigate ---"
Node "app02" "sudo bash /tmp/jarion-s4/detect.sh 10"
Node "app01" "sudo bash /tmp/jarion-s4/detect.sh 10"
Node "app02" "date '+%F %T egress test before lockdown:'; curl -m 6 -sI http://archive.ubuntu.com | head -n 1 || echo BLOCKED-or-timeout"
Node "app02" "sudo bash /tmp/jarion-s4/old-password.sh save"

Log "--- 3 contain: egress lockdown through Terraform ---"
Apply-TF "s4-egress-lockdown" (Vars @{ egress_lockdown = "true" })
Node "app02" "date '+%F %T egress test after lockdown:'; curl -m 6 -sI http://archive.ubuntu.com | head -n 1 || echo BLOCKED-or-timeout"

Log "--- 4 eradicate ---"
Node "app02" "sudo bash /tmp/jarion-s4/cleanup.sh"

Log "--- 5 rotate the three exposed passwords through Terraform ---"
Apply-TF "s4-rotate-secrets" (Vars @{ egress_lockdown = "true" }) @("-replace=random_password.db_app", "-replace=random_password.redis", "-replace=random_password.db_repl")
Node "app02" "sudo bash /tmp/jarion-s4/old-password.sh check"

Log "--- 6 verify ---"
Wait-Sec 200 "clean observation window"
Node "app02" "sudo bash /tmp/jarion-s4/detect.sh 3"
Node "db02" "sudo jarion-db-status"
Node "db02" "cd /opt/jarion/tests && ./run.sh smoke s4-after 2>&1 | grep -E 'checks'"
Node "db02" "pkill -INT -f 'prob[e].py.*s4-service' ; sleep 2; bash /tmp/jarion-remote/probe-result.sh s4-service"
Log "=== S4 done (egress stays locked down). Log: $($script:LogFile) ==="
