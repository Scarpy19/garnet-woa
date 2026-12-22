# Disable Edge/WebView2 auto-update: its installs stall the USB system disk (docs/informes/WIN_DISK_STALLS.md).
# Edge and WebView2 get no security fixes while disabled. Run elevated. Rollback: -Rollback (state before 2026-12-22).
param([switch]$Rollback)
$ErrorActionPreference = 'Stop'
$tasks = Get-ScheduledTask -TaskName 'MicrosoftEdgeUpdateTaskMachine*'
if ($Rollback) {
    $tasks | Enable-ScheduledTask | Out-Null
    Set-Service edgeupdate -StartupType Automatic
    Set-Service edgeupdatem -StartupType Manual
} else {
    $tasks | Disable-ScheduledTask | Out-Null
    'edgeupdate', 'edgeupdatem' | ForEach-Object { Set-Service $_ -StartupType Disabled }
}
Get-ScheduledTask -TaskName 'MicrosoftEdgeUpdateTaskMachine*' | ForEach-Object { "$($_.TaskName) $($_.State)" }
Get-Service edgeupdate, edgeupdatem | ForEach-Object { "$($_.Name) $($_.Status) $($_.StartType)" }
