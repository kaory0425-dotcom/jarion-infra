# Stage 7: static checks that run on this PC + a sanitized plan for the policy check.
# Run:  powershell -ExecutionPolicy Bypass -File .\scripts\stage7.ps1
. (Join-Path $PSScriptRoot "common.ps1")
$script:LogFile = Join-Path $script:LogDir "stage7-checks.txt"
Log "=== stage 7 start ==="
Log "terraform version"; (& terraform version) | ForEach-Object { Save-Line "$_" }
Log "terraform fmt -check -recursive"
& terraform "-chdir=$($script:TF)" fmt -check -recursive 2>&1 | ForEach-Object { Save-Line "$_" }
Save-Line "fmt exit code: $LASTEXITCODE (0 = formatted)"
Log "terraform validate"
& terraform "-chdir=$($script:TF)" validate -no-color 2>&1 | ForEach-Object { Save-Line "$_" }

# plan as JSON, then keep only what the policies look at (no secrets, no state)
$tfArgs = @(); foreach ($v in (Vars)) { $tfArgs += @("-var", $v) }
& terraform "-chdir=$($script:TF)" plan -no-color -input=false -out tfplan @tfArgs 2>&1 | Select-String -Pattern 'Plan:|No changes' | ForEach-Object { Save-Line $_.Line }
$raw = (& terraform "-chdir=$($script:TF)" show -json tfplan) -join "`n" | ConvertFrom-Json
$keep = @("cloudstack_instance", "cloudstack_firewall", "cloudstack_port_forward", "cloudstack_egress_firewall")
$changes = @()
foreach ($rc in $raw.resource_changes) {
    if ($keep -contains $rc.type) {
        $after = $rc.change.after
        if ($rc.type -eq "cloudstack_instance") { $after = @{ name = $after.name; tags = $after.tags; ip_address = $after.ip_address } }
        $changes += @{ address = $rc.address; mode = $rc.mode; type = $rc.type; change = @{ actions = $rc.change.actions; after = $after } }
    }
}
$vars = @{}
foreach ($n in @("offering_lb", "offering_app", "offering_db")) { $vars[$n] = @{ value = $raw.variables.$n.value } }
$out = @{ variables = $vars; resource_changes = $changes } | ConvertTo-Json -Depth 12
[System.IO.File]::WriteAllText((Join-Path $script:LogDir "plan-sanitized.json"), $out, (New-Object System.Text.UTF8Encoding($false)))
Log "sanitized plan written: $($changes.Count) resources"
Log "=== stage 7 done. Log: $($script:LogFile) ==="
