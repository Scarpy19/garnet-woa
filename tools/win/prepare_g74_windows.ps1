# Elevated. Supply a separately signed .4411 package; never restart the parent.
[CmdletBinding()]
param(
    [string]$Inf = 'C:\drivers\qcsubsys7280-garnet-g74\qcsubsys7280-garnet.4411.inf',
    [string]$Backup = 'C:\drivers\g74-parent-backup',
    [switch]$Rollback
)
$ErrorActionPreference = 'Stop'
function Run-Pnp([string[]]$Arguments) {
    & pnputil.exe @Arguments
    if ($LASTEXITCODE -ne 0) { throw "pnputil failed ($LASTEXITCODE): $Arguments" }
}
$parents = @(Get-PnpDevice -PresentOnly | Where-Object { $_.InstanceId -like 'ACPI\QCOM0AE2\*' })
if ($parents.Count -ne 1) { throw "Expected one present QCOM0AE2 parent; found $($parents.Count)." }
$children = @(Get-PnpDevice -PresentOnly | Where-Object { $_.InstanceId -like 'WPSS\VEN_QCOM&DEV_0A28\*' })
if ($Rollback) {
    $saved = @(Get-ChildItem -Path $Backup -Filter '*.inf' -Recurse)
    if ($saved.Count -ne 1) { throw "Expected one exported parent INF in $Backup." }
    Run-Pnp @('/add-driver', $saved[0].FullName, '/install')
    Write-Warning 'Windows may retain higher-ranked .4411. Verify parent published INF; rollback is not confirmed until the intended package is bound after reboot. Child remains disabled.'
} else {
    if ($children.Count -ne 1) { throw "Expected one present child to disable; found $($children.Count). No changes made." }
    if (-not (Test-Path -LiteralPath $Inf -PathType Leaf)) { throw "Signed package INF not found: $Inf" }
    $driver = Get-CimInstance Win32_PnPSignedDriver | Where-Object { $_.DeviceID -eq $parents[0].InstanceId }
    if (@($driver).Count -ne 1 -or $driver.InfName -notmatch '^oem\d+\.inf$') { throw 'Cannot identify current parent published INF.' }
    if (Test-Path -LiteralPath $Backup) { throw "Backup already exists: $Backup; preserve it or choose another path." }
    New-Item -ItemType Directory -Path $Backup | Out-Null
    Run-Pnp @('/export-driver', $driver.InfName, $Backup)
    Run-Pnp @('/disable-device', $children[0].InstanceId)
    $child = Get-PnpDevice -InstanceId $children[0].InstanceId
    if ($child.Problem -ne 22) { throw "Child not confirmed disabled (problem=$($child.Problem)); parent not installed." }
    Run-Pnp @('/add-driver', $Inf, '/install')
    Write-Warning 'Reboot required; verify disabled child persists and .4411 is bound. Parent cannot necessarily restart live.'
}
Get-PnpDevice -InstanceId $parents[0].InstanceId | Format-List Status,Problem,InstanceId
Get-CimInstance Win32_PnPSignedDriver | Where-Object { $_.DeviceID -eq $parents[0].InstanceId } | Format-List DeviceID,InfName,DriverVersion
if ($children.Count -eq 1) { Get-PnpDevice -InstanceId $children[0].InstanceId | Format-List Status,Problem,InstanceId }
