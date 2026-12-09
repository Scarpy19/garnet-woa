param([switch]$Apply)

$ErrorActionPreference = 'Stop'
$backupRoot = 'C:\garnet\cleanup-backup'
$driverBackup = Join-Path $backupRoot 'drivers'
$drivers = @(Get-WindowsDriver -Online | Where-Object { $_.Driver -match '^oem\d+\.inf$' })
$allDevices = @(Get-PnpDevice -PresentOnly:$false)
$presentIds = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
Get-PnpDevice -PresentOnly | ForEach-Object { [void]$presentIds.Add($_.InstanceId) }
$presentInfs = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
foreach ($device in (Get-PnpDevice -PresentOnly)) {
    $inf = (Get-PnpDeviceProperty -InstanceId $device.InstanceId -KeyName DEVPKEY_Device_DriverInfPath -ErrorAction SilentlyContinue).Data
    if ($inf -match '^oem\d+\.inf$') { [void]$presentInfs.Add($inf) }
}
$serviceRecords = @(Get-ChildItem 'HKLM:\SYSTEM\CurrentControlSet\Services' | ForEach-Object {
    $p = Get-ItemProperty $_.PSPath -ErrorAction SilentlyContinue
    if ($p.ImagePath) { [pscustomobject]@{ Name = $_.PSChildName; Path = [string]$p.ImagePath } }
})
$servicePaths = @($serviceRecords.Path)
$keepInfs = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
foreach ($inf in $presentInfs) { [void]$keepInfs.Add($inf) }
foreach ($driver in $drivers) {
    $packageDir = Split-Path -Parent $driver.OriginalFileName
    $leaf = Split-Path -Leaf $packageDir
    if ($servicePaths | Where-Object { $_ -match [regex]::Escape($leaf) }) {
        [void]$keepInfs.Add($driver.Driver)
    }
}
$deleteDrivers = @($drivers | Where-Object { -not $keepInfs.Contains($_.Driver) })
$phantoms = @($allDevices | Where-Object { -not $presentIds.Contains($_.InstanceId) })
$tasks = @(Get-ScheduledTask -ErrorAction SilentlyContinue | ForEach-Object {
    $t = $_
    foreach ($a in $t.Actions) {
        if ($a.Execute -or $a.Arguments) { [pscustomobject]@{ Task = $t.TaskName; Text = "$($a.Execute) $($a.Arguments)" } }
    }
})
$registryReferences = [Collections.Generic.List[object]]::new()
Get-ChildItem 'HKLM:\SYSTEM' -Recurse -ErrorAction SilentlyContinue | ForEach-Object {
    try {
        $p = Get-ItemProperty $_.PSPath -ErrorAction Stop
        foreach ($prop in $p.PSObject.Properties) {
            if ($prop.Value -is [string]) { $registryReferences.Add([pscustomobject]@{ Key = $_.Name; Value = $prop.Value }) }
            elseif ($prop.Value -is [string[]]) { foreach ($v in $prop.Value) { $registryReferences.Add([pscustomobject]@{ Key = $_.Name; Value = $v }) } }
        }
    } catch {}
}

Write-Output "KEEP driver packages: $(@($drivers | Where-Object { $keepInfs.Contains($_.Driver) } | ForEach-Object Driver) -join ', ')"
Write-Output "DELETE unbound/unreferenced driver packages: $(@($deleteDrivers | ForEach-Object Driver) -join ', ')"
Write-Output "REMOVE Not-Present devices: $($phantoms.Count)"
Write-Output "File cleanup: unreferenced ETL/CSV/XML in C:\drivers and C:\garnet; obsolete test scripts/directories; MAC file; Windows Update download cache."
if (-not $Apply) {
    Write-Output 'Preview only. Re-run elevated with -Apply to execute.'
    return
}

# Do not race a capture or another cleanup/disarm operation.
$wprStatus = (& wpr.exe -status 2>&1 | Out-String)
if ($wprStatus -match 'WPR is recording') {
    & wpr.exe -cancel
    if ($LASTEXITCODE -ne 0) { throw 'wpr -cancel failed; refusing trace cleanup.' }
    $wprStatus = (& wpr.exe -status 2>&1 | Out-String)
}
if ($wprStatus -notmatch 'WPR is not recording') { throw 'WPR state is not confirmed idle.' }
$sessions = (& logman.exe query -ets 2>&1 | Out-String)
if ($LASTEXITCODE -ne 0) { throw 'logman query -ets failed.' }
if ($sessions -match '(?im)^\s*Garnet\S*\s+Trace\s+Running') {
    throw 'Garnet ETW session still running; wait for its disarm before cleanup.'
}

$null = New-Item -ItemType Directory -Force -Path $driverBackup

# Snapshot every package before removing any package/device.
foreach ($driver in $deleteDrivers) {
    $dest = Join-Path $driverBackup ($driver.Driver -replace '\.inf$','')
    $null = New-Item -ItemType Directory -Force -Path $dest
    & pnputil.exe /export-driver $driver.Driver $dest | Out-Null
    if ($LASTEXITCODE -ne 0 -or -not (Get-ChildItem $dest -Filter '*.inf' -Recurse -ErrorAction SilentlyContinue)) {
        throw "Export failed for $($driver.Driver); refusing package/device cleanup."
    }
}

# Remove device phantoms only. Present Bluetooth PAN/NAP/Wi-Fi devices are excluded by Present IDs.
$deviceFailures = [Collections.Generic.List[string]]::new()
foreach ($device in $phantoms) {
    & pnputil.exe /remove-device $device.InstanceId | Out-Null
    if ($LASTEXITCODE -ne 0) { $deviceFailures.Add("$($device.InstanceId) (exit $LASTEXITCODE)") }
}

$driverFailures = [Collections.Generic.List[string]]::new()
foreach ($driver in $deleteDrivers) {
    & pnputil.exe /delete-driver $driver.Driver | Out-Null
    if ($LASTEXITCODE -ne 0) { $driverFailures.Add("$($driver.Driver) (exit $LASTEXITCODE)") }
}

# Backup then remove only stale experimental autologgers; retain GarnetShutdown.
$autologgerRoot = 'HKLM:\SYSTEM\CurrentControlSet\Control\WMI\Autologger'
$loggerNames = @('GarnetGapTest','qcsubsys7280')
foreach ($name in $loggerNames) {
    $path = Join-Path $autologgerRoot $name
    if (Test-Path $path) {
        $key = "HKLM\SYSTEM\CurrentControlSet\Control\WMI\Autologger\$name"
        $backup = Join-Path $backupRoot "$name.reg"
        & reg.exe export $key $backup /y | Out-Null
        if ($LASTEXITCODE -ne 0) { throw "Autologger backup failed: $name" }
        Remove-Item -LiteralPath $path -Recurse -Force
    }
}

# Use the pre-cleanup registry snapshot for source-directory protection. For trace files,
# ignore only values owned by autologger keys removed above.
$initialReferences = @($registryReferences.Value) + $servicePaths + @($tasks | ForEach-Object Text)
$traceReferences = @($registryReferences | Where-Object { $_.Key -notmatch '\\Autologger\\(GarnetGapTest|qcsubsys7280)$' } | ForEach-Object Value) + $servicePaths + @($tasks | ForEach-Object Text)
function Test-PathReferenced([string]$Path, [bool]$Directory, [string[]]$ReferenceSet) {
    foreach ($value in $ReferenceSet) {
        if (-not $value) { continue }
        if ($value.IndexOf($Path, [StringComparison]::OrdinalIgnoreCase) -ge 0) { return $true }
        if ($Path.StartsWith($value.TrimEnd('\') + '\', [StringComparison]::OrdinalIgnoreCase)) { return $true }
        if ($Directory -and $value.StartsWith($Path.TrimEnd('\') + '\', [StringComparison]::OrdinalIgnoreCase)) { return $true }
    }
    return $false
}

# Specific obsolete experiment packages; references/tasks protect paths automatically.
$obsoleteDirs = @(
    'C:\drivers\garnet-smemprobe',
    'C:\drivers\qcwlan7280-garnet',
    'C:\drivers\qcwlan7280-backup',
    'C:\drivers\qcsubsys7280-garnet-g74',
    'C:\drivers\ft3683touch-1.0.12.0',
    'C:\drivers\ft3683touch-1.0.13.0',
    'C:\drivers\ft3683touch-1.0.16.0',
    'C:\drivers\g62-bt'
)
$dirFailures = [Collections.Generic.List[string]]::new()
foreach ($dir in $obsoleteDirs) {
    if (-not (Test-Path -LiteralPath $dir)) { continue }
    if (Test-PathReferenced $dir $true $initialReferences) {
        Write-Output "KEEP referenced directory: $dir"
        continue
    }
    Remove-Item -LiteralPath $dir -Recurse -Force
    if (Test-Path -LiteralPath $dir) { $dirFailures.Add($dir) }
}

# Remove trace artifacts when not referenced by any remaining logger/registry/service/task.
$traceFailures = [Collections.Generic.List[string]]::new()
foreach ($root in @('C:\drivers','C:\garnet')) {
    Get-ChildItem -LiteralPath $root -File -Recurse -Force -ErrorAction SilentlyContinue |
        Where-Object { $_.Extension -in '.etl','.csv','.xml' } | ForEach-Object {
            if (Test-PathReferenced $_.FullName $false $traceReferences) {
                Write-Output "KEEP referenced trace: $($_.FullName)"
            } else {
                Remove-Item -LiteralPath $_.FullName -Force -ErrorAction SilentlyContinue
                if (Test-Path -LiteralPath $_.FullName) { $traceFailures.Add($_.FullName) }
            }
        }
}

# Delete only stale PowerShell experiments, never current installer/rollback/collection
# tools or scripts referenced by the registry, services, tasks, or sibling scripts.
$keepScripts = @(
    'cleanup_20261208.ps1','disable_defender.ps1','esp_ssh_bridge.ps1','garnet_collect.ps1','install_esp_ssh_bridge.ps1',
    'install_qcipcrouter7280.ps1','install_qcipcc_c24.ps1','install_qcpdsr.ps1',
    'install_qcglink7280_boot.ps1','install_qcsubsys7280.ps1','install_qcwlan_4406.ps1',
    'install_qcwlan7180.ps1','pause_wu.ps1','revert_garnet_settings.ps1','Set-GarnetGlinkBootFix.ps1',
    'Set-GarnetMacs.ps1','set_wifi_mac.ps1','shutdown_trace.ps1','ssh_setup.ps1'
)
$scriptFiles = @(Get-ChildItem C:\drivers -File -Filter '*.ps1' -Recurse -Force -ErrorAction SilentlyContinue)
$scriptText = @{}
foreach ($file in $scriptFiles) {
    try { $scriptText[$file.FullName] = Get-Content -LiteralPath $file.FullName -Raw -ErrorAction Stop }
    catch { $scriptText[$file.FullName] = '' }
}
$scriptFailures = [Collections.Generic.List[string]]::new()
foreach ($file in $scriptFiles) {
    if ($keepScripts -contains $file.Name) { continue }
    if (Test-PathReferenced $file.FullName $false $initialReferences) { continue }
    $mentioned = $false
    foreach ($other in $scriptFiles) {
        if ($other.FullName -ne $file.FullName -and $scriptText[$other.FullName].IndexOf($file.Name, [StringComparison]::OrdinalIgnoreCase) -ge 0) {
            $mentioned = $true; break
        }
    }
    if ($mentioned) { continue }
    Remove-Item -LiteralPath $file.FullName -Force -ErrorAction SilentlyContinue
    if (Test-Path -LiteralPath $file.FullName) { $scriptFailures.Add($file.FullName) }
}

# Registry audit found GarnetWpss PDDumpPath references; retain that firmware tree.
if (Test-Path C:\drivers\garnet-wpss) { Write-Output 'KEEP C:\drivers\garnet-wpss: referenced by PDDumpPath registry values.' }

# Delete the tested, unreferenced MAC file; preserve ServiceState value and its backup.
if (Test-Path C:\Windows\System32\drivers\macaddress.txt) {
    if (Test-PathReferenced 'C:\Windows\System32\drivers\macaddress.txt' $false $initialReferences) {
        Write-Output 'KEEP macaddress.txt: a live reference was found.'
    } else {
        Remove-Item C:\Windows\System32\drivers\macaddress.txt -Force
    }
}

# Empty WU cache; restore only services that were running before this operation.
$wuNames = @('wuauserv','bits','dosvc')
$runningWu = @(Get-Service $wuNames | Where-Object Status -eq 'Running' | ForEach-Object Name)
foreach ($name in $runningWu) { Stop-Service -Name $name -Force -ErrorAction Stop }
Get-ChildItem C:\Windows\SoftwareDistribution\Download -Force -ErrorAction SilentlyContinue |
    Remove-Item -Recurse -Force -ErrorAction SilentlyContinue
foreach ($name in $runningWu) { Start-Service -Name $name -ErrorAction Continue }

$currentPresentIds = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
Get-PnpDevice -PresentOnly | ForEach-Object { [void]$currentPresentIds.Add($_.InstanceId) }
$remainingPhantoms = @(Get-PnpDevice -PresentOnly:$false | Where-Object { -not $currentPresentIds.Contains($_.InstanceId) })
Write-Output "RESULT: removed phantom devices=$($phantoms.Count - $deviceFailures.Count); remaining=$($remainingPhantoms.Count)"
Write-Output "RESULT: deleted driver packages=$($deleteDrivers.Count - $driverFailures.Count); failures=$($driverFailures -join '; ')"
Write-Output "RESULT: directory failures=$($dirFailures -join '; '); trace failures=$($traceFailures -join '; '); script failures=$($scriptFailures -join '; ')"
