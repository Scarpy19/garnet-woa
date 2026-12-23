# garnet-gpu: runs one client against the driver that gpu_m2.ps1 already started, then checks for new WHEA events. Elevated.
# Never loads the driver and never retries. Every new kind of GPU work needs the user's approval.
# Example: gpu_client.ps1 -Exe C:\drivers\garnet-gpu-m2\gpu_m3.exe -Arguments 'C:\drivers\garnet-gpu-m2 reuse 100'
param([Parameter(Mandatory = $true)][string]$Exe, [string]$Arguments = '', [int]$TimeoutSec = 120)
$ErrorActionPreference = 'Stop'
if ((Get-Service GarnetGpu).Status -ne 'Running') { throw 'GarnetGpu is not running' }
$boot = (Get-CimInstance Win32_OperatingSystem).LastBootUpTime
$log = '{0}_{1:yyyyMMdd_HHmmss}' -f ($Exe -replace '\.exe$', ''), (Get-Date)
"exe $((Get-FileHash $Exe).Hash) args [$Arguments] boot $($boot.ToString('s')) now $((Get-Date).ToString('s'))"
$start = @{ FilePath = $Exe; WorkingDirectory = (Split-Path $Exe); PassThru = $true; NoNewWindow = $true; RedirectStandardOutput = "$log.out"; RedirectStandardError = "$log.err" }
if ($Arguments) { $start.ArgumentList = $Arguments }
$p = Start-Process @start
$null = $p.Handle # keeps ExitCode readable
$ended = $p.WaitForExit($TimeoutSec * 1000)
if (-not $ended) { $p | Stop-Process -Force }
Get-Content "$log.out", "$log.err"
Start-Sleep 2
try { $whea = @(Get-WinEvent -FilterHashtable @{ LogName = 'System'; ProviderName = 'Microsoft-Windows-WHEA-Logger'; StartTime = $boot }).Count }
catch { if ($_.FullyQualifiedErrorId -notlike 'NoMatchingEventsFound*') { throw }; $whea = 0 }
$trace = (Get-ItemProperty HKLM:\SOFTWARE\GarnetGpu).Trace
"exit $(if ($ended) { $p.ExitCode } else { 'TIMEOUT' }) whea since boot $whea trace failure line $([BitConverter]::ToUInt32($trace, 4))"
if ($ended -and $p.ExitCode -eq 0 -and -not $whea) { 'RESULT PASS' } else { 'RESULT FAIL'; exit 1 }
