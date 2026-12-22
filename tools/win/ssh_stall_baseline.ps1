# Read-only baseline for the SSH stall investigation (owner: docs/informes/WIN_DISK_STALLS.md).
# Changes no setting. Usage: -File ssh_stall_baseline.ps1 -From '2026-12-22T14:33:00' -To '2026-12-22T15:12:00' -Gateway <ip>
param([Parameter(Mandatory)][datetime]$From, [Parameter(Mandatory)][datetime]$To, [Parameter(Mandatory)][string]$Gateway)
$ErrorActionPreference = 'Continue'
function Sec($n) { "`n### $n" }
Sec 'time'; (Get-Date).ToString('o'); 'boot ' + (Get-CimInstance Win32_OperatingSystem).LastBootUpTime.ToString('s')

Sec 'sshd'
$svc = Get-CimInstance Win32_Service -Filter "Name='sshd'"; $svc | Format-List State, StartMode, ProcessId, PathName
$dir = Split-Path ($svc.PathName.Trim('"'))
Get-ChildItem $dir -Filter 'ssh*.exe' | ForEach-Object { '{0} {1} {2}' -f $_.Name, $_.VersionInfo.FileVersion, $_.Length }
Get-Content "$env:ProgramData\ssh\sshd_config" | Where-Object { $_ -match '^\s*[^#\s]' }
Get-ChildItem "$env:ProgramData\ssh" | Format-Table Name, Length, LastWriteTime -AutoSize
Get-CimInstance Win32_Process -Filter "Name like 'ssh%' or Name='powershell.exe' or Name='sftp-server.exe'" |
    Sort-Object CreationDate | ForEach-Object { '{0:HH:mm:ss} pid={1} ppid={2} {3}' -f $_.CreationDate, $_.ProcessId, $_.ParentProcessId, $_.Name }
Get-NetTCPConnection -LocalPort 22 -EA SilentlyContinue | Group-Object State | ForEach-Object { '{0}={1}' -f $_.Name, $_.Count }

Sec 'openssh log'
Get-WinEvent -FilterHashtable @{LogName = 'OpenSSH/Operational'; StartTime = $From; EndTime = $To } -EA SilentlyContinue |
    Sort-Object TimeCreated | ForEach-Object { '{0:HH:mm:ss.fff} {1} {2}' -f $_.TimeCreated, $_.ProcessId, ($_.Message -replace '\s+', ' ') }

foreach ($l in 'System', 'Application', 'Microsoft-Windows-WLAN-AutoConfig/Operational', 'Microsoft-Windows-WindowsUpdateClient/Operational',
    'Microsoft-Windows-NCSI/Operational', 'Microsoft-Windows-Kernel-Power/Thermal-Operational', 'Microsoft-Windows-Diagnostics-Performance/Operational') {
    Sec "log $l"
    Get-WinEvent -FilterHashtable @{LogName = $l; StartTime = $From; EndTime = $To } -EA SilentlyContinue | Sort-Object TimeCreated |
        ForEach-Object { $m = "$($_.Message)" -replace '\s+', ' '; '{0:HH:mm:ss} {1} {2} L{3} {4}' -f $_.TimeCreated, $_.ProviderName, $_.Id, $_.Level, $m.Substring(0, [Math]::Min(170, $m.Length)) }
}

Sec 'power'
powercfg /getactivescheme
powercfg /qh SCHEME_CURRENT 19cbb8fa-5279-450e-9fac-8a3d5fedd0c1
Get-CimInstance Win32_Battery | Format-List BatteryStatus, EstimatedChargeRemaining
$p = Get-Process | Where-Object CPU | Sort-Object CPU -Descending | Select-Object -First 15
Sec 'cpu since boot'; $p | ForEach-Object { '{0,8:n1}s {1} pid={2}' -f $_.CPU, $_.Name, $_.Id }

Sec 'wlan'
netsh wlan show interfaces | Select-String -NotMatch 'SSID|Physical address|GUID'
Get-NetAdapter -Physical | Format-Table Name, InterfaceDescription, Status, LinkSpeed, DriverVersion -AutoSize
Get-NetAdapterAdvancedProperty -Name 'Wi-Fi*' -EA SilentlyContinue | Format-Table RegistryKeyword, RegistryValue -AutoSize
Get-NetAdapterPowerManagement -Name 'Wi-Fi*' -EA SilentlyContinue | Format-List
Get-NetAdapterStatistics -Name 'Wi-Fi*' | Format-List *Errors, *Discarded*, *Bytes

Sec 'load, 10 samples 1 s'
Get-Counter '\Processor(_Total)\% Processor Time', '\PhysicalDisk(_Total)\Current Disk Queue Length', '\PhysicalDisk(_Total)\Avg. Disk sec/Transfer' -MaxSamples 10 |
    ForEach-Object { '{0:HH:mm:ss} {1}' -f $_.Timestamp, (($_.CounterSamples.CookedValue | ForEach-Object { '{0:n4}' -f $_ }) -join ' ') }

Sec 'ping gateway'
ping -n 30 $Gateway | Select-Object -Last 14
