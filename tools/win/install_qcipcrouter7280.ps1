# Stage + sign + add the garnet WPSS-only IPC router package (binds ACPI\QCOM0A0D, present only on G67+).
# Rollback: pnputil /delete-driver <oemNN.inf> /uninstall /force, or boot an image without IPCR.
$ErrorActionPreference = 'Stop'
$stage = 'C:\drivers\qcipcrouter7280'
$cert = Get-ChildItem Cert:\LocalMachine\My -CodeSigningCert | ? Subject -eq 'CN=GARNET TEST SIGNING 2020' | sort NotAfter -Desc | select -First 1
foreach ($f in 'qcipcrouter7280.sys','qsocketipcrum.dll') {
  $s = Set-AuthenticodeSignature "$stage\$f" $cert -HashAlgorithm SHA256
  if ($s.Status -ne 'Valid') { throw "$f sign: $($s.Status)" } }
Remove-Item "$stage\*.cat" -EA 0
New-FileCatalog -Path $stage -CatalogFilePath "$stage\qcipcrouter7280-garnet.cat" -CatalogVersion 2.0 | Out-Null
$s = Set-AuthenticodeSignature "$stage\qcipcrouter7280-garnet.cat" $cert -HashAlgorithm SHA256
if ($s.Status -ne 'Valid') { throw "cat sign: $($s.Status)" }
pnputil /add-driver "$stage\qcipcrouter7280-garnet.inf"
pnputil /enum-drivers | Select-String -Context 0,6 'qcipcrouter7280-garnet' | Out-String
Get-ChildItem $stage | % { "$($_.Name) $((Get-FileHash $_.FullName).Hash.Substring(0,16))" }
