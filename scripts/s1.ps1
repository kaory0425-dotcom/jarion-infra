# Scenario S1: part of the servers stop at night. Same injections before/after the design change.
# Run:  powershell -ExecutionPolicy Bypass -File .\scripts\s1.ps1
. (Join-Path $PSScriptRoot "common.ps1")
$script:LogFile = Join-Path $script:LogDir "s1-outage.txt"
Log "=== S1 start ==="
Push-Remote "db02"

function Run-Phase([string]$label, [bool]$manualRecovery) {
    $holder = Get-VipHolder
    Log "--- phase $label (VIP holder: $holder, manual recovery: $manualRecovery) ---"
    Node "db02" "bash /tmp/jarion-remote/bg-steady.sh $label 50 5m /"
    Node "db02" "bash /tmp/jarion-remote/bg-probe.sh $label 295 /"
    Wait-Sec 30 "normal operation"

    Node "app01" "date '+%F %T.%3N INJECT A: app01 app frozen (SIGSTOP)'; sudo systemctl kill -s STOP jarion-app"
    Wait-Sec 45 "observe A"
    Node "db02" "bash /tmp/jarion-remote/sli.sh 2"
    Wait-Sec 45 "observe A"
    if ($manualRecovery) { Node "app01" "sudo systemctl kill -s CONT jarion-app; date '+%F %T.%3N MANUAL RECOVERY A: app resumed by operator'" }
    else                 { Node "app01" "sudo systemctl kill -s CONT jarion-app; date '+%F %T.%3N cleanup A: app resumed (service had already recovered by itself)'" }
    Wait-Sec 30 "normal operation"

    Node $holder "date '+%F %T.%3N INJECT B: nginx stopped on VIP holder'; sudo systemctl stop nginx"
    Wait-Sec 60 "observe B"
    if ($manualRecovery) { Node $holder "sudo systemctl start nginx; date '+%F %T.%3N MANUAL RECOVERY B: nginx started by operator'" }
    else                 { Node $holder "sudo systemctl start nginx; date '+%F %T.%3N cleanup B: nginx started (VIP had already moved)'" }
    Log "VIP holder now: $(Get-VipHolder)"
    Wait-Sec 100 "until load and probe finish"

    Node "db02" "bash /tmp/jarion-remote/probe-result.sh $label"
    Node "db02" "bash /tmp/jarion-remote/summary.sh steady-$label"
    Node "db02" "bash /tmp/jarion-remote/sli.sh 6"
    Node "db02" "grep -c ',0,' /opt/jarion/tests/results/$label.csv; echo '(rows above = failed probe requests)'"
}

# before: nginx / keepalived close to defaults
Apply-TF "s1-before-ha-baseline" (Vars @{ ha_profile = "baseline" })
Wait-Sec 20 "settle"
Run-Phase "s1-before" $true

# design change through Terraform
Apply-TF "s1-after-ha-tuned" (Vars)
Wait-Sec 75 "settle (app01 back in rotation)"
Run-Phase "s1-after" $false
Log "=== S1 done. Log: $($script:LogFile) ==="
