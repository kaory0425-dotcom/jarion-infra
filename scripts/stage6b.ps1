# Stage 6 (second attempt): destroy everything and apply again from nothing, then smoke test.
# Result files were already copied to evidence\results by the first attempt.
# Run:  powershell -ExecutionPolicy Bypass -File .\scripts\stage6b.ps1
$env:JARION_SKIP_IP = "1"
. (Join-Path $PSScriptRoot "common.ps1")
$script:LogFile = Join-Path $script:LogDir "stage6-reproduce.txt"
Log "=== stage 6 second attempt start (after fixing the egress rule ordering) ==="

$tfArgs = @(); foreach ($v in (Vars)) { $tfArgs += @("-var", $v) }
$t0 = Get-Date
Log "terraform destroy"
& terraform "-chdir=$($script:TF)" destroy -no-color -input=false -auto-approve @tfArgs 2>&1 | ForEach-Object { "$_" } | Set-Content -Path (Join-Path $script:LogDir "destroy-2.txt") -Encoding UTF8
Get-Content (Join-Path $script:LogDir "destroy-2.txt") -Encoding UTF8 | Where-Object { $_ -match 'Destroy complete|Error' } | ForEach-Object { Save-Line $_ }
Log ("destroy took {0:N0} seconds" -f ((Get-Date) - $t0).TotalSeconds)
if (-not (Select-String -Path (Join-Path $script:LogDir "destroy-2.txt") -Pattern 'Destroy complete' -Quiet)) { Log "ERROR: destroy failed. Send evidence\logs\destroy-2.txt"; exit 1 }

$t1 = Get-Date
Apply-TF "reproduce-from-scratch-2" (Vars)
Log ("apply took {0:N0} seconds" -f ((Get-Date) - $t1).TotalSeconds)

$script:IP = (& terraform "-chdir=$($script:TF)" output -raw public_ip)
Log "public ip after re-apply: $($script:IP)"
# the servers are new, so their SSH host keys changed: forget the old ones
foreach ($port in $script:Ports.Values) { & ssh-keygen -R "[$($script:IP)]:$port" 2>&1 | Out-Null }
Wait-Sec 20 "settle"
Node "db02" "cd /opt/jarion/tests && ./run.sh smoke after-reapply 2>&1 | grep -E 'checks'"
Node "db02" "sudo jarion-db-status"
Node "lb01" "sudo ufw status | head -n 12"
Log "=== stage 6 done. Log: $($script:LogFile) ==="
