# Runs S1, S4 and the static checks one after another. Stops at the first failure.
# Stage 6 (destroy + re-apply) is NOT included on purpose: run it after the logs were checked.
# Run:  powershell -ExecutionPolicy Bypass -File .\scripts\run-rest.ps1
foreach ($s in @("s1.ps1", "s4.ps1", "stage7.ps1")) {
    Write-Host "########## $s ##########" -ForegroundColor Yellow
    & powershell -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot $s)
    if ($LASTEXITCODE -ne 0) {
        Write-Host "STOPPED: $s failed (exit code $LASTEXITCODE). Do not continue; report this." -ForegroundColor Red
        exit 1
    }
}
Write-Host "########## ALL DONE (S1, S4, checks). Next: stage6 after the logs are reviewed ##########" -ForegroundColor Green
