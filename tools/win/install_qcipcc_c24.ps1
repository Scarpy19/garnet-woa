# Swap the service ImagePath binary of qcipcc for the client24 build (Wi-Fi gate).
# Run elevated on garnet Windows (over ssh). Rollback: Restore-QcipccC23 below.
# Usage: powershell -File install_qcipcc_c24.ps1 [-Rollback]
param([switch]$Rollback)
$ErrorActionPreference = 'Stop'
$stage = 'C:\drivers\qcipcc-c24'
$ip = (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Services\qcipcc').ImagePath
$dst = $ip -replace '^\\SystemRoot', $env:SystemRoot -replace '^System32', "$env:SystemRoot\System32"
$bak = "$stage\qcipcc8280.c23.sys"
"ImagePath=$ip -> $dst"
takeown /f $dst | Out-Null; icacls $dst /grant Administrators:F | Out-Null
if ($Rollback) {
  Copy-Item $bak $dst -Force
} else {
  $cert = Get-ChildItem Cert:\LocalMachine\My -CodeSigningCert |
    Where-Object Subject -eq 'CN=GARNET TEST SIGNING 2020' |
    Sort-Object NotAfter -Descending | Select-Object -First 1
  $s = Set-AuthenticodeSignature "$stage\qcipcc8280.sys" $cert -HashAlgorithm SHA256
  if ($s.Status -ne 'Valid') { throw "sign: $($s.Status)" }
  if (-not (Test-Path $bak)) { Copy-Item $dst $bak }
  Copy-Item "$stage\qcipcc8280.sys" $dst -Force
}
Write-VolumeCache C
"dst  sha256 " + (Get-FileHash $dst).Hash
"bak  sha256 " + (Get-FileHash $bak).Hash
"sig  " + (Get-AuthenticodeSignature $dst).Status
