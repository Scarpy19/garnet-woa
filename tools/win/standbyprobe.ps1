# Modern Standby probe while running from a phone-powered (unpowered) hub.
# Logs every $Step s: time, battery %, system disk state, hub status. Flushes each line,
# so a gap in timestamps shows when the disk (or system) went away.
# After resume run with -Report: prints Kernel-Power 506/507, disk/storage/PnP removal events.
param([int]$Minutes = 10, [int]$Step = 5, [string]$Log = 'C:\tools\sbprobe.log', [switch]$Report)
if ($Report) {
  $boot = (Get-CimInstance Win32_OperatingSystem).LastBootUpTime
  "boot=$($boot.ToString('s'))"
  Get-WinEvent -FilterHashtable @{LogName='System'; StartTime=$boot} -EA SilentlyContinue |
    ? { ($_.ProviderName -eq 'Microsoft-Windows-Kernel-Power' -and $_.Id -in 41,105,506,507,566) -or
        $_.ProviderName -match '^(disk|Disk|volmgr|Ntfs|storahci|USBXHCI|USBHUB3|partmgr|Microsoft-Windows-Kernel-PnP|Microsoft-Windows-Ntfs|Microsoft-Windows-StorPort|Microsoft-Windows-Kernel-Boot)$' } |
    Sort-Object TimeCreated | % { "{0:HH:mm:ss} {1}/{2} {3}" -f $_.TimeCreated, $_.ProviderName, $_.Id, (($_.Message -replace '\s+', ' ') + '').Substring(0, [Math]::Min(110, (($_.Message -replace '\s+', ' ') + '').Length)) }
  "--- log tail"; Get-Content $Log -Tail 15 -EA SilentlyContinue
  return
}
"# start $(Get-Date -Format s)" | Out-File $Log -Encoding ascii
$end = (Get-Date).AddMinutes($Minutes)
while ((Get-Date) -lt $end) {
  $d = Get-Disk -Number 0 -EA SilentlyContinue
  $h = (Get-PnpDevice -PresentOnly -FriendlyName 'Generic USB Hub' -EA SilentlyContinue | Select -First 1).Status
  $b = (Get-CimInstance Win32_Battery -EA SilentlyContinue).EstimatedChargeRemaining
  "{0} bat={1} disk={2}/{3} hub={4}" -f (Get-Date -Format HH:mm:ss), $b, $d.OperationalStatus, $d.BusType, $h |
    Out-File $Log -Append -Encoding ascii
  Start-Sleep $Step
}
"# end $(Get-Date -Format s)" | Out-File $Log -Append -Encoding ascii
