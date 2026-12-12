# Stage 6: reproducibility. Save results, destroy everything, apply again, smoke test.
# Run:  powershell -ExecutionPolicy Bypass -File .\scripts\stage6.ps1
. (Join-Path $PSScriptRoot "common.ps1")
$script:LogFile = Join-Path $script:LogDir "stage6-reproduce.txt"
Log "=== stage 6 start ==="

# 1) bring the raw result files to the PC before the servers disappear
$res = Join-Path $script:Root "evidence\results"
New-Item -ItemType Directory -Force -Path $res | Out-Null
& scp @script:SshOpts -P 2222 -r "ubuntu@$($script:IP):/opt/jarion/tests/results/*" $res 2>&1 | Out-Null
Log "result files copied: $((Get-ChildItem $res | Measure-Object).Count)"

# 2) destroy
$tfArgs = @(); foreach ($v in (Vars)) { $tfArgs += @("-var", $v) }
$t0 = Get-Date
Log "terraform destroy"
& terraform "-chdir=$($script:TF)" destroy -no-color -input=false -auto-approve @tfArgs 2>&1 | ForEach-Object { "$_" } | Set-Content -Path (Join-Path $script:LogDir "destroy.txt") -Encoding UTF8
Get-Content (Join-Path $script:LogDir "destroy.txt") -Encoding UTF8 | Where-Object { $_ -match 'Destroy complete|Error' } | ForEach-Object { Save-Line $_ }
Log ("destroy took {0:N0} seconds" -f ((Get-Date) - $t0).TotalSeconds)
if (-not (Select-String -Path (Join-Path $script:LogDir "destroy.txt") -Pattern 'Destroy complete' -Quiet)) { Log "ERROR: destroy failed. Send evidence\logs\destroy.txt"; exit 1 }

# 3) apply again from nothing
$t1 = Get-Date
Apply-TF "reproduce-from-scratch" (Vars)
Log ("apply took {0:N0} seconds" -f ((Get-Date) - $t1).TotalSeconds)

# 4) check
$script:IP = (& terraform "-chdir=$($script:TF)" output -raw public_ip)
Log "public ip after re-apply: $($script:IP)"
Wait-Sec 20 "settle"
Node "db02" "cd /opt/jarion/tests && ./run.sh smoke after-reapply 2>&1 | grep -E 'checks'"
Node "db02" "sudo jarion-db-status"
Log "=== stage 6 done. Log: $($script:LogFile) ==="
