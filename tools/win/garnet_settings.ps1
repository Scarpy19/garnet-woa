# Optional Windows settings for a USB system disk: stops background disk and network work.
# Run elevated from the running Windows, BEFORE connecting any network. Reboot afterwards.
#   powershell -ExecutionPolicy Bypass -File garnet_settings.ps1            apply all but Defender
#   powershell -ExecutionPolicy Bypass -File garnet_settings.ps1 -Defender  apply all, Defender included
#   ... -Read       show current and wanted values, change nothing
#   ... -Rollback   restore the state saved by the first run
# SECURITY COST: Windows, Edge, WebView2 and Store apps get no automatic security fixes while applied.
# -Defender also leaves the PC without antivirus; first turn Tamper Protection off by hand.
#Requires -RunAsAdministrator
param([switch]$Read, [switch]$Rollback, [switch]$Defender, [string]$Backup = 'C:\garnet\settings_backup.xml')
$ErrorActionPreference = 'Stop'
if (([int][bool]$Read + [int][bool]$Rollback + [int][bool]$Defender) -gt 1) { throw 'Use only one of -Read, -Rollback, -Defender.' }

$ux = 'HKLM:\SOFTWARE\Microsoft\WindowsUpdate\UX\Settings'
$cv = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion'
$pol = 'HKLM:\SOFTWARE\Policies\Microsoft'
$wd = "$pol\Windows Defender"
# Fixed dates: the phone clock can lag; the range stays under the 3650-day maximum set below.
$from = '2026-01-01T00:00:00Z'
$to = '2035-12-01T00:00:00Z'
$registry = @(
    # Windows Update: no automatic updates, no drivers
    , @("$pol\Windows\WindowsUpdate\AU", 'NoAutoUpdate', 'DWord', 1)
    , @("$pol\Windows\WindowsUpdate", 'ExcludeWUDriversInQualityUpdate', 'DWord', 1)
    , @("$cv\DriverSearching", 'SearchOrderConfig', 'DWord', 0)
    , @("$cv\Device Metadata", 'PreventDeviceMetadataFromNetwork', 'DWord', 1)
    , @($ux, 'FlightSettingsMaxPauseDays', 'DWord', 3650)
    , @($ux, 'PauseUpdatesStartTime', 'String', $from)
    , @($ux, 'PauseUpdatesExpiryTime', 'String', $to)
    , @($ux, 'PauseFeatureUpdatesStartTime', 'String', $from)
    , @($ux, 'PauseFeatureUpdatesEndTime', 'String', $to)
    , @($ux, 'PauseQualityUpdatesStartTime', 'String', $from)
    , @($ux, 'PauseQualityUpdatesEndTime', 'String', $to)
    # Delivery Optimization: no peer-to-peer. Store: no automatic app updates
    , @("$pol\Windows\DeliveryOptimization", 'DODownloadMode', 'DWord', 0)
    , @("$pol\WindowsStore", 'AutoDownload', 'DWord', 2)
)
$defenderRegistry = @(
    , @("$wd\Real-Time Protection", 'DisableRealtimeMonitoring', 'DWord', 1)
    , @("$wd\Signature Updates", 'DisableUpdateOnStartupWithoutEngine', 'DWord', 1)
    , @("$wd\Signature Updates", 'ScheduleDay', 'DWord', 8)
)
# Service = Windows default, used by -Rollback when the service appeared after the backup.
$services = [ordered]@{ SysMain = 'Automatic'; edgeupdate = 'Automatic'; edgeupdatem = 'Manual' }
$usb = '2a737441-1930-4402-8d77-b2bebba308a3', '48e6b7a6-50f5-4782-a5d4-53bb8f07e226'

function Get-Reg($key, $name) {
    $k = if (Test-Path -LiteralPath $key) { Get-Item -LiteralPath $key }
    if ($k -and $k.GetValueNames() -contains $name) {
        return [pscustomobject]@{ Key = $key; Name = $name; Exists = $true; Kind = "$($k.GetValueKind($name))"; Value = $k.GetValue($name) }
    }
    [pscustomobject]@{ Key = $key; Name = $name; Exists = $false; Kind = $null; Value = $null }
}
function Set-Reg($key, $name, $kind, $value) {
    # -Force on an existing key would wipe its values.
    if (-not (Test-Path -LiteralPath $key)) { New-Item -Path $key -Force | Out-Null }
    New-ItemProperty -LiteralPath $key -Name $name -PropertyType $kind -Value $value -Force | Out-Null
}
function Invoke-Powercfg {
    $out = powercfg @args
    if ($LASTEXITCODE) { throw "powercfg $args failed ($LASTEXITCODE)" }
    $out
}
function Get-Hibernate {
    $p = 'HKLM:\SYSTEM\CurrentControlSet\Control\Power'
    $v = Get-Reg $p 'HibernateEnabled'
    if (-not $v.Exists) { $v = Get-Reg $p 'HibernateEnabledDefault' }
    [bool]$v.Value
}
function Get-UsbSuspend {
    # The text is localised: take the scheme GUID and the last two hex numbers (AC, DC).
    $scheme = [regex]::Match("$(Invoke-Powercfg /getactivescheme)", '[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}').Value
    $hex = [regex]::Matches("$(Invoke-Powercfg /qh $scheme $usb[0] $usb[1])", '0x[0-9a-f]{8}')
    if (-not $scheme -or $hex.Count -lt 2) { throw 'Cannot read USB selective suspend.' }
    [pscustomobject]@{ Scheme = $scheme; AC = [Convert]::ToInt32($hex[$hex.Count - 2].Value, 16); DC = [Convert]::ToInt32($hex[$hex.Count - 1].Value, 16) }
}
function Set-UsbSuspend($scheme, $ac, $dc) {
    Invoke-Powercfg /setacvalueindex $scheme $usb[0] $usb[1] $ac
    Invoke-Powercfg /setdcvalueindex $scheme $usb[0] $usb[1] $dc
    Invoke-Powercfg /setactive $scheme
}
function Get-Tasks([bool]$withDefender) {
    Get-ScheduledTask | Where-Object {
        $_.TaskName -like 'MicrosoftEdgeUpdateTaskMachine*' -or
        ($withDefender -and $_.TaskPath -eq '\Microsoft\Windows\Windows Defender\')
    }
}
function Show-State {
    $rows = @(
        foreach ($r in @($registry; $defenderRegistry) | Sort-Object { "$($_[0])\$($_[1])" } -Unique) {
            $s = Get-Reg $r[0] $r[1]
            [pscustomobject]@{ Setting = "$(Split-Path $r[0] -Leaf)\$($r[1])"; Now = $(if ($s.Exists) { $s.Value } else { '-' }); Wanted = $r[3] }
        }
        foreach ($n in $services.Keys) {
            $s = Get-Service $n -ErrorAction SilentlyContinue
            [pscustomobject]@{ Setting = "service $n"; Now = $(if ($s) { "$($s.StartType), $($s.Status)" } else { 'absent' }); Wanted = 'Disabled, Stopped' }
        }
        foreach ($t in Get-Tasks $true) { [pscustomobject]@{ Setting = "task $($t.TaskName)"; Now = "$($t.State)"; Wanted = 'Disabled' } }
        [pscustomobject]@{ Setting = 'hibernation'; Now = Get-Hibernate; Wanted = $false }
        $u = Get-UsbSuspend
        [pscustomobject]@{ Setting = 'USB selective suspend AC/DC'; Now = "$($u.AC)/$($u.DC)"; Wanted = '0/0' }
        $mp = Get-MpComputerStatus -ErrorAction SilentlyContinue
        [pscustomobject]@{ Setting = 'Defender Tamper Protection'; Now = $mp.IsTamperProtected; Wanted = 'False (by hand)' }
        [pscustomobject]@{ Setting = 'Defender real-time protection'; Now = $mp.RealTimeProtectionEnabled; Wanted = $false }
    )
    $rows | Format-Table -AutoSize | Out-String -Width 200
    "Defender rows change only with -Defender. Backup: $(if (Test-Path -LiteralPath $Backup) { $Backup } else { 'none' })"
}
$failed = New-Object System.Collections.ArrayList
function Step($what, [scriptblock]$do) {
    try { & $do | Out-Null } catch { [void]$failed.Add($what); "FAILED ${what}: $_" }
}

if ($Read) { Show-State; return }

if ($Rollback) {
    if (-not (Test-Path -LiteralPath $Backup)) { throw "No backup at $Backup" }
    $old = Import-Clixml -LiteralPath $Backup
    foreach ($r in $old.Registry) {
        Step "$($r.Key)\$($r.Name)" {
            if ($r.Exists) { Set-Reg $r.Key $r.Name $r.Kind $r.Value }
            elseif ((Get-Reg $r.Key $r.Name).Exists) { Remove-ItemProperty -LiteralPath $r.Key -Name $r.Name }
        }
    }
    foreach ($n in $services.Keys) {
        if (-not (Get-Service $n -ErrorAction SilentlyContinue)) { continue }
        Step "service $n" { Set-Service $n -StartupType $(if ($old.Services[$n]) { $old.Services[$n] } else { $services[$n] }) }
    }
    foreach ($t in Get-Tasks $true) {
        if ($old.DisabledTasks -contains $t.TaskName) { continue }
        Step "task $($t.TaskName)" { Enable-ScheduledTask -TaskPath $t.TaskPath -TaskName $t.TaskName }
    }
    if ($old.Hibernate) { Step 'hibernation' { Invoke-Powercfg /hibernate on } }
    Step 'USB selective suspend' { Set-UsbSuspend $old.Usb.Scheme $old.Usb.AC $old.Usb.DC }
    if ($null -ne $old.RealtimeOff) { Step 'Defender real-time protection' { Set-MpPreference -DisableRealtimeMonitoring $old.RealtimeOff } }
    if (-not $failed.Count) { Remove-Item -LiteralPath $Backup }
} else {
    if ($Defender -and (Get-MpComputerStatus).IsTamperProtected -ne $false) {
        throw 'Nothing changed. Turn Tamper Protection off first: Windows Security > Virus & threat protection > Manage settings.'
    }
    if (-not (Test-Path -LiteralPath $Backup)) {
        $state = @{
            Registry      = @($registry + $defenderRegistry | ForEach-Object { Get-Reg $_[0] $_[1] })
            Services      = @{}
            DisabledTasks = @(Get-Tasks $true | Where-Object { "$($_.State)" -eq 'Disabled' } | ForEach-Object { $_.TaskName })
            Hibernate     = Get-Hibernate
            Usb           = Get-UsbSuspend
            RealtimeOff   = (Get-MpPreference -ErrorAction SilentlyContinue).DisableRealtimeMonitoring
        }
        foreach ($n in $services.Keys) {
            $s = Get-Service $n -ErrorAction SilentlyContinue
            if ($s) { $state.Services[$n] = "$($s.StartType)" }
        }
        New-Item -ItemType Directory -Path (Split-Path $Backup) -Force | Out-Null
        $state | Export-Clixml -LiteralPath "$Backup.tmp"
        Move-Item -LiteralPath "$Backup.tmp" -Destination $Backup
    }
    if ($Defender) { $registry += $defenderRegistry }
    foreach ($r in $registry) { Step "$($r[0])\$($r[1])" { Set-Reg @r } }
    foreach ($n in $services.Keys) {
        if (-not (Get-Service $n -ErrorAction SilentlyContinue)) { continue }
        Step "service $n" { Set-Service $n -StartupType Disabled; Stop-Service $n -Force }
    }
    foreach ($t in Get-Tasks ([bool]$Defender)) { Step "task $($t.TaskName)" { Disable-ScheduledTask -TaskPath $t.TaskPath -TaskName $t.TaskName } }
    Step 'hibernation' { Invoke-Powercfg /hibernate off }
    Step 'USB selective suspend' { $u = Get-UsbSuspend; Set-UsbSuspend $u.Scheme 0 0 }
    if ($Defender) { Step 'Defender real-time protection' { Set-MpPreference -DisableRealtimeMonitoring $true } }
}
Step 'flush disk' { Write-VolumeCache C }
Show-State
if ($failed.Count) { "FAILED: $($failed.Count) item(s), listed above."; exit 1 }
'OK. Reboot to finish.'
