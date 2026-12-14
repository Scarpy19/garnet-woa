# Read-only: boot time, uptime, WHEA + System Critical/Error counts since boot, probe service presence.
$ErrorActionPreference = 'Stop'
$os = Get-CimInstance Win32_OperatingSystem
$b = $os.LastBootUpTime
$whea = @(Get-WinEvent -FilterHashtable @{LogName = 'System'; ProviderName = 'Microsoft-Windows-WHEA-Logger'; StartTime = $b} -ErrorAction SilentlyContinue).Count
$err = @(Get-WinEvent -FilterHashtable @{LogName = 'System'; Level = 1, 2; StartTime = $b} -ErrorAction SilentlyContinue).Count
$svc = if (Get-Service -Name GarnetGpuccProbe -ErrorAction SilentlyContinue) { 'present' } else { 'none' }
"Boot $b UptimeMin $([math]::Round(((Get-Date) - $b).TotalMinutes, 1)) WHEA $whea SysErr12 $err Service $svc"
