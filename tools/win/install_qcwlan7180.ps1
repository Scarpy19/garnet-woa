# qcwlan7180 route. Elevated. Order: -Prepare (on G73) -> boot G77 -> (no switch) install. G73/G77 images deleted 2026-12-08; rebuild from .g73/.g77 sources.
# Copy first: C:\drivers\qcwlan7180-garnet\* and C:\drivers\garnet-amssstats\amssstats.sys.
# -Rollback removes the 7180 package + shim (safe on any image; if G77 crashes, boot G76 and run it). G76/G77 images deleted 2026-12-08.
# WARNING: with 7180 installed boot only G77/G76; older _CRS puts a GIC address where CE registers are expected. G76/G77 images deleted 2026-12-08 (rebuild from sources).
param([switch]$Prepare, [switch]$Rollback)
$ErrorActionPreference = 'Stop'
$pkg = 'C:\drivers\qcwlan7180-garnet'
$shim = 'C:\drivers\garnet-amssstats\amssstats.sys'
$svc = 'GarnetAmssStats'

function Remove-Package([string]$original, [string]$backup) {
    Get-WindowsDriver -Online | Where-Object { (Split-Path $_.OriginalFileName -Leaf) -eq $original } | ForEach-Object {
        if ($backup) {
            $d = Join-Path $backup ($_.Driver -replace '\.inf$')
            New-Item -ItemType Directory -Force $d | Out-Null
            pnputil /export-driver $_.Driver $d
            if ($LASTEXITCODE -ne 0) { throw "export $($_.Driver) failed" }
        }
        pnputil /delete-driver $_.Driver /uninstall /force
        if ($LASTEXITCODE -ne 0 -and $LASTEXITCODE -ne 3010) { throw "delete $($_.Driver) failed: $LASTEXITCODE" }
    }
}

if ($Rollback) {
    Remove-Package 'qcwlan7180-garnet.inf'
    if (Get-Service $svc -ErrorAction SilentlyContinue) { sc.exe delete $svc }
    'Rolled back. 7280 backups: C:\drivers\qcwlan7280-backup (package deleted 2026-12-08). Reboot.'
    exit
}
if ($Prepare) {
    # qcwlan7280 package deleted 2026-12-08; kept for machines with an old install.
    Remove-Package 'qcwlan7280-garnet.inf' 'C:\drivers\qcwlan7280-backup'
    'qcwlan7280 removed (package deleted 2026-12-08). Now boot a G77 rebuild (image deleted 2026-12-08; .g77 sources in patches/recipe-20261126/), then run without switches.'
    exit
}

# Require the G77 _CRS: Memory32Fixed RW 0x22800000/0x800000 in the live DSDT (G77 image deleted 2026-12-08; check applies to any rebuild).
$k = Get-ChildItem HKLM:\HARDWARE\ACPI\DSDT -Recurse | Where-Object { $_.GetValueNames() -contains '00000000' } | Select-Object -First 1
$aml = [BitConverter]::ToString([byte[]]$k.GetValue('00000000'))
if (-not $aml.Contains('86-09-00-01-00-00-80-22-00-00-80-00')) { throw 'Not booted with G77 DSDT; refusing.' }

$cert = Get-ChildItem Cert:\LocalMachine\My -CodeSigningCert | Where-Object Subject -eq 'CN=GARNET TEST SIGNING 2020' | Sort-Object NotAfter -Descending | Select-Object -First 1
if (-not $cert) { throw 'Test-signing certificate not found.' }
function Sign($f) { $r = Set-AuthenticodeSignature $f $cert -HashAlgorithm SHA256; if ($r.Status -ne 'Valid') { throw "sign $f : $($r.Status)" } }

if ((Get-FileHash "$pkg\qcwlan7180.sys").Hash -ne '17AA64242AB11C69C0248F432A90B5EC1E6F8F0C32186C6160BF2E370A0357A5') {
    if ((Get-AuthenticodeSignature "$pkg\qcwlan7180.sys").SignerCertificate.Thumbprint -ne $cert.Thumbprint) { throw 'Unexpected SYS.' }
}
# qcwlan7280 package deleted 2026-12-08; check kept for old installs.
if (Get-WindowsDriver -Online | Where-Object { (Split-Path $_.OriginalFileName -Leaf) -eq 'qcwlan7280-garnet.inf' }) { throw 'qcwlan7280 still installed; run -Prepare.' }

# Shim first: the miniport opens \Device\AMSSStats during init.
Sign $shim
Copy-Item $shim C:\Windows\System32\drivers\amssstats.sys -Force
if (-not (Get-Service $svc -ErrorAction SilentlyContinue)) {
    sc.exe create $svc type= kernel start= system binPath= System32\drivers\amssstats.sys
    if ($LASTEXITCODE -ne 0) { throw 'shim service create failed' }
}
if ((Get-Service $svc).Status -ne 'Running') { sc.exe start $svc; if ($LASTEXITCODE -ne 0) { throw 'shim start failed' } }

Sign "$pkg\qcwlan7180.sys"
Remove-Item "$pkg\qcwlan7180-garnet.cat" -ErrorAction SilentlyContinue
New-FileCatalog -Path $pkg -CatalogFilePath "$pkg\qcwlan7180-garnet.cat" -CatalogVersion 2.0 | Out-Null
Sign "$pkg\qcwlan7180-garnet.cat"
pnputil /add-driver "$pkg\qcwlan7180-garnet.inf" /install
if ($LASTEXITCODE -ne 0 -and $LASTEXITCODE -ne 3010) { throw "pnputil failed: $LASTEXITCODE" }
Get-PnpDevice -InstanceId 'WPSS\*' | Format-List Status, Problem, FriendlyName, InstanceId
