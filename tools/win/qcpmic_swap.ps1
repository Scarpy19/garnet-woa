# qcpmic_swap.ps1 - replace the bound qcpmic7280.sys with the PM6450-patched, test-signed build.
# Run elevated (admin or SYSTEM) on garnet Windows. Reboot afterwards (boot-start driver).
# Prereq: copy your patched qcpmic7280.sys (unsigned, sha256 ed8e1e91...) to -WorkDir.
# Cert (LocalMachine\My): -CertThumbprint, or newest code-signing cert with -CertSubject.
# Usage:  powershell -ExecutionPolicy Bypass -File C:\drivers\qcpmic-patch\qcpmic_swap.ps1 [-WhatIf]
#   -WhatIf: all checks + backup to C:\drivers\qcpmic-patch; no signing, nothing written in DriverStore.
# Recovery if Windows does not boot: tools/pc/recover_qcpmic.sh (offline, one-time exception).
param([switch]$WhatIf, [string]$WorkDir = 'C:\drivers\qcpmic-patch',
      [string]$CertThumbprint, [string]$CertSubject = 'CN=Garnet miniPEP Test')
$ErrorActionPreference = 'Stop'

$ORIG_SHA     = '541B974B313654458E38C052A2C98B2FB26D646D08CF6843C3F95383483AAABD'
$UNSIGNED_SHA = 'ED8E1E91A7E5D54B6FF63571CF7EB407F197CFA8902D43409F681AF7D09420A0'

function Sha($p) { (Get-FileHash -Algorithm SHA256 -LiteralPath $p).Hash }
function Die($m) { Write-Host "ERROR: $m"; exit 1 }

Write-Host "== qcpmic_swap  WhatIf=$WhatIf"
$bcd = (bcdedit /enum '{current}') -join "`n"
if ($bcd -notmatch '(?im)^testsigning\s+Yes') { Die 'testsigning is not Yes on {current}' }

# 1. Bound driver: device info (informational) + service ImagePath (authoritative)
Write-Host '-- pnputil ACPI\QCOM0A2B'
pnputil /enum-devices /deviceid 'ACPI\QCOM0A2B' /drivers | Out-Host
$svc = Get-ItemProperty -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Services\qcpmic'
Write-Host "Service qcpmic: Start=$($svc.Start) ImagePath=$($svc.ImagePath)"
if ($svc.Start -ne 0) { Write-Host "WARN: Start=$($svc.Start), expected 0 (boot)" }
$ip = $svc.ImagePath -replace '^\\\?\?\\', '' -replace '^(?i)\\SystemRoot\\', ''
if ($ip -notmatch '^[A-Za-z]:\\') { $ip = Join-Path $env:SystemRoot $ip }
if (-not (Test-Path -LiteralPath $ip)) { Die "ImagePath file not found: $ip" }
$target = (Resolve-Path -LiteralPath $ip).Path
$dir = Split-Path $target
Write-Host "Target: $target"

$sys32 = Join-Path $env:SystemRoot 'System32\drivers\qcpmic7280.sys'
if (Test-Path -LiteralPath $sys32) {
    if ($sys32 -ieq $target) { Write-Host 'NOTE: service uses System32\drivers copy (target above)' }
    else { Write-Host "NOTE: $sys32 exists but is NOT the service image (sha256 $(Sha $sys32)); left untouched" }
}
Get-ChildItem "$env:SystemRoot\System32\DriverStore\FileRepository" -Directory -Filter 'qcpmic7280.inf_arm64_*' |
    ForEach-Object { Write-Host "DriverStore pkg: $($_.FullName)" }

# 2. Verify current file is the original
$cur = Sha $target
Write-Host "Current sha256: $cur"
if ($cur -ne $ORIG_SHA) { Die "current file is not the original qcpmic7280.sys ($ORIG_SHA); already patched or other version" }

# 3. Verify patched input
$patched = Join-Path $WorkDir 'qcpmic7280.sys'
if (-not (Test-Path -LiteralPath $patched)) { Die "missing $patched" }
if ((Sha $patched) -ne $UNSIGNED_SHA) { Die "$patched sha256 != $UNSIGNED_SHA (must be the unsigned output of qcpmic_patch.py)" }

# 4. Backups
$bkWork = Join-Path $WorkDir 'qcpmic7280.sys.orig'
Copy-Item -LiteralPath $target -Destination $bkWork -Force
if ((Sha $bkWork) -ne $ORIG_SHA) { Die 'backup to WorkDir failed hash check' }
Write-Host "Backup: $bkWork"
$bkStore = Join-Path $dir 'qcpmic7280.sys.orig'
if ($WhatIf) { Write-Host "WhatIf: would takeown+grant Administrators on $dir and $target; copy $target -> $bkStore" }
else {
    # DriverStore pkg dir: only SYSTEM has write; take ownership + grant Administrators first
    takeown /f $dir /a | Out-Host
    icacls $dir /grant '*S-1-5-32-544:(OI)(CI)(M)' | Out-Host
    takeown /f $target /a | Out-Host
    icacls $target /grant '*S-1-5-32-544:F' | Out-Host
    Copy-Item -LiteralPath $target -Destination $bkStore -Force
    if ((Sha $bkStore) -ne $ORIG_SHA) { Die 'DriverStore backup failed hash check' }
    Write-Host "Backup: $bkStore"
}

# 5. Sign a copy
$cert = Get-ChildItem Cert:\LocalMachine\My -CodeSigningCert | Where-Object {
        if ($CertThumbprint) { $_.Thumbprint -eq $CertThumbprint.Replace(' ','') } else { $_.Subject -eq $CertSubject } } |
    Sort-Object NotAfter -Descending | Select-Object -First 1
if (-not $cert) { Die "no matching code-signing cert in LocalMachine\My (-CertThumbprint / -CertSubject)" }
Write-Host "Cert: $($cert.Thumbprint) NotBefore=$($cert.NotBefore) NotAfter=$($cert.NotAfter)"
$signed = Join-Path $WorkDir 'qcpmic7280.signed.sys'
if ($WhatIf) {
    Write-Host "WhatIf: would sign copy -> $signed (SHA256), rename $target -> .old, copy signed -> $target"
    Write-Host "DRIVERSTORE PATH (for offline recovery): $target"
    exit 0
}
Copy-Item -LiteralPath $patched -Destination $signed -Force
$r = Set-AuthenticodeSignature -LiteralPath $signed -Certificate $cert -HashAlgorithm SHA256
$v = Get-AuthenticodeSignature -LiteralPath $signed
Write-Host "Sign: $($r.Status)  Verify: $($v.Status) $($v.StatusMessage)"
if ($v.Status -ne 'Valid') { Die 'signature not Valid; DriverStore untouched' }
$signedSha = Sha $signed
Write-Host "Signed sha256: $signedSha"

# 6. Replace (loaded image: rename works, overwrite does not)
$old = Join-Path $dir 'qcpmic7280.sys.old'
if (Test-Path -LiteralPath $old) { Remove-Item -LiteralPath $old -Force }
Rename-Item -LiteralPath $target -NewName 'qcpmic7280.sys.old'
try { Copy-Item -LiteralPath $signed -Destination $target -Force }
catch { Rename-Item -LiteralPath $old -NewName 'qcpmic7280.sys'; Die "copy failed, original restored: $_" }
$new = Sha $target
Write-Host "New sha256: $new"
if ($new -ne $signedSha) { Remove-Item -LiteralPath $target -Force; Rename-Item -LiteralPath $old -NewName 'qcpmic7280.sys'; Die 'hash mismatch after copy, original restored' }
Write-Host "Verify target sig: $((Get-AuthenticodeSignature -LiteralPath $target).Status)"
Write-VolumeCache -DriveLetter C
Write-Host "OK. DRIVERSTORE PATH (for offline recovery): $target"
Write-Host "Backups: $bkStore ; $bkWork ; $old. Reboot required."
