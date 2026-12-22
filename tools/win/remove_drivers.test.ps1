# Self-check of remove_drivers.ps1 on Linux with a simulated Windows: pwsh -NoProfile -File remove_drivers.test.ps1
param($Case)
$ErrorActionPreference = 'Stop'
if (-not $Case) {
    $want = @{
        'list'     = '^(?!.*(DISABLE|PNP|SC |DEL)).*oem1.inf=qcgpio7280.inf.*$'
        'no'       = '^(?!.*(DISABLE|PNP|SC |DEL)).*Cancelled'
        'loaded'   = '^(?!.*(PNP|SC |DEL|DISABLE BthMini)).*DISABLE qcwlan.*DISABLE qcgpio.*RUN 1 FINISHED'
        'stopped'  = '^(?!.*(DISABLE|oem0|BthMini)).*PNP /delete-driver oem2.inf.*PNP /delete-driver oem1.inf.*SC delete qcgpio.*DEL .*You can open DRIVERS.cmd'
        'reboot'   = 'KEY.*REMOVED. Restart Windows'
        'fail'     = '^(?!.*(SC |DEL|REMOVED)).*SOMETHING FAILED'
        'leftover' = '^(?!.*REMOVED).*not removed.*SOMETHING FAILED'
    }
    foreach ($c in $want.Keys) {
        $out = (pwsh -NoProfile -File $PSCommandPath $c) -join ' '
        if ($out -cnotmatch $want[$c]) { throw "FAIL ${c}: $out" }
        "ok   $c"
    }
    'ALL OK'
    return
}
$global:case = $Case; $global:done = $false; $global:LASTEXITCODE = 0
$code = [IO.File]::ReadAllText("$PSScriptRoot/remove_drivers.ps1") -replace '\[Microsoft\.Win32\.Registry\].*Close\(\)', "'KEY' | Out-Host"
$file = Join-Path ([IO.Path]::GetTempPath()) "garnet-remove-$PID.ps1"
[IO.File]::WriteAllText($file, $code)
function Split-Path($Path, [switch]$Leaf) { ($Path -split '[\\/]')[-1] }
function Test-Path($LiteralPath) {
    if ($LiteralPath -like 'HKLM:*') { return -not $done -and $LiteralPath -match '\\(qcgpio|qcwlan|BthMini)$' }
    -not $done -and $LiteralPath -like '*minipep*'
}
function Get-WindowsDriver { if (-not $done -or $case -eq 'leftover') { foreach ($i in 'oem0:prnms009', 'oem1:qcgpio7280', 'oem2:qcwlan7180-garnet') { $d, $n = $i -split ':'; [pscustomobject]@{ Driver = "$d.inf"; OriginalFileName = "C:\x\$n.inf" } } } }
function Get-CimInstance($c) { if ($c -eq 'Win32_SystemDriver') { [pscustomobject]@{ Name = 'qcgpio'; State = $(if ($case -in 'loaded', 'no', 'list') { 'Running' } else { 'Stopped' }) } } }
function Get-ChildItem { } function New-Item { } function Start-Transcript { } function Stop-Transcript { } function Write-VolumeCache { } function Start-Sleep { }
function Set-ItemProperty($LiteralPath, $Name, $Value, $Type) { "DISABLE $(Split-Path $LiteralPath)" | Out-Host }
function Remove-Item($p) { "DEL $p" | Out-Host }
function Read-Host($p) { if ($p -like 'Remove all*' -and $case -ne 'no') { 'y' } }
function pnputil.exe { "PNP $args"; $global:LASTEXITCODE = switch ($case) { 'reboot' { 3010 } 'fail' { 5 } default { 0 } }; if ($args[0] -eq '/scan-devices') { $global:done = $true } }
function sc.exe { "SC $args"; $global:LASTEXITCODE = 0 }
function takeown.exe { } function icacls.exe { }
try { & $file -List:($case -eq 'list') } finally { [IO.File]::Delete($file) }
