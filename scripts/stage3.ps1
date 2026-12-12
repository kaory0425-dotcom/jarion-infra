# Stage 3: performance, before (baseline) and after (tuned).
# Run:  powershell -ExecutionPolicy Bypass -File .\scripts\stage3.ps1
. (Join-Path $PSScriptRoot "common.ps1")
$script:LogFile = Join-Path $script:LogDir "stage3-perf.txt"
Log "=== stage 3 start (public ip $($script:IP)) ==="
Push-Remote "db02"

# --- baseline: 500 and 2000 RPS were already measured by hand; finish the rest ---
Node "db02" "bash /tmp/jarion-remote/summary.sh read-ramp-baseline"
Node "db02" "bash /tmp/jarion-remote/summary.sh read-ramp-baseline-2000"
Node "db02" "bash /tmp/jarion-remote/summary.sh open-rush-baseline"
Node "db02" "bash /tmp/jarion-remote/perf.sh baseline rest"

# --- switch to tuned (cache on) ---
Apply-TF "perf-tuned" @("perf_profile=tuned")
Start-Sleep -Seconds 20
Node "db01" "sudo jarion-reset"
Node "db02" "bash /tmp/jarion-remote/perf.sh tuned full"
Node "db01" "sudo jarion-reset"
Node "db02" "bash /tmp/jarion-remote/rush.sh tuned"
Node "db01" "sudo jarion-db-status"
Node "lb01" "sudo jarion-lb-stats 25"
Node "lb02" "sudo jarion-lb-stats 25"
Log "=== stage 3 done. Log: $($script:LogFile) ==="
