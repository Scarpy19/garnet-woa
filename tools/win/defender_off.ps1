# Turn Microsoft Defender Antivirus fully off: services, drivers and tasks. Takes effect at the next restart.
#   powershell -ExecutionPolicy Bypass -File defender_off.ps1            apply
#   ... -Read       show the state, change nothing
#   ... -Rollback   restore the state saved by the first run
# COST: no antivirus. Turn Tamper Protection off by hand first. The firewall stays on.
#Requires -RunAsAdministrator
param([switch]$Read, [switch]$Rollback, [string]$Backup = 'C:\garnet\defender_off_backup.xml')
$ErrorActionPreference = 'Stop'
if ($Read -and $Rollback) { throw 'Use only one of -Read, -Rollback.' }

$services = 'WinDefend', 'WdNisSvc', 'MDCoreSvc', 'WdFilter', 'WdNisDrv', 'WdBoot'
$svcRoot = 'HKLM:\SYSTEM\CurrentControlSet\Services'

function Get-Tasks { Get-ScheduledTask | Where-Object { $_.TaskPath -eq '\Microsoft\Windows\Windows Defender\' } }
function Get-Start($name) { (Get-ItemProperty -LiteralPath "$svcRoot\$name").Start }
function Show-State {
    foreach ($s in $services | Where-Object { Test-Path "$svcRoot\$_" }) { "service $s start=$(Get-Start $s) (4 = disabled) $((Get-Service $s).Status)" }
    foreach ($t in Get-Tasks) { "task $($t.TaskName) $($t.State)" }
    "process MsMpEng: $(if (Get-Process MsMpEng -ErrorAction SilentlyContinue) { 'running' } else { 'absent' })"
}
$script:failed = 0
function Step($what, [scriptblock]$do) {
    try { & $do | Out-Null } catch { $script:failed++; "FAILED ${what}: $_" }
}

if ($Read) { Show-State; return }

if ($Rollback) {
    if (-not (Test-Path -LiteralPath $Backup)) { throw "No backup at $Backup" }
    $old = Import-Clixml -LiteralPath $Backup
    # Direct registry edits: the service manager refuses changes to these protected services.
    foreach ($s in $old.Start.Keys) { Step "service $s" { Set-ItemProperty -LiteralPath "$svcRoot\$s" -Name Start -Value $old.Start[$s] } }
    foreach ($t in Get-Tasks | Where-Object { $old.EnabledTasks -contains $_.TaskName }) { Step "task $($t.TaskName)" { $t | Enable-ScheduledTask } }
    if (-not $failed) { Remove-Item -LiteralPath $Backup }
} else {
    # Unknown status (service already off) passes; only an explicit "on" stops here.
    if ((Get-MpComputerStatus -ErrorAction SilentlyContinue).IsTamperProtected) {
        throw 'Nothing changed. Turn Tamper Protection off first: Windows Security > Virus & threat protection > Manage settings.'
    }
    if (-not (Test-Path -LiteralPath $Backup)) {
        $state = @{ Start = @{}; EnabledTasks = @(Get-Tasks | Where-Object { "$($_.State)" -ne 'Disabled' } | ForEach-Object { $_.TaskName }) }
        foreach ($s in $services | Where-Object { Test-Path "$svcRoot\$_" }) { $state.Start[$s] = Get-Start $s }
        New-Item -ItemType Directory -Path (Split-Path $Backup) -Force | Out-Null
        $state | Export-Clixml -LiteralPath $Backup
    }
    foreach ($s in $services | Where-Object { Test-Path "$svcRoot\$_" }) { Step "service $s" { Set-ItemProperty -LiteralPath "$svcRoot\$s" -Name Start -Value 4 } }
    foreach ($t in Get-Tasks) { Step "task $($t.TaskName)" { $t | Disable-ScheduledTask } }
}
Step 'flush disk' { Write-VolumeCache C }
Show-State
if ($failed) { "FAILED: $failed item(s), listed above."; exit 1 }
'OK. Restart Windows to finish.'
exit 0
