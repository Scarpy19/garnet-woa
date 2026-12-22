# Self-check of first_run.ps1 on Linux with a simulated Windows: pwsh -NoProfile -File first_run.test.ps1
param($Case)
$ErrorActionPreference = 'Stop'
if (-not $Case) {
    # first_run.ps1 ends with exit, so each case runs in its own process.
    $want = @{
        plain    = 'CHILD -Read.*CHILD none.*RUN 1 FINISHED'
        defender = 'CHILD -Read.*OPEN.*CHILD -Defender.*RUN 1 FINISHED'
        failed   = '^(?!.*CHILD -Read).*CHILD none.*SOMETHING FAILED'
        rebooted = 'CHILD -Read.*RUN 2 FINISHED'
    }
    foreach ($c in $want.Keys) {
        $out = (pwsh -NoProfile -File $PSCommandPath $c) -join ' '
        if ($out -notmatch $want[$c]) { throw "FAIL ${c}: $out" }
        "ok   $c"
    }
    'ALL OK'
    return
}
$dir = Join-Path ([IO.Path]::GetTempPath()) "garnet-first-run-$PID"
[void][IO.Directory]::CreateDirectory($dir)
Copy-Item (Join-Path $PSScriptRoot first_run.ps1) $dir
$global:case = $Case; $global:tamper = $true
function Test-Path($LiteralPath) { $case -in 'failed', 'rebooted' }
function Get-Item($LiteralPath) { [pscustomobject]@{ LastWriteTime = [datetime]$(if ($case -eq 'rebooted') { '2026-01-01' } else { '2026-01-03' }) } }
function Get-CimInstance($c) {
    if ($c -eq 'Win32_OperatingSystem') { [pscustomobject]@{ LastBootUpTime = [datetime]'2026-01-02' } }
    else { [pscustomobject]@{ Name = 'x'; PNPDeviceID = 'ACPI\X'; ConfigManagerErrorCode = 28 } }
}
function Get-MpComputerStatus { [pscustomobject]@{ IsTamperProtected = $tamper } }
function Start-Process($x) { "OPEN $x" | Out-Host; $global:tamper = $false }
function Read-Host($p) { if ($p -like 'Turn Defender*' -and $case -eq 'defender') { 'y' } else { '' } }
function powershell.exe { "CHILD $(if ($args[-1] -like '-*') { $args[-1] } else { 'none' })"; $global:LASTEXITCODE = [int]($case -eq 'failed') }
try { & (Join-Path $dir first_run.ps1) } finally { [IO.Directory]::Delete($dir, $true) }
