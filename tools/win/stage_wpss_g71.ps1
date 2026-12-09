# obsolete 2026-12-08: plan A packages deleted; kept for history
param(
    [ValidateSet('Inventory', 'qcpil', 'qctftp', 'qcsubsys', 'qcwlan', 'firmware')]
    [string]$Package = 'Inventory',
    [switch]$Rollback,
    [string]$PublishedInf
)
# G71 preparation only: never rebind/restart a present device; never reboot.
$ErrorActionPreference = 'Stop'
$packages = @{
    qcpil = @{ Dir='qcpil-garnet'; Inf='qcpil-garnet.inf'; Sys='qcpil.sys'; Hid='QCOM04DF'; Hash='276CB170EADD44D8723C20BAB663D4C59F3B5E478AE0FE66614C007B1AE12B26'; Stock=$false }
    qctftp = @{ Dir='qctftp-garnet'; Inf='qctftp-garnet.inf'; Sys='QcTftpKmdf.sys'; Hid='QCOM06DC'; Hash='91A1F0BFF1B8C35F02140630435125D38A65E0A66BB705A5FD156AB8083E719B'; Stock=$false }
    qcsubsys = @{ Dir='qcsubsys7280-garnet'; Inf='qcsubsys7280-garnet.inf'; Sys='qcsubsys7280.sys'; Hid='QCOM0AE2'; Hash='A53897D4AA0F95223DD5DB253BFE054629144E20C81386EC545672B9FD6305E8'; Stock=$false }
    qcwlan = @{ Dir='qcwlan7280-garnet'; Inf='qcwlan7280-garnet.inf'; Sys='qcwlan7280.sys'; Hid='VEN_QCOM&DEV_0A28'; Hash='09DD99C2EC0BAC3F544CE8A468C66F92815E4C2D0369C7C3E25A85CAA9D87F99'; Stock=$false }
    firmware = @{ Dir='wpss-firmware-garnet'; Inf='wpss-firmware-garnet.inf'; Hid='QCOM0AE2'; Stock=$false }
}
$present = @(Get-PnpDevice -PresentOnly)
$present | Where-Object InstanceId -match 'QCOM04DF|QCOM06DC|QCOM06E0|QCOM041B|QCOM023B|QCOM0AE2|VEN_QCOM&DEV_0A28' |
    Select-Object Status,Class,FriendlyName,InstanceId | Format-List
if ($Package -eq 'Inventory') {
    if ($Rollback) { throw 'Rollback requires -Package.' }
    exit
}
$p = $packages[$Package]
$bound = @($present | Where-Object {
    if ($_.InstanceId -match [regex]::Escape($p.Hid)) { return $true }
    if ($_.InstanceId -notmatch '^(ACPI|WPSS)\\') { return $false }
    $ids = @(Get-PnpDeviceProperty -InstanceId $_.InstanceId -KeyName DEVPKEY_Device_HardwareIds,DEVPKEY_Device_CompatibleIds -ErrorAction SilentlyContinue)
    return [bool](@($ids | ForEach-Object Data) -match [regex]::Escape($p.Hid))
})
if ($Rollback) {
    if ($PublishedInf -notmatch '^oem\d+\.inf$') { throw 'Specify -PublishedInf oemNN.inf from the staging output.' }
    if ($bound.Count) { throw 'Matching device present: rollback deferred until unbound; no uninstall/reset allowed.' }
    $packageInfo = & dism.exe /Online /Get-DriverInfo "/Driver:$PublishedInf" 2>&1 | Out-String
    if ($LASTEXITCODE -ne 0 -or $packageInfo -notmatch [regex]::Escape($p.Inf)) {
        throw 'Published INF does not match the selected package.'
    }
    # No /uninstall or /force: Windows must reject any package still in use.
    pnputil /delete-driver $PublishedInf
    if ($LASTEXITCODE -ne 0) { throw "Rollback failed: $LASTEXITCODE" }
    exit
}
$stage = Join-Path 'C:\drivers\g71-stage' $p.Dir
if ($Package -eq 'qctftp') {
    New-Item -ItemType Directory -Force 'C:\drivers\garnet-wpss\pddump' | Out-Null
}
$inf = Join-Path $stage $p.Inf
if (-not (Test-Path $inf)) { throw "Missing $inf" }
if ($p.Sys) {
    $sys = Join-Path $stage $p.Sys
    if ((Get-FileHash $sys -Algorithm SHA256).Hash -ne $p.Hash) { throw 'Unexpected original SYS hash; do not overwrite or reuse a signed staging directory.' }
}
if ($Package -eq 'qcsubsys' -and (Get-Content $inf -Raw) -notmatch '2\.0\.4056\.4409') { throw 'Parent must be .4409.' }
if (-not $p.Stock) {
    $cert = Get-ChildItem Cert:\LocalMachine\My -CodeSigningCert |
        Where-Object Subject -eq 'CN=GARNET TEST SIGNING 2020' |
        Sort-Object NotAfter -Descending | Select-Object -First 1
    if (-not $cert) { throw 'Test-signing certificate not found.' }
    if ($p.Sys) {
        $sig = Set-AuthenticodeSignature $sys $cert -HashAlgorithm SHA256
        if ($sig.Status -ne 'Valid') { throw "SYS signing failed: $($sig.Status)" }
    }
    $catName = [regex]::Match((Get-Content $inf -Raw), '(?im)^\s*CatalogFile\s*=\s*([^\r\n;]+)').Groups[1].Value.Trim()
    if ($catName -notmatch '^[A-Za-z0-9._-]+\.cat$') { throw 'Invalid catalog name.' }
    $cat = Join-Path $stage $catName
    if (Test-Path $cat) { Remove-Item $cat }
    New-FileCatalog -Path $stage -CatalogFilePath $cat -CatalogVersion 2.0 | Out-Null
    $sig = Set-AuthenticodeSignature $cat $cert -HashAlgorithm SHA256
    if ($sig.Status -ne 'Valid') { throw "Catalog signing failed: $($sig.Status)" }
}
if ($bound.Count) {
    Write-Output 'Matching HID present: STAGE ONLY; no /install, restart or rebind.'
    pnputil /add-driver $inf
} else {
    Write-Output 'Matching HID absent: install package unbound; no device will be started.'
    pnputil /add-driver $inf /install
}
if ($LASTEXITCODE -ne 0 -and $LASTEXITCODE -ne 3010) { throw "pnputil failed: $LASTEXITCODE" }
if ($LASTEXITCODE -eq 3010) { Write-Output 'Reboot requested by Windows; NOT performed.' }
pnputil /enum-drivers | Select-String -SimpleMatch -Context 1,6 $p.Inf
