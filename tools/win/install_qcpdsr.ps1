param([switch]$Rollback, [string]$PublishedInf)
# Stage C:\drivers\qcpdsr-garnet (INF + original qcpdsr.sys + wpssr.jsn), sign, catalog, add. Binds ACPI\QCOM06DF (G70+ DSDT \_SB.PDSR).
$ErrorActionPreference = 'Stop'
$stage = 'C:\drivers\qcpdsr-garnet'
if ($Rollback) {
    if ($PublishedInf -notmatch '^oem\d+\.inf$') { throw 'Specify -PublishedInf oemNN.inf from the installation output.' }
    pnputil /delete-driver $PublishedInf /uninstall
    if ($LASTEXITCODE -ne 0) { throw "pnputil rollback failed: $LASTEXITCODE" }
    exit
}
$cert = Get-ChildItem Cert:\LocalMachine\My -CodeSigningCert | Where-Object Subject -eq 'CN=GARNET TEST SIGNING 2020' | Sort-Object NotAfter -Descending | Select-Object -First 1
if (-not $cert) { throw 'Test-signing certificate not found.' }
$sys = Join-Path $stage 'qcpdsr.sys'
if ((Get-FileHash $sys -Algorithm SHA256).Hash -ne '7F3BA03911E10A9D19C0B0454EFD1BB84B06A2867330F60DCFA3924217A200BE') { throw 'Unexpected original SYS hash.' }
$sig = Set-AuthenticodeSignature $sys $cert -HashAlgorithm SHA256
if ($sig.Status -ne 'Valid') { throw "SYS signing failed: $($sig.Status)" }
$cat = Join-Path $stage 'qcpdsr-garnet.cat'
if (Test-Path $cat) { Remove-Item $cat }
New-FileCatalog -Path $stage -CatalogFilePath $cat -CatalogVersion 2.0 | Out-Null
$sig = Set-AuthenticodeSignature $cat $cert -HashAlgorithm SHA256
if ($sig.Status -ne 'Valid') { throw "Catalog signing failed: $($sig.Status)" }
pnputil /add-driver (Join-Path $stage 'qcpdsr-garnet.inf') /install
if ($LASTEXITCODE -ne 0 -and $LASTEXITCODE -ne 3010) { throw "pnputil failed: $LASTEXITCODE" }
pnputil /enum-drivers | Select-String -Context 1,6 'qcpdsr-garnet'
