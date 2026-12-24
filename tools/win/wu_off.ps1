# Turn Windows Update fully off, and the component cleanup task behind "Updates are underway" on restart.
#   powershell -ExecutionPolicy Bypass -File wu_off.ps1            apply (no restart needed)
#   ... -Read       show the state, change nothing
#   ... -Rollback   restore the state saved by the first run
# COST: no security updates at all; Store installs, optional features and language packs need -Rollback first.
#Requires -RunAsAdministrator
param([switch]$Read, [switch]$Rollback, [string]$Backup = 'C:\garnet\wu_off_backup.xml')
$ErrorActionPreference = 'Stop'
if ($Read -and $Rollback) { throw 'Use only one of -Read, -Rollback.' }

# Medic first: it repairs the other two.
$services = 'WaaSMedicSvc', 'UsoSvc', 'wuauserv'
$svcRoot = 'HKLM:\SYSTEM\CurrentControlSet\Services'
# Any program that asks for a scan (Defender, Settings) turns wuauserv back on: point it at a dead local WSUS server.
$wu = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate'
$policy = @(
    , @($wu, 'WUServer', 'String', 'http://127.0.0.1:9')
    , @($wu, 'WUStatusServer', 'String', 'http://127.0.0.1:9')
    , @($wu, 'UpdateServiceUrlAlternate', 'String', 'http://127.0.0.1:9')
    , @($wu, 'DoNotConnectToWindowsUpdateInternetLocations', 'DWord', 1)
    , @("$wu\AU", 'UseWUServer', 'DWord', 1)
)
# PerformRemediation (WaaSMedic) turns the services back on within a minute, so these tasks must go too.
$paths = '\Microsoft\Windows\WaaSMedic\', '\Microsoft\Windows\UpdateOrchestrator\', '\Microsoft\Windows\WindowsUpdate\'

# Those tasks refuse changes by an administrator: run this same script as SYSTEM and show its output.
if (-not $Read -and -not [Security.Principal.WindowsIdentity]::GetCurrent().IsSystem) {
    $name = 'GarnetWuOff'
    $log = "$Backup.log"
    New-Item -ItemType Directory -Path (Split-Path $Backup) -Force | Out-Null
    $run = "& '$PSCommandPath' -Backup '$Backup' $(if ($Rollback) { '-Rollback' }) *> '$log'; exit `$LASTEXITCODE"
    $enc = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($run))
    $action = New-ScheduledTaskAction -Execute powershell.exe -Argument "-NoProfile -ExecutionPolicy Bypass -EncodedCommand $enc"
    # The default settings refuse to start on battery.
    $set = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries
    Register-ScheduledTask $name -Action $action -Settings $set -User SYSTEM -RunLevel Highest -Force | Out-Null
    try {
        Start-ScheduledTask $name
        $end = (Get-Date).AddMinutes(5)
        do { Start-Sleep 2; $info = Get-ScheduledTaskInfo $name } while ($info.LastTaskResult -in 0x41301, 0x41303, 0x41325 -and (Get-Date) -lt $end)
        Get-Content -LiteralPath $log
    } finally { Unregister-ScheduledTask $name -Confirm:$false }
    exit $info.LastTaskResult
}

function Get-Tasks {
    Get-ScheduledTask | Where-Object {
        $paths -contains $_.TaskPath -or
        ($_.TaskPath -eq '\Microsoft\Windows\Servicing\' -and $_.TaskName -eq 'StartComponentCleanup')
    }
}
function Get-Start($name) { (Get-ItemProperty -LiteralPath "$svcRoot\$name").Start }
function Show-State {
    foreach ($s in $services) { "service $s start=$(Get-Start $s) (4 = disabled) $((Get-Service $s).Status)" }
    foreach ($p in $policy) { "policy $($p[1]) = $((Get-ItemProperty -LiteralPath $p[0] -ErrorAction SilentlyContinue).($p[1])) (wanted $($p[3]))" }
    foreach ($t in Get-Tasks) { "task $($t.TaskPath)$($t.TaskName) $($t.State)" }
}
$script:failed = 0
function Step($what, [scriptblock]$do) {
    try { & $do | Out-Null } catch { $script:failed++; "FAILED ${what}: $_" }
}

if ($Read) { Show-State; return }

if ($Rollback) {
    if (-not (Test-Path -LiteralPath $Backup)) { throw "No backup at $Backup" }
    $old = Import-Clixml -LiteralPath $Backup
    foreach ($s in $services) { Step "service $s" { Set-ItemProperty -LiteralPath "$svcRoot\$s" -Name Start -Value $old.Start[$s] } }
    foreach ($t in Get-Tasks) {
        if ($old.EnabledTasks -notcontains "$($t.TaskPath)$($t.TaskName)") { continue }
        Step "task $($t.TaskName)" { $t | Enable-ScheduledTask }
    }
    # Not in the backup: a PC that already used a WSUS server must set it again by hand.
    foreach ($p in $policy) { Step "policy $($p[1])" { Remove-ItemProperty -LiteralPath $p[0] -Name $p[1] } }
    if (-not $failed) { Remove-Item -LiteralPath $Backup }
    'Restart Windows to finish the rollback.'
} else {
    if (-not (Test-Path -LiteralPath $Backup)) {
        $state = @{ Start = @{}; EnabledTasks = @(Get-Tasks | Where-Object { "$($_.State)" -ne 'Disabled' } | ForEach-Object { "$($_.TaskPath)$($_.TaskName)" }) }
        foreach ($s in $services) { $state.Start[$s] = Get-Start $s }
        New-Item -ItemType Directory -Path (Split-Path $Backup) -Force | Out-Null
        $state | Export-Clixml -LiteralPath $Backup
    }
    foreach ($p in $policy) {
        Step "policy $($p[1])" {
            if (-not (Test-Path -LiteralPath $p[0])) { New-Item -Path $p[0] -Force }
            New-ItemProperty -LiteralPath $p[0] -Name $p[1] -PropertyType $p[2] -Value $p[3] -Force
        }
    }
    foreach ($t in Get-Tasks | Where-Object { "$($_.State)" -ne 'Disabled' }) { Step "task $($t.TaskName)" { $t | Disable-ScheduledTask } }
    foreach ($s in $services) {
        # Set-Service is denied on WaaSMedicSvc. The SCM reads a direct registry edit at the next boot.
        Step "service $s" {
            try { Set-Service $s -StartupType Disabled } catch { Set-ItemProperty -LiteralPath "$svcRoot\$s" -Name Start -Value 4 }
            if ((Get-Service $s).Status -ne 'Stopped') { Stop-Service $s -Force }
        }
    }
}
Step 'flush disk' { Write-VolumeCache C }
Show-State
if ($failed) { "FAILED: $failed item(s), listed above."; exit 1 }
'OK'
exit 0
