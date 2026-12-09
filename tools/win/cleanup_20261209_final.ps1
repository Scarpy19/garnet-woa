param([switch]$Apply)
# Final cleanup pass (2026-12-09): obsolete C:\drivers items, duplicate MAC file, unused PIL/TFTP packages.
$ErrorActionPreference = 'Continue'
$bk = 'C:\garnet\cleanup-backup'
$del = @(
  'g61-uart','g71-stage','stage1','minipep-024-diag','minipep-025-diag','qcwlan7180-garnet',
  'al2.ps1','c.ps1','d.ps1','p.ps1','r.ps1','u.ps1','t.bin','catalog.cat','macaddress.txt.off',
  'smem-20261128-040352.bin','smem_dump.ps1.disabled','smp2p_snapshot.ps1',
  'smp2p-post-20261128-040809.bin','smp2p-post-20261128-041208.bin',
  'smp2p-pre-20261128-040741.bin','smp2p-pre-20261128-041153.bin',
  'start_wifi_after_wpss.ps1','start_wpss_deferred.ps1','start_wpss_deferred_g73.ps1',
  'qcsubsys7280_autologger.ps1','qrtr_lookup.ps1','install_qcwlan7180.ps1',
  'ft3683touch-backup-G48-1.0.16.0.sys'
) | ForEach-Object { Join-Path 'C:\drivers' $_ }
$del += 'C:\Windows\System32\drivers\macaddress.txt'

foreach ($p in $del) {
  if (Test-Path -LiteralPath $p) {
    if ($Apply) { Remove-Item -LiteralPath $p -Recurse -Force; "DELETED $p" } else { "WOULD DELETE $p" }
  }
}

foreach ($svc in 'qcPILC','QcTftpKmdf') {
  if (Get-Service $svc -ErrorAction SilentlyContinue) {
    if ($Apply) { sc.exe delete $svc | Out-Null; "SERVICE DELETED $svc" } else { "WOULD DELETE SERVICE $svc" }
  }
}
foreach ($inf in 'oem36.inf','oem39.inf') {
  if ($Apply) {
    $d = Join-Path $bk "drivers\$inf"
    New-Item -ItemType Directory -Force $d | Out-Null
    pnputil.exe /export-driver $inf $d | Out-Null
    pnputil.exe /delete-driver $inf /uninstall /force | Select-Object -Last 1
  } else { "WOULD EXPORT+DELETE $inf" }
}
