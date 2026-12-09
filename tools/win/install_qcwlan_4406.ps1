# qcwlan7180 .4406 package install: SYS with the 120000 ms Tree-interface NdisWaitEvent
# literal patched to 2000 ms (tools/pc/patch_qcwlan7180_trwait.py), INF DriverVer .4406 and
# waitWlfwSvcTimeout back to 60 so the only variable vs .4404 is the SYS literal.
# Elevated on the phone. Stage the repo package at C:\drivers\qcwlan7180-garnet-4406 first.
# -Rollback removes .4406 and returns the device to .4404 (oem37) if still in the driver store;
# otherwise reinstalls .4404 from C:\drivers\qcwlan7180-garnet\qcwlan7180-garnet.4404.inf.
param([switch]$Rollback)
$ErrorActionPreference = 'Stop'
$pkg = 'C:\drivers\qcwlan7180-garnet-4406'
$old = 'C:\drivers\qcwlan7180-garnet'
$inf = Join-Path $pkg 'qcwlan7180-garnet.inf'
$sys = Join-Path $pkg 'qcwlan7180.sys'
$cat = Join-Path $pkg 'qcwlan7180-garnet.cat'
$patched = 'B140D138C08F3FE3B9C2E15A68495D300CCF7A829DF7205FF0877CF938805756' # unsigned

$cert = Get-ChildItem Cert:\LocalMachine\My -CodeSigningCert | Where-Object Subject -eq 'CN=GARNET TEST SIGNING 2020' | Sort-Object NotAfter -Descending | Select-Object -First 1
if (-not $cert) { throw 'Test-signing certificate not found.' }
function Sign($f) { $r = Set-AuthenticodeSignature $f $cert -HashAlgorithm SHA256; if ($r.Status -ne 'Valid') { throw "sign $f : $($r.Status)" } }
function Add-Package($i) {
    pnputil /add-driver $i /install
    if ($LASTEXITCODE -ne 0 -and $LASTEXITCODE -ne 3010) { throw "pnputil $i failed: $LASTEXITCODE" }
}

if ($Rollback) {
    Get-WindowsDriver -Online | Where-Object {
        (Split-Path $_.OriginalFileName -Leaf) -eq 'qcwlan7180-garnet.inf' -and $_.Version -eq '1.0.4056.4406'
    } | ForEach-Object {
        pnputil /delete-driver $_.Driver /uninstall /force
        if ($LASTEXITCODE -ne 0 -and $LASTEXITCODE -ne 3010) { throw "delete $($_.Driver) failed: $LASTEXITCODE" }
    }
    $p4404 = Get-WindowsDriver -Online | Where-Object {
        (Split-Path $_.OriginalFileName -Leaf) -eq 'qcwlan7180-garnet.inf' -and $_.Version -eq '1.0.4056.4404'
    } | Select-Object -First 1
    if (-not $p4404) {
        if (-not (Test-Path "$old\qcwlan7180-garnet.4404.inf")) { throw '.4404 not in store and no 4404 INF staged.' }
        Sign "$old\qcwlan7180.sys"
        Remove-Item "$old\*.cat" -ErrorAction 0
        New-FileCatalog -Path $old -CatalogFilePath "$old\qcwlan7180-garnet.cat" -CatalogVersion 2.0 | Out-Null
        Sign "$old\qcwlan7180-garnet.cat"
        Add-Package "$old\qcwlan7180-garnet.4404.inf"
    } else {
        pnputil /scan-devices
    }
    Get-PnpDevice -InstanceId 'WPSS\*' | Format-List Status, Problem, FriendlyName, InstanceId
    exit
}

if ((Get-FileHash $sys).Hash -ne $patched) {
    if ((Get-AuthenticodeSignature $sys).SignerCertificate.Thumbprint -ne $cert.Thumbprint) { throw 'Unexpected SYS.' }
}
Sign $sys
Remove-Item $cat -ErrorAction 0
# Repo convention: New-FileCatalog (no WDK/inf2cat dependency).
New-FileCatalog -Path $pkg -CatalogFilePath $cat -CatalogVersion 2.0 | Out-Null
Sign $cat
Add-Package $inf
Get-PnpDevice -InstanceId 'WPSS\*' | Format-List Status, Problem, FriendlyName, InstanceId
