param([switch]$Rollback, [string]$PublishedInf)
$ErrorActionPreference = 'Stop'
$stage = 'C:\drivers\qcsubsys7280-garnet'
if ($Rollback) {
    if ($PublishedInf -notmatch '^oem\d+\.inf$') { throw 'Specify -PublishedInf oemNN.inf from the installation output.' }
    pnputil /delete-driver $PublishedInf /uninstall
    if ($LASTEXITCODE -ne 0) { throw "pnputil rollback failed: $LASTEXITCODE" }
    exit
}
$cert = Get-ChildItem Cert:\LocalMachine\My -CodeSigningCert | Where-Object Subject -eq 'CN=GARNET TEST SIGNING 2020' | Sort-Object NotAfter -Descending | Select-Object -First 1
if (-not $cert) { throw 'Test-signing certificate not found.' }
if (Test-Path 'C:\drivers\garnet-nonexistent-wpss') { throw 'Fail-closed resource path exists; stop.' }
$sys = Join-Path $stage 'qcsubsys7280.sys'
if ((Get-FileHash $sys -Algorithm SHA256).Hash -ne 'A53897D4AA0F95223DD5DB253BFE054629144E20C81386EC545672B9FD6305E8') { throw 'Unexpected original SYS hash.' }
$sig = Set-AuthenticodeSignature $sys $cert -HashAlgorithm SHA256
if ($sig.Status -ne 'Valid') { throw "SYS signing failed: $($sig.Status)" }
$cat = Join-Path $stage 'qcsubsys7280-garnet.cat'
if (Test-Path $cat) { Remove-Item $cat }
New-FileCatalog -Path $stage -CatalogFilePath $cat -CatalogVersion 2.0 | Out-Null
$sig = Set-AuthenticodeSignature $cat $cert -HashAlgorithm SHA256
if ($sig.Status -ne 'Valid') { throw "Catalog signing failed: $($sig.Status)" }
pnputil /add-driver (Join-Path $stage 'qcsubsys7280-garnet.inf')
if ($LASTEXITCODE -ne 0) { throw "pnputil failed: $LASTEXITCODE" }
pnputil /enum-drivers | Select-String -Context 1,6 'qcsubsys7280-garnet'
