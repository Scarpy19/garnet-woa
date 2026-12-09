# obsolete 2026-12-08: driver package deleted (qcwlan7280/qcpil plan A)
param([switch]$Rollback, [string]$PublishedInf)
# Stage C:\drivers\qcwlan7280-garnet (INF + original qcwlan7280.sys + donor BDF/regdb/Data.msc/qdss), sign, catalog, add.
# Binds WPSS\VEN_QCOM&DEV_0A28 (child created by qcsubsys from Desktop\0 / DSDT \_SB.WPSS.QWLN, G69+).
$ErrorActionPreference = 'Stop'
$stage = 'C:\drivers\qcwlan7280-garnet'
if ($Rollback) {
    if ($PublishedInf -notmatch '^oem\d+\.inf$') { throw 'Specify -PublishedInf oemNN.inf from the installation output.' }
    pnputil /delete-driver $PublishedInf /uninstall
    if ($LASTEXITCODE -ne 0) { throw "pnputil rollback failed: $LASTEXITCODE" }
    exit
}
$cert = Get-ChildItem Cert:\LocalMachine\My -CodeSigningCert | Where-Object Subject -eq 'CN=GARNET TEST SIGNING 2020' | Sort-Object NotAfter -Descending | Select-Object -First 1
if (-not $cert) { throw 'Test-signing certificate not found.' }
if (Test-Path (Join-Path $stage 'wpss.mbn')) { throw 'wpss.mbn must not be staged (no WPSS reload).' }
$sys = Join-Path $stage 'qcwlan7280.sys'
if ((Get-FileHash $sys -Algorithm SHA256).Hash -ne '09DD99C2EC0BAC3F544CE8A468C66F92815E4C2D0369C7C3E25A85CAA9D87F99') { throw 'Unexpected original SYS hash.' }
$sig = Set-AuthenticodeSignature $sys $cert -HashAlgorithm SHA256
if ($sig.Status -ne 'Valid') { throw "SYS signing failed: $($sig.Status)" }
$cat = Join-Path $stage 'qcwlan7280-garnet.cat'
if (Test-Path $cat) { Remove-Item $cat }
New-FileCatalog -Path $stage -CatalogFilePath $cat -CatalogVersion 2.0 | Out-Null
$sig = Set-AuthenticodeSignature $cat $cert -HashAlgorithm SHA256
if ($sig.Status -ne 'Valid') { throw "Catalog signing failed: $($sig.Status)" }
pnputil /add-driver (Join-Path $stage 'qcwlan7280-garnet.inf') /install
if ($LASTEXITCODE -ne 0 -and $LASTEXITCODE -ne 3010) { throw "pnputil failed: $LASTEXITCODE" }
pnputil /enum-drivers | Select-String -Context 1,6 'qcwlan7280-garnet'
