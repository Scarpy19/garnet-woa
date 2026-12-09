# G79 startup-gap discriminator: install qcwlan INF .4405 (waitWlfwSvcTimeout=10) and arm the
# boot autologger. Run elevated on the phone (scp package to C:\drivers\qcwlan7180-garnet first).
# Rollback: reinstall the .4404 package (backup qcwlan7180-garnet.4404.inf.bak in repo).
param([switch]$Rollback)
$ErrorActionPreference = 'Stop'
$stage = 'C:\drivers\qcwlan7180-garnet'
$sys = Join-Path $stage 'qcwlan7280.sys'
if (-not (Test-Path $sys)) { $sys = Join-Path $stage 'qcwlan7180.sys' }
if ((Get-FileHash $sys -Algorithm SHA256).Hash -ne '17AA64242AB11C69C0248F432A90B5EC1E6F8F0C32186C6160BF2E370A0357A5') { throw 'Unexpected original SYS hash.' }
$cert = Get-ChildItem Cert:\LocalMachine\My -CodeSigningCert | Where-Object Subject -eq 'CN=GARNET TEST SIGNING 2020' | Sort-Object NotAfter -Descending | Select-Object -First 1
if (-not $cert) { throw 'Test-signing certificate not found.' }
$sig = Set-AuthenticodeSignature $sys $cert -HashAlgorithm SHA256
if ($sig.Status -ne 'Valid') { throw "SYS signing failed: $($sig.Status)" }
Remove-Item (Join-Path $stage '*.cat') -ErrorAction 0
New-FileCatalog -Path $stage -CatalogFilePath (Join-Path $stage 'qcwlan7180-garnet.cat') -CatalogVersion 2.0 | Out-Null
$sig = Set-AuthenticodeSignature (Join-Path $stage 'qcwlan7180-garnet.cat') $cert -HashAlgorithm SHA256
if ($sig.Status -ne 'Valid') { throw "Catalog signing failed: $($sig.Status)" }
$inf = Join-Path $stage ($(if ($Rollback) { 'qcwlan7180-garnet.4404.inf' } else { 'qcwlan7180-garnet.inf' }))
pnputil /add-driver $inf /install
if ($LASTEXITCODE -ne 0) { throw "pnputil failed: $LASTEXITCODE" }
# Boot autologger: qcwlan text provider (all keywords) into C:\drivers\gap-boot.etl.
$name = 'GarnetGapTest'
$base = "HKLM:\SYSTEM\CurrentControlSet\Control\WMI\Autologger\$name"
if ($Rollback) { Remove-Item $base -Recurse -ErrorAction 0; exit }
New-Item $base -Force | Out-Null
New-ItemProperty $base -Name Start -PropertyType DWord -Value 1 -Force | Out-Null
New-ItemProperty $base -Name Guid -PropertyType String -Value '{6202d9d4-b38c-4a56-a9eb-641f1db06aad}' -Force | Out-Null
New-ItemProperty $base -Name FileName -PropertyType String -Value 'C:\drivers\gap-boot.etl' -Force | Out-Null
New-ItemProperty $base -Name BufferSize -PropertyType DWord -Value 256 -Force | Out-Null
New-ItemProperty $base -Name MaximumBuffers -PropertyType DWord -Value 128 -Force | Out-Null
New-ItemProperty $base -Name MaxFileSize -PropertyType DWord -Value 64 -Force | Out-Null
$p = Join-Path $base '{bb6f5b93-635c-47be-816f-e895e77064a8}'
New-Item $p -Force | Out-Null
New-ItemProperty $p -Name Enabled -PropertyType DWord -Value 1 -Force | Out-Null
New-ItemProperty $p -Name EnableLevel -PropertyType DWord -Value 0xff -Force | Out-Null
New-ItemProperty $p -Name MatchAnyKeyword -PropertyType QWord -Value ([long]-1) -Force | Out-Null
'Ready: reboot Windows, then boot G79; gap-boot.etl will hold the boot trace.'
