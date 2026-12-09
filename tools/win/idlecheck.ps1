# idlecheck.ps1 — idle/standby test evidence (current boot): standby sessions, unexpected shutdowns, touch device, sleepstudy summary.
$b = (Get-CimInstance Win32_OperatingSystem).LastBootUpTime
'boot={0:yyyy-MM-dd HH:mm:ss} now={1:yyyy-MM-dd HH:mm:ss}' -f $b, (Get-Date)
$ev = Get-WinEvent -FilterHashtable @{LogName='System';ProviderName='Microsoft-Windows-Kernel-Power';Id=506,507;StartTime=$b} -ErrorAction SilentlyContinue | Sort-Object RecordId
$s = $null
foreach ($e in $ev) {
  if ($e.Id -eq 506) { $s = $e }
  elseif ($s) { '{0:HH:mm:ss} -> {1:HH:mm:ss}  {2:N1} min' -f $s.TimeCreated, $e.TimeCreated, ($e.TimeCreated - $s.TimeCreated).TotalMinutes; $s = $null }
}
if ($s) { 'open standby since {0:HH:mm:ss}' -f $s.TimeCreated }
$k = Get-WinEvent -FilterHashtable @{LogName='System';Id=41,6008,1001;StartTime=$b.AddHours(-3)} -ErrorAction SilentlyContinue
'unexpected/bugcheck events (boot-3h..now): {0}' -f (($k | ForEach-Object { '{0:HH:mm} {1}/{2}' -f $_.TimeCreated, $_.ProviderName, $_.Id }) -join ', ')
'touch={0}' -f (Get-PnpDevice -InstanceId 'ACPI\FTTS3683\0').Status
$r = "$env:TEMP\ss.html"; powercfg /sleepstudy /duration 1 /output $r | Out-Null
if (Test-Path $r) { 'sleepstudy={0} bytes' -f (Get-Item $r).Length }
