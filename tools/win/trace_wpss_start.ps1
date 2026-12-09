# Elevated. One G75/G76 AUTH attempt; no device/driver changes.
# -NoStart: plain 60 s capture only (re-trace while WPSS already running).
[CmdletBinding()]
param([switch]$NoStart)
$ErrorActionPreference = 'Stop'
$session = 'GarnetWpssStart'
$etl = "C:\drivers\GarnetWpssStart-$((Get-Date).ToString('yyyyMMdd-HHmmss')).etl"
$providers = @(
    '{8626d8e5-081f-48d7-a01a-040ef269652b}',
    '{8601dcb7-ca1a-48b7-91b4-e113b7d2a655}',
    '{bb6f5b93-635c-47be-816f-e895e77064a8}',
    '{8cb2c430-3aa3-455e-a4c4-328719e67055}'
)
function Logman([string[]]$Arguments) {
    & logman.exe @Arguments
    if ($LASTEXITCODE -ne 0) { throw "logman failed ($LASTEXITCODE): $Arguments" }
}
$started = $false
try {
    Logman @('start', $session, '-ets', '-o', $etl, '-bs', '1024', '-nb', '64', '256', '-p', $providers[0], '0xffffffff', '0xff')
    $started = $true
    foreach ($provider in $providers[1..3]) {
        Logman @('update', $session, '-ets', '-p', $provider, '0xffffffff', '0xff')
    }
    if ($NoStart) {
        Start-Sleep -Seconds 60
    } else {
        try {
            & 'C:\drivers\start_wifi_after_wpss.ps1' -StartScript 'C:\drivers\start_wpss_deferred.ps1' -LookupScript 'C:\drivers\qrtr_lookup.ps1'
        } finally {
            Start-Sleep -Seconds 30
            & powershell.exe -NoProfile -File 'C:\drivers\qrtr_lookup.ps1' -Scan
            if ($LASTEXITCODE -ne 0) { Write-Warning 'Final QRTR scan failed.' }
        }
    }
} finally {
    if ($started) { & logman.exe stop $session -ets; if ($LASTEXITCODE -ne 0) { Write-Warning 'Trace stop failed.' } }
    Write-Host "ETL: $etl"
}
