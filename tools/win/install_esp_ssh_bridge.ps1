[CmdletBinding()]
param([switch]$Uninstall)
$ErrorActionPreference = 'Stop'
$TaskName = 'GarnetEspSshBridge'
$Dir = 'C:\drivers\espbridge'
$Installed = Join-Path $Dir 'esp_ssh_bridge.ps1'
$Source = Join-Path $PSScriptRoot 'esp_ssh_bridge.ps1'

if (-not ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    throw 'Run elevated.'
}
if ($Uninstall) {
    Stop-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue
    Unregister-ScheduledTask -TaskName $TaskName -Confirm:$false -ErrorAction SilentlyContinue
    Remove-Item -LiteralPath $Installed -Force -ErrorAction SilentlyContinue
    exit 0
}

New-Item -ItemType Directory -Path $Dir -Force | Out-Null
if ([IO.Path]::GetFullPath($Source) -ne [IO.Path]::GetFullPath($Installed)) {
    Copy-Item -LiteralPath $Source -Destination $Installed -Force
}
$action = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument ('-NoProfile -ExecutionPolicy Bypass -File "{0}"' -f $Installed)
$trigger = New-ScheduledTaskTrigger -AtStartup
$principal = New-ScheduledTaskPrincipal -UserId 'SYSTEM' -LogonType ServiceAccount -RunLevel Highest
$settings = New-ScheduledTaskSettingsSet -ExecutionTimeLimit ([TimeSpan]::Zero) -RestartCount 999 -RestartInterval (New-TimeSpan -Minutes 1) -StartWhenAvailable -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -MultipleInstances IgnoreNew
Register-ScheduledTask -TaskName $TaskName -Action $action -Trigger $trigger -Principal $principal -Settings $settings -Description 'ESP32-C3 SSH serial bridge' -Force | Out-Null
Start-ScheduledTask -TaskName $TaskName
Write-Host "Installed and started $TaskName."
