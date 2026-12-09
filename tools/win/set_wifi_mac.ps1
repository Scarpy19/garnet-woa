# Sets qcwlan NetworkAddress from a private file (first MAC found in it). No MAC stored in repo.
# Run elevated on Windows: .\set_wifi_mac.ps1 -MacFile C:\private\wifi_mac.txt   (undo: -Remove)
param([string]$MacFile, [switch]$Remove)
$ErrorActionPreference = 'Stop'
$nic = @(Get-PnpDevice -Class Net -PresentOnly | Where-Object {
    (Get-PnpDeviceProperty -InstanceId $_.InstanceId -KeyName DEVPKEY_Device_Service).Data -like 'qcwlan*' })
if ($nic.Count -ne 1) { throw "expected 1 qcwlan adapter, found $($nic.Count)" }
$id = $nic[0].InstanceId
$drv = (Get-PnpDeviceProperty -InstanceId $id -KeyName DEVPKEY_Device_Driver).Data
$key = "HKLM:\SYSTEM\CurrentControlSet\Control\Class\$drv"

if ($Remove) {
    Remove-ItemProperty $key NetworkAddress -ErrorAction SilentlyContinue
} else {
    if ((Get-Content -Raw $MacFile) -notmatch '(?:[0-9A-Fa-f]{2}[:-]?){5}[0-9A-Fa-f]{2}') { throw 'no MAC in file' }
    $mac = ($Matches[0] -replace '[:-]').ToUpper()
    if ($mac -eq '000000000000' -or ([Convert]::ToByte($mac.Substring(0, 2), 16) -band 1)) { throw 'not a unicast MAC' }
    Set-ItemProperty $key NetworkAddress $mac -Type String
    $rb = (Get-ItemProperty $key NetworkAddress).NetworkAddress
    if ($rb -ne $mac) { throw "readback mismatch at $key" }
}
pnputil /restart-device $id
Start-Sleep 10
$a = Get-NetAdapter | Where-Object { $_.PnPDeviceID -eq $id }
if (-not $a) { throw 'adapter not back after restart; check Device Manager or reboot' }
if ($Remove) { 'NetworkAddress removed' }
elseif (($a.MacAddress -replace '-') -eq $mac) { 'OK: adapter MAC matches file' }
else { Write-Warning 'adapter MAC differs from file: override ignored (reboot and recheck)' }
