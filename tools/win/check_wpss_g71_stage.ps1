$ErrorActionPreference = 'Stop'
$root = 'C:\drivers\garnet-wpss'
$manifest = Get-Content (Join-Path $root 'manifest.json') -Raw | ConvertFrom-Json
if ($manifest.files.'wpss.mbn'.sha256 -ne '357929ee54624b741f902f4cbe3f23d3ee7069c5fcf8ed8c41ae8da91e95c2f7') { throw 'Unexpected firmware manifest.' }
foreach ($file in $manifest.files.PSObject.Properties) {
    if ($file.Name -notmatch '^wpss\.(mdt|mbn|b\d\d)$') { throw 'Invalid firmware basename.' }
    $path = Join-Path $root $file.Name
    if ((Get-Item $path).Length -ne $file.Value.size -or (Get-FileHash $path -Algorithm SHA256).Hash -ne $file.Value.sha256) {
        throw "Firmware mismatch: $($file.Name)"
    }
}
Write-Output 'All 12 firmware files match archived source/reassembly manifest.'
$present = @(Get-PnpDevice -PresentOnly)
if ($present | Where-Object InstanceId -match '^ACPI\\QCOM(04DF|06DC)\\') { throw 'PIL/TFTP device unexpectedly present on current G70.' }
foreach ($device in $present | Where-Object InstanceId -match 'QCOM0AE2|VEN_QCOM&DEV_0A28') {
    $inf = (Get-PnpDeviceProperty -InstanceId $device.InstanceId -KeyName DEVPKEY_Device_DriverInfPath).Data
    $expected = if ($device.InstanceId -match '^ACPI\\') { 'oem33.inf' } else { 'oem32.inf' }
    if ($inf -ne $expected) { throw "Active binding changed: $inf != $expected" }
    Write-Output "$($device.InstanceId): $inf $($device.Status)"
}
$drivers = Get-CimInstance Win32_SystemDriver | Where-Object Name -match '^(qcsubsys|qcwlan|qcPILC|QcTftpKmdf|qcpdsr)$'
if ($drivers | Where-Object { $_.Name -match '^(qcPILC|QcTftpKmdf)$' -and $_.State -eq 'Running' }) { throw 'PIL/TFTP unexpectedly running.' }
$drivers | Select-Object Name,State | Format-Table -AutoSize
(Get-CimInstance Win32_OperatingSystem).LastBootUpTime
