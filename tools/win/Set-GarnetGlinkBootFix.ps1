<#
.SYNOPSIS
    Fallback repair for the Garnet qcGLINK boot-order race (Windows 11 23H2 ARM64).
.DESCRIPTION
    qcGLINK (ACPI\QCOM0684\0) can start before qcipcc (ACPI\QCOM06C2\0) is ready
    and fail with problem 31 / ProblemStatus 0xC0000034. This script waits for
    qcipcc, then restarts (or disable+enables) only QCOM0684. No reboot, no other
    devices touched. -Install registers an AtStartup SYSTEM scheduled task that
    runs this script with -RunOnce. Windows PowerShell 5.1; run elevated.
#>

[CmdletBinding()]
param(
    [switch]$Install,
    [switch]$Uninstall,
    [switch]$Status,
    [switch]$RunOnce
)

$ErrorActionPreference = 'Stop'

$TaskName      = 'GarnetGlinkBootFix'
$ToolsDir      = 'C:\tools'
$InstalledPath = Join-Path $ToolsDir 'garnet-glink-bootfix.ps1'
$LogPath       = Join-Path $ToolsDir 'garnet-glink-bootfix.log'
$EventSource   = 'GarnetGlinkBootFix'

$IdIpcc      = 'ACPI\QCOM06C2\0' # qcipcc
$IdGlinkAux  = 'ACPI\QCOM06E1\0' # secondary GLINK, status only
$IdQcGlink   = 'ACPI\QCOM0684\0' # qcGLINK, the only device we modify
$IdPmicGlink = 'ACPI\QCOM068E\0' # PMIC GLINK
$IdBattery   = 'ACPI\QCOM062A\0' # battery

$ScriptPath = $PSCommandPath
if ([string]::IsNullOrWhiteSpace($ScriptPath)) { $ScriptPath = $MyInvocation.MyCommand.Path }

$modes = @()
if ($Install)   { $modes += 'Install' }
if ($Uninstall) { $modes += 'Uninstall' }
if ($Status)    { $modes += 'Status' }
if ($RunOnce)   { $modes += 'RunOnce' }
if ($modes.Count -gt 1) {
    Write-Host 'ERROR: pass only one mode switch (-Install, -Uninstall, -Status, -RunOnce).'
    exit 2
}
$Mode = 'Status'
if ($modes.Count -eq 1) { $Mode = $modes[0] }

function Write-Log {
    param(
        [Parameter(Mandatory = $true)][string]$Message,
        [string]$Level = 'INFO'
    )
    $line = '{0} [{1}] {2}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Level, $Message
    try {
        Add-Content -LiteralPath $LogPath -Value $line -Encoding UTF8 -ErrorAction Stop
    } catch {
        # Logging is best effort; console output still helps.
    }
    Write-Host $line
}

function Trim-Log {
    try {
        if (-not (Test-Path -LiteralPath $LogPath)) { return }
        $lines = @(Get-Content -LiteralPath $LogPath -ErrorAction Stop)
        if ($lines.Count -gt 200) {
            $lines | Select-Object -Last 200 | Set-Content -LiteralPath $LogPath -Encoding UTF8 -ErrorAction Stop
        }
    } catch {
        # Best effort only.
    }
}

function Write-EventSummary {
    param([string]$Message)
    try {
        if (-not [System.Diagnostics.EventLog]::SourceExists($EventSource)) {
            [System.Diagnostics.EventLog]::CreateEventSource($EventSource, 'Application')
        }
        [System.Diagnostics.EventLog]::WriteEntry($EventSource, $Message,
            [System.Diagnostics.EventLogEntryType]::Information, 1000)
    } catch {
        # Optional: a missing/failed event source must not break the run.
    }
}

function Test-IsElevated {
    try {
        $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
        $principal = New-Object Security.Principal.WindowsPrincipal($identity)
        return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    } catch {
        return $false
    }
}

function Get-DeviceByInstanceId {
    param([string]$InstanceId)
    try {
        $found = @(Get-PnpDevice -InstanceId $InstanceId -ErrorAction SilentlyContinue |
                   Where-Object { $_.InstanceId -eq $InstanceId })
        if ($found.Count -gt 0) { return $found[0] }
    } catch {
        # Device query failed: treat as absent.
    }
    return $null
}

function ConvertTo-ProblemUInt32 {
    param($Raw)
    if ($null -eq $Raw) { return $null }
    try {
        if ($Raw -is [byte[]]) {
            if ($Raw.Length -lt 4) { return $null }
            return [BitConverter]::ToUInt32($Raw, 0)
        }
        $bytes = [BitConverter]::GetBytes([int64]$Raw)
        return [BitConverter]::ToUInt32($bytes, 0)
    } catch {
        return $null
    }
}

function Get-DeviceInfo {
    param([string]$InstanceId)
    $info = [pscustomobject]@{
        Id               = $InstanceId
        Exists           = $false
        Status           = 'Absent'
        ProblemCode      = $null
        ProblemStatus    = $null
        ProblemStatusHex = 'n/a'
    }
    $dev = Get-DeviceByInstanceId -InstanceId $InstanceId
    if (-not $dev) { return $info }

    $info.Exists = $true
    $info.Status = [string]$dev.Status

    try {
        $prop = Get-PnpDeviceProperty -InstanceId $dev.InstanceId -KeyName 'DEVPKEY_Device_ProblemCode' -ErrorAction SilentlyContinue
        if ($prop -and $null -ne $prop.Data) { $info.ProblemCode = [int]$prop.Data }
    } catch { }

    try {
        $prop = Get-PnpDeviceProperty -InstanceId $dev.InstanceId -KeyName 'DEVPKEY_Device_ProblemStatus' -ErrorAction SilentlyContinue
        if ($prop) {
            $value = ConvertTo-ProblemUInt32 -Raw $prop.Data
            $info.ProblemStatus = $value
            if ($null -ne $value) { $info.ProblemStatusHex = ('0x{0:X8}' -f $value) }
        }
    } catch { }

    return $info
}

function Test-DeviceBad {
    param($Info)
    if (-not $Info.Exists) { return $true }
    if ($Info.Status -ne 'OK') { return $true }
    if ($null -ne $Info.ProblemCode -and $Info.ProblemCode -ne 0) { return $true }
    if ($null -ne $Info.ProblemStatus -and $Info.ProblemStatus -ne 0) { return $true }
    return $false
}

function Format-DeviceInfo {
    param($Info)
    $code = 'n/a'
    if ($null -ne $Info.ProblemCode) { $code = $Info.ProblemCode }
    return ('{0} status={1} problemCode={2} problemStatus={3}' -f $Info.Id, $Info.Status, $code, $Info.ProblemStatusHex)
}

function Wait-DevicesOk {
    param(
        [string[]]$InstanceIds,
        [int]$TimeoutSeconds,
        [int]$PollSeconds = 3
    )
    $deadline = (Get-Date).AddSeconds($TimeoutSeconds)
    while ((Get-Date) -lt $deadline) {
        $allOk = $true
        foreach ($id in $InstanceIds) {
            if (Test-DeviceBad -Info (Get-DeviceInfo -InstanceId $id)) { $allOk = $false; break }
        }
        if ($allOk) { return $true }
        Start-Sleep -Seconds $PollSeconds
    }
    $allOk = $true
    foreach ($id in $InstanceIds) {
        if (Test-DeviceBad -Info (Get-DeviceInfo -InstanceId $id)) { $allOk = $false; break }
    }
    return $allOk
}

function Invoke-Pnputil {
    param([string[]]$Arguments)
    $previous = $ErrorActionPreference
    try {
        $ErrorActionPreference = 'Continue'
        $output = & pnputil.exe @Arguments 2>&1
        return ((@($output) | ForEach-Object { if ($null -eq $_) { '' } else { $_.ToString() } }) -join ' | ')
    } catch {
        return 'ERROR: ' + $_.Exception.Message
    } finally {
        $ErrorActionPreference = $previous
    }
}

function Invoke-Install {
    Write-Log 'Install: start.'
    try {
        if (-not (Test-IsElevated)) {
            Write-Log 'Install: administrator rights required.' 'ERROR'
            return 2
        }
        $required = @('Register-ScheduledTask', 'Unregister-ScheduledTask', 'Get-ScheduledTask',
                      'New-ScheduledTaskAction', 'New-ScheduledTaskTrigger',
                      'New-ScheduledTaskPrincipal', 'New-ScheduledTaskSettingsSet')
        $missing = @()
        foreach ($cmd in $required) {
            if (-not (Get-Command $cmd -ErrorAction SilentlyContinue)) { $missing += $cmd }
        }
        if ($missing.Count -gt 0) {
            Write-Log ('Install: ScheduledTasks cmdlets missing: ' + ($missing -join ', ')) 'ERROR'
            return 2
        }

        New-Item -ItemType Directory -Path $ToolsDir -Force -ErrorAction Stop | Out-Null
        if ([IO.Path]::GetFullPath($ScriptPath) -ine [IO.Path]::GetFullPath($InstalledPath)) {
            Copy-Item -LiteralPath $ScriptPath -Destination $InstalledPath -Force -ErrorAction Stop
            Write-Log ('Install: copied script to ' + $InstalledPath)
        } else {
            Write-Log 'Install: already running from installed path; copy skipped.'
        }

        $existing = Get-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue
        if ($existing) {
            Unregister-ScheduledTask -TaskName $TaskName -Confirm:$false -ErrorAction Stop
            Write-Log 'Install: removed previous scheduled task.'
        }

        $action = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument ('-NoProfile -ExecutionPolicy Bypass -File "{0}" -RunOnce' -f $InstalledPath)
        $trigger = New-ScheduledTaskTrigger -AtStartup
        $principal = New-ScheduledTaskPrincipal -UserId 'SYSTEM' -LogonType ServiceAccount -RunLevel Highest
        $settings = New-ScheduledTaskSettingsSet -ExecutionTimeLimit (New-TimeSpan -Minutes 5) -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable -MultipleInstances IgnoreNew
        Register-ScheduledTask -TaskName $TaskName -Action $action -Trigger $trigger -Principal $principal -Settings $settings -Description 'Garnet qcGLINK boot-order race fallback repair' -Force -ErrorAction Stop | Out-Null
        Write-Log ('Install: registered task ' + $TaskName + ' (SYSTEM, Highest, AtStartup, 5 min limit).')
        Write-EventSummary 'Garnet GLINK bootfix installed: scheduled task GarnetGlinkBootFix.'
        return 0
    } catch {
        Write-Log ('Install: failed: ' + $_.Exception.Message) 'ERROR'
        return 2
    } finally {
        Trim-Log
    }
}

function Invoke-Uninstall {
    Write-Log 'Uninstall: start.'
    try {
        if (-not (Test-IsElevated)) {
            Write-Log 'Uninstall: administrator rights required.' 'ERROR'
            return 2
        }
        $task = Get-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue
        if ($task) {
            Unregister-ScheduledTask -TaskName $TaskName -Confirm:$false -ErrorAction Stop
            Write-Log 'Uninstall: scheduled task removed.'
        } else {
            Write-Log 'Uninstall: scheduled task not present (nothing to do).'
        }
        if (Test-Path -LiteralPath $InstalledPath) {
            Remove-Item -LiteralPath $InstalledPath -Force -ErrorAction Stop
            Write-Log 'Uninstall: installed script removed.'
        } else {
            Write-Log 'Uninstall: installed script not present (nothing to do).'
        }
        Write-EventSummary 'Garnet GLINK bootfix uninstalled.'
        return 0
    } catch {
        Write-Log ('Uninstall: failed: ' + $_.Exception.Message) 'ERROR'
        return 2
    } finally {
        Trim-Log
    }
}

function Invoke-RunOnce {
    Write-Log 'RunOnce: start.'
    try {
        $required = @('Get-PnpDevice', 'Get-PnpDeviceProperty')
        $missing = @()
        foreach ($cmd in $required) {
            if (-not (Get-Command $cmd -ErrorAction SilentlyContinue)) { $missing += $cmd }
        }
        if (-not (Get-Command 'pnputil.exe' -ErrorAction SilentlyContinue)) { $missing += 'pnputil.exe' }
        if ($missing.Count -gt 0) {
            Write-Log ('RunOnce: prerequisites missing: ' + ($missing -join ', ')) 'ERROR'
            Write-EventSummary 'Garnet GLINK bootfix aborted: prerequisites missing.'
            return 2
        }

        Write-Log ('RunOnce: waiting up to 90 s for qcipcc {0}.' -f $IdIpcc)
        $ipccOk = Wait-DevicesOk -InstanceIds @($IdIpcc) -TimeoutSeconds 90 -PollSeconds 3
        $ipccInfo = Get-DeviceInfo -InstanceId $IdIpcc
        Write-Log ('RunOnce: qcipcc {0}' -f (Format-DeviceInfo $ipccInfo))
        if (-not $ipccOk) {
            if ($ipccInfo.Exists) {
                Write-Log 'RunOnce: qcipcc not OK after 90 s; abort without device changes.' 'ERROR'
            } else {
                Write-Log 'RunOnce: qcipcc device absent; abort without device changes.' 'ERROR'
            }
            Write-EventSummary 'Garnet GLINK bootfix aborted: qcipcc not ready.'
            return 2
        }

        $target = Get-DeviceInfo -InstanceId $IdQcGlink
        Write-Log ('RunOnce: qcGLINK before {0}' -f (Format-DeviceInfo $target))
        if (-not $target.Exists) {
            Write-Log 'RunOnce: qcGLINK device absent; abort.' 'ERROR'
            Write-EventSummary 'Garnet GLINK bootfix aborted: QCOM0684 absent.'
            return 2
        }

        if (Test-DeviceBad -Info $target) {
            Write-Log 'RunOnce: attempt 1/2 - pnputil /restart-device (qcGLINK only).'
            Write-Log ('RunOnce: restart-device output: ' + (Invoke-Pnputil -Arguments @('/restart-device', $IdQcGlink)))
            Start-Sleep -Seconds 10
            $target = Get-DeviceInfo -InstanceId $IdQcGlink
            Write-Log ('RunOnce: qcGLINK after attempt 1 {0}' -f (Format-DeviceInfo $target))

            if (Test-DeviceBad -Info $target) {
                Write-Log 'RunOnce: attempt 2/2 - pnputil /disable-device then /enable-device (qcGLINK only).'
                Write-Log ('RunOnce: disable-device output: ' + (Invoke-Pnputil -Arguments @('/disable-device', $IdQcGlink)))
                Write-Log ('RunOnce: enable-device output: ' + (Invoke-Pnputil -Arguments @('/enable-device', $IdQcGlink)))
                Start-Sleep -Seconds 15
                $target = Get-DeviceInfo -InstanceId $IdQcGlink
                Write-Log ('RunOnce: qcGLINK after attempt 2 {0}' -f (Format-DeviceInfo $target))
            }
        } else {
            Write-Log 'RunOnce: qcGLINK already OK; no device changes.'
        }

        if (Test-DeviceBad -Info $target) {
            Write-Log 'RunOnce: qcGLINK still failing after at most 2 attempts; no reboot, no other device touched.' 'ERROR'
            Write-EventSummary 'Garnet GLINK bootfix: QCOM0684 still failing after repair attempts.'
            return 1
        }

        Write-Log 'RunOnce: qcGLINK OK; waiting up to 30 s for PMIC GLINK and battery.'
        $downstreamOk = Wait-DevicesOk -InstanceIds @($IdPmicGlink, $IdBattery) -TimeoutSeconds 30 -PollSeconds 3
        foreach ($id in @($IdPmicGlink, $IdBattery, $IdGlinkAux)) {
            Write-Log ('RunOnce: downstream {0}' -f (Format-DeviceInfo (Get-DeviceInfo -InstanceId $id)))
        }
        if (-not $downstreamOk) {
            Write-Log 'RunOnce: PMIC GLINK and/or battery still reports a problem; log only, no further action.' 'WARN'
            Write-EventSummary 'Garnet GLINK bootfix: QCOM0684 OK; PMIC GLINK/battery still failing (log only).'
            return 1
        }

        Write-Log 'RunOnce: success - GLINK chain OK.'
        Write-EventSummary 'Garnet GLINK bootfix: qcGLINK, PMIC GLINK and battery OK.'
        return 0
    } finally {
        Trim-Log
    }
}

function Invoke-Status {
    Write-Log 'Status: start.'
    $failing = $false
    try {
        if (-not (Get-Command Get-PnpDevice -ErrorAction SilentlyContinue)) {
            Write-Host 'ERROR: Get-PnpDevice is not available.'
            Write-Log 'Status: prerequisites missing (Get-PnpDevice).' 'ERROR'
            return 2
        }

        try {
            $task = Get-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue
            if ($task) {
                $taskInfo = Get-ScheduledTaskInfo -TaskName $TaskName -ErrorAction SilentlyContinue
                Write-Host ('Task: {0} state={1} lastRun={2} lastResult={3} nextRun={4}' -f $TaskName, $task.State, $taskInfo.LastRunTime, $taskInfo.LastTaskResult, $taskInfo.NextRunTime)
            } else {
                Write-Host ('Task: {0} NOT REGISTERED' -f $TaskName)
            }
        } catch {
            Write-Host ('Task query failed: ' + $_.Exception.Message)
        }
        Write-Host ('Installed script present: {0}' -f (Test-Path -LiteralPath $InstalledPath))

        Write-Host '--- last log lines ---'
        if (Test-Path -LiteralPath $LogPath) {
            Get-Content -LiteralPath $LogPath -Tail 20 -ErrorAction SilentlyContinue | ForEach-Object { Write-Host $_ }
        } else {
            Write-Host '(no log yet)'
        }

        Write-Host '--- devices ---'
        foreach ($id in @($IdIpcc, $IdGlinkAux, $IdQcGlink, $IdPmicGlink, $IdBattery)) {
            $info = Get-DeviceInfo -InstanceId $id
            Write-Host (Format-DeviceInfo $info)
            # QCOM06E1 is display-only; it is not part of the repaired chain.
            if ($id -ne $IdGlinkAux -and (Test-DeviceBad -Info $info)) { $failing = $true }
        }

        Write-Host '--- battery ---'
        try {
            $battery = Get-CimInstance -ClassName Win32_Battery -ErrorAction SilentlyContinue | Select-Object -First 1
            if ($battery) {
                Write-Host ('Battery EstimatedChargeRemaining={0}' -f $battery.EstimatedChargeRemaining)
            } else {
                Write-Host 'Battery: no Win32_Battery instance.'
            }
        } catch {
            try {
                $battery = Get-WmiObject -Class Win32_Battery -ErrorAction SilentlyContinue | Select-Object -First 1
                if ($battery) {
                    Write-Host ('Battery EstimatedChargeRemaining={0}' -f $battery.EstimatedChargeRemaining)
                } else {
                    Write-Host 'Battery: no instance.'
                }
            } catch {
                Write-Host ('Battery query failed: ' + $_.Exception.Message)
            }
        }

        $result = 0
        if ($failing) { $result = 1 }
        Write-Log ('Status: complete; failingDevices=' + $failing)
        return $result
    } finally {
        Trim-Log
    }
}

try {
    try {
        if (-not (Test-Path -LiteralPath $ToolsDir)) {
            New-Item -ItemType Directory -Path $ToolsDir -Force -ErrorAction SilentlyContinue | Out-Null
        }
    } catch { }

    switch ($Mode) {
        'Install'   { $exitCode = Invoke-Install }
        'Uninstall' { $exitCode = Invoke-Uninstall }
        'RunOnce'   { $exitCode = Invoke-RunOnce }
        default     { $exitCode = Invoke-Status }
    }
} catch {
    Write-Log ('Fatal error: ' + $_.Exception.Message) 'ERROR'
    $exitCode = 2
}
exit $exitCode
