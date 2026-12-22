# Self-check of garnet_settings.ps1 on Linux with a simulated Windows: pwsh -NoProfile -File garnet_settings.test.ps1
$ErrorActionPreference = 'Stop'
$script = Join-Path $PSScriptRoot garnet_settings.ps1
$dir = Join-Path ([IO.Path]::GetTempPath()) "garnet-settings-$PID"
$bak = Join-Path $dir backup.xml

$global:reg = @{}; $global:svc = @{}; $global:task = @{}; $global:pc = @{}; $global:mp = @{}
function Test-Path($LiteralPath) { if ($LiteralPath -like 'HKLM:*') { $reg.ContainsKey($LiteralPath) } else { [IO.File]::Exists($LiteralPath) } }
function Get-Item($LiteralPath) {
    $o = [pscustomobject]@{ V = $reg[$LiteralPath] }
    $o | Add-Member ScriptMethod GetValueNames { @($this.V.Keys) }
    $o | Add-Member ScriptMethod GetValueKind { param($n) $this.V[$n][0] }
    $o | Add-Member ScriptMethod GetValue { param($n) $this.V[$n][1] }
    $o
}
function New-Item($Path, $ItemType, [switch]$Force) { if ($Path -like 'HKLM:*') { $reg[$Path] = @{} } else { [void][IO.Directory]::CreateDirectory($Path) } }
function New-ItemProperty($LiteralPath, $Name, $PropertyType, $Value, [switch]$Force) { $reg[$LiteralPath][$Name] = @($PropertyType, $Value) }
function Remove-ItemProperty($LiteralPath, $Name) { $reg[$LiteralPath].Remove($Name) }
function Get-Service($Name) { if ($svc[$Name]) { [pscustomobject]@{ StartType = $svc[$Name]; Status = 'Running' } } }
function Set-Service($Name, $StartupType) { $svc[$Name] = $StartupType }
function Stop-Service($Name, [switch]$Force) { }
function Get-ScheduledTask { foreach ($k in @($task.Keys)) { [pscustomobject]@{ TaskName = $k; TaskPath = $task[$k][0]; State = $task[$k][1] } } }
function Enable-ScheduledTask($TaskPath, $TaskName) { $task[$TaskName][1] = 'Ready' }
function Disable-ScheduledTask($TaskPath, $TaskName) { $task[$TaskName][1] = 'Disabled' }
function Get-MpComputerStatus { [pscustomobject]@{ IsTamperProtected = $mp.tamper; RealTimeProtectionEnabled = -not $mp.off } }
function Get-MpPreference { [pscustomobject]@{ DisableRealtimeMonitoring = $mp.off } }
function Set-MpPreference($DisableRealtimeMonitoring) { if ($mp.fail) { throw 'denied' }; $mp.off = $DisableRealtimeMonitoring }
function Write-VolumeCache { }
function Move-Item($LiteralPath, $Destination) { [IO.File]::Move($LiteralPath, $Destination) }
function powercfg {
    $global:LASTEXITCODE = 0
    switch ($args[0]) {
        '/getactivescheme' { 'GUID de plan: 381b4222-f694-41f0-9685-ff5bb260df2e  (Equilibrado)' }
        '/qh' { 'Indice 000'; 'Indice 001'; "Corriente alterna: 0x0000000$($pc.ac)"; "Corriente continua: 0x0000000$($pc.dc)" }
        '/setacvalueindex' { $pc.ac = $args[4] }
        '/setdcvalueindex' { $pc.dc = $args[4] }
        '/hibernate' { $reg['HKLM:\SYSTEM\CurrentControlSet\Control\Power']['HibernateEnabled'] = @('DWord', [int]($args[1] -eq 'on')) }
    }
}
function Reset-Windows {
    if ([IO.Directory]::Exists($dir)) { [IO.Directory]::Delete($dir, $true) }
    $reg.Clear(); $svc.Clear(); $task.Clear()
    $reg['HKLM:\SYSTEM\CurrentControlSet\Control\Power'] = @{ HibernateEnabled = @('DWord', 1) }
    $reg['HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\DriverSearching'] = @{ SearchOrderConfig = @('DWord', 1); Other = @('String', 'keep') }
    $reg['HKLM:\SOFTWARE\Microsoft\WindowsUpdate\UX\Settings'] = @{ PauseUpdatesExpiryTime = @('String', '2027-01-01T00:00:00Z') }
    $svc.SysMain = 'Automatic'; $svc.edgeupdatem = 'Manual'
    $task.MicrosoftEdgeUpdateTaskMachineCore = @('\', 'Ready')
    $task.MicrosoftEdgeUpdateTaskMachineUA = @('\', 'Disabled')
    $task['Windows Defender Scheduled Scan'] = @('\Microsoft\Windows\Windows Defender\', 'Ready')
    $task.Unrelated = @('\', 'Ready')
    $pc.ac = 1; $pc.dc = 1; $mp.off = $false; $mp.tamper = $false; $mp.fail = $false
}
function Snapshot {
    $r = foreach ($k in $reg.Keys | Sort-Object) { foreach ($n in $reg[$k].Keys | Sort-Object) { "$k|$n|$($reg[$k][$n] -join ',')" } }
    $s = foreach ($k in $svc.Keys | Sort-Object) { "$k=$($svc[$k])" }
    $t = foreach ($k in $task.Keys | Sort-Object) { "$k=$($task[$k][1])" }
    ($r + $s + $t + "usb=$($pc.ac)/$($pc.dc)" + "rtp off=$($mp.off)") -join "`n"
}
function Assert($ok, $what) { if (-not $ok) { throw "FAIL: $what" }; "ok   $what" }
$wu = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate'

Reset-Windows; $before = Snapshot
$null = & $script -Read -Backup $bak
Assert ((Snapshot) -eq $before -and -not (Test-Path $bak)) '-Read changes nothing'

$out = & $script -Backup $bak
Assert ("$out" -match 'OK\. Reboot') 'apply reports OK'
Assert ($reg["$wu\AU"].NoAutoUpdate[1] -eq 1 -and $svc.SysMain -eq 'Disabled' -and $pc.ac -eq 0 -and $pc.dc -eq 0) 'apply sets registry, service, USB'
Assert ($reg['HKLM:\SYSTEM\CurrentControlSet\Control\Power'].HibernateEnabled[1] -eq 0) 'apply turns hibernation off'
Assert ($reg['HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\DriverSearching'].Other[1] -eq 'keep') 'apply keeps other values of the key'
Assert (-not $mp.off -and $task['Windows Defender Scheduled Scan'][1] -eq 'Ready') 'apply without -Defender leaves Defender alone'
$null = & $script -Defender -Backup $bak
Assert ($mp.off -and $task['Windows Defender Scheduled Scan'][1] -eq 'Disabled' -and $task.Unrelated[1] -eq 'Ready') '-Defender later adds Defender only'
$null = & $script -Rollback -Backup $bak
Assert ((Snapshot) -eq $before) 'rollback after two runs restores the first state'
Assert (-not (Test-Path $bak)) 'rollback removes the used backup'

Reset-Windows; $mp.tamper = $true; $before = Snapshot
$err = try { $null = & $script -Defender -Backup $bak } catch { "$_" }
Assert ($err -match 'Tamper' -and (Snapshot) -eq $before) 'Tamper Protection on: stops, changes nothing'

Reset-Windows; $null = & $script -Defender -Backup $bak; $mp.fail = $true
$out = & $script -Rollback -Backup $bak
Assert ("$out" -match 'FAILED: 1' -and $LASTEXITCODE -eq 1 -and (Test-Path $bak)) 'failed rollback reports it and keeps the backup'

[IO.Directory]::Delete($dir, $true)
'ALL OK'
