# Shared helpers for the stage scripts. ASCII only (Windows PowerShell 5.1 encoding safety).
$ErrorActionPreference = "Continue"
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
$OutputEncoding = [System.Text.Encoding]::UTF8

$script:Root   = Split-Path -Parent $PSScriptRoot
$script:TF     = Join-Path $script:Root "terraform"
$script:LogDir = Join-Path $script:Root "evidence\logs"
New-Item -ItemType Directory -Force -Path $script:LogDir | Out-Null

$script:IP = (& terraform "-chdir=$($script:TF)" output -raw public_ip)
if ((-not $script:IP) -and (-not $env:JARION_SKIP_IP)) {
    Write-Host "ERROR: cannot read public_ip (is the VPN up, was apply done?)" -ForegroundColor Red
    exit 1
}
$script:Ports   = @{ lb01 = 2201; lb02 = 2202; app01 = 2211; app02 = 2212; db01 = 2221; db02 = 2222 }
$script:SshOpts = @("-o", "BatchMode=yes", "-o", "StrictHostKeyChecking=accept-new", "-o", "ConnectTimeout=15", "-o", "ServerAliveInterval=30")

function Save-Line([string]$line) {
    Write-Host $line
    Add-Content -Path $script:LogFile -Value $line -Encoding UTF8
}

function Log([string]$text) {
    $line = "[{0}] {1}" -f (Get-Date -Format "yyyy-MM-dd HH:mm:ss"), $text
    Write-Host $line -ForegroundColor Cyan
    Add-Content -Path $script:LogFile -Value $line -Encoding UTF8
}

# Run a command on a node; output is shown live and appended to the stage log.
function Node([string]$node, [string]$cmd) {
    Log "$node> $cmd"
    & ssh @script:SshOpts -p $script:Ports[$node] "ubuntu@$($script:IP)" $cmd 2>&1 | ForEach-Object { Save-Line "$_" }
}

# Start a command on a node in the background (returns immediately).
function Node-Bg([string]$node, [string]$cmd) {
    Log "$node (background)> $cmd"
    & ssh @script:SshOpts -f -p $script:Ports[$node] "ubuntu@$($script:IP)" "nohup $cmd > /dev/null 2>&1 &" 2>&1 | Out-Null
}

# Copy the helper scripts to a node (/tmp/jarion-remote).
function Push-Remote([string]$node) {
    & ssh @script:SshOpts -p $script:Ports[$node] "ubuntu@$($script:IP)" "mkdir -p /tmp/jarion-remote" 2>&1 | Out-Null
    Get-ChildItem (Join-Path $PSScriptRoot "remote") -Filter *.sh | ForEach-Object {
        & scp @script:SshOpts -P $script:Ports[$node] $_.FullName "ubuntu@$($script:IP):/tmp/jarion-remote/" 2>&1 | Out-Null
    }
}

# terraform plan + apply with explicit variables. The plan text is saved as evidence.
function Apply-TF([string]$name, [string[]]$vars, [string[]]$extra = @()) {
    $tfArgs = @()
    foreach ($v in $vars) { $tfArgs += @("-var", $v) }
    $tfArgs += $extra
    $planTxt = Join-Path $script:LogDir "plan-$name.txt"
    Log "terraform plan ($name): $($vars -join ' ') $($extra -join ' ')"
    & terraform "-chdir=$($script:TF)" plan -no-color -input=false -out tfplan @tfArgs 2>&1 | ForEach-Object { "$_" } | Set-Content -Path $planTxt -Encoding UTF8
    Get-Content $planTxt -Encoding UTF8 | Where-Object { $_ -match '->|^Plan:|No changes|must be replaced|will be|Error' } | Select-Object -First 80 | ForEach-Object { Save-Line $_ }
    Log "terraform apply ($name)"
    $applyTxt = Join-Path $script:LogDir "apply-$name.txt"
    & terraform "-chdir=$($script:TF)" apply -no-color -input=false tfplan 2>&1 | ForEach-Object { "$_" } | Set-Content -Path $applyTxt -Encoding UTF8
    $ok = Select-String -Path $applyTxt -Pattern 'Apply complete' -Quiet
    Get-Content $applyTxt -Encoding UTF8 | Where-Object { $_ -match 'Apply complete|Error|error' } | Select-Object -First 10 | ForEach-Object { Save-Line $_ }
    if (-not $ok) {
        Log "ERROR: apply failed. Stop here and send evidence\logs\apply-$name.txt"
        exit 1
    }
}

# Run a command on a node and return its output as one string (also logged).
function Node-Out([string]$node, [string]$cmd) {
    $out = (& ssh @script:SshOpts -p $script:Ports[$node] "ubuntu@$($script:IP)" $cmd 2>&1 | ForEach-Object { "$_" }) -join "`n"
    return $out.Trim()
}

# Which load balancer holds the VIP right now.
function Get-VipHolder {
    foreach ($n in @("lb01", "lb02")) {
        $c = Node-Out $n "ip -4 addr | grep -c 192.168.50.10/"
        if ($c -eq "1") { return $n }
    }
    return "lb01"
}

function Wait-Sec([int]$sec, [string]$why) {
    Log "wait ${sec}s ($why)"
    Start-Sleep -Seconds $sec
}

# Final design values. Every apply passes all of them so that the state is explicit.
$script:Final = @{ perf_profile = "tuned"; ha_profile = "tuned"; db_primary = "db01"; egress_lockdown = "false" }
function Vars([hashtable]$override = @{}) {
    $h = $script:Final.Clone()
    foreach ($k in $override.Keys) { $h[$k] = $override[$k] }
    return @($h.Keys | Sort-Object | ForEach-Object { "$_=$($h[$_])" })
}
