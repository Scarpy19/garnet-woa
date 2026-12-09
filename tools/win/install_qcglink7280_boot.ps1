# Boot-time qcGLINK 7280 test (Wi-Fi gate; docs drivers/qcglink7280-garnet/README.md).
# Install: G7 signed file at qcGLINK ImagePath (G8 loaded image renamed aside), boot autologger
# for G7 WPP/ETW, and a startup rescue task: if ACPI\QCOM0684 is ABSENT (user booted G48, whose
# DSDT has no GLNK), restore G8 automatically and remove the task.
# Usage (elevated): install_qcglink7280_boot.ps1 [-Rollback]
param([switch]$Rollback)
$ErrorActionPreference = 'Stop'
$stage = 'C:\drivers\qcglink7280'
$ip = (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Services\qcGLINK').ImagePath
$dst = Join-Path $env:SystemRoot ($ip -replace '^\\SystemRoot\\', '')
$bak = "$stage\qcglink8280.orig.sys"
$g8 = '6A52408F765D3C261353AB15430F8A7298A5D1D50D0D9ADE24A4B26F65FE5CB0'
$dir = Split-Path $dst
takeown /f $dir | Out-Null; icacls $dir /grant Administrators:F | Out-Null
if ((Get-FileHash $bak).Hash -ne $g8) { throw "backup hash mismatch" }

function Restore-G8 {
  $ts = Get-Date -Format yyyyMMddHHmmss
  try { Copy-Item $bak $dst -Force }
  catch { Move-Item $dst "$dst.g7old$ts" -Force; Copy-Item $bak $dst -Force }
  Write-VolumeCache C
  logman delete autosession\glink7280 2>$null | Out-Null
  Unregister-ScheduledTask -TaskName GarnetGlink7280Rescue -Confirm:$false -EA 0
  "restored " + (Get-FileHash $dst).Hash.Substring(0,16)
}
if ($Rollback) { Restore-G8; return }

# rescue script (runs as SYSTEM at startup)
@"
`$log = '$stage\rescue.log'
if (-not (Get-PnpDevice -InstanceId 'ACPI\QCOM0684\0' -PresentOnly -EA 0)) {
  "`$(Get-Date) QCOM0684 absent -> restoring G8" | Out-File -Append `$log
  & powershell -NoProfile -ExecutionPolicy Bypass -File '$stage\install_qcglink7280_boot.ps1' -Rollback *>> `$log
} else { "`$(Get-Date) QCOM0684 present, nothing done" | Out-File -Append `$log }
"@ | Set-Content "$stage\rescue.ps1"
$act = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument "-NoProfile -ExecutionPolicy Bypass -File $stage\rescue.ps1"
Register-ScheduledTask -TaskName GarnetGlink7280Rescue -Action $act -Trigger (New-ScheduledTaskTrigger -AtStartup) `
  -Principal (New-ScheduledTaskPrincipal -UserId SYSTEM -RunLevel Highest) -Force | Out-Null

# boot autologger
logman delete autosession\glink7280 2>$null | Out-Null
logman create trace autosession\glink7280 -o "$stage\boot_glink7280.etl" -nb 16 64 -bs 64 `
  -p '{C37A7356-C3D3-45A7-B991-01C0403E5918}' 0xffffffff 0xff | Out-Null
foreach ($g in '{E98045AD-4058-444C-A751-97157605BBF8}','{A77E292C-44CF-4821-907A-93AC09231A2D}','{57E95397-C84E-4F53-9473-56207AAA5938}') {
  logman update trace autosession\glink7280 -p $g 0xffffffff 0xff | Out-Null }

# G7 onto disk
$cert = Get-ChildItem Cert:\LocalMachine\My -CodeSigningCert | ? Subject -eq 'CN=GARNET TEST SIGNING 2020' | sort NotAfter -Desc | select -First 1
if ((Get-AuthenticodeSignature "$stage\qcglink7280.sys").Status -ne 'Valid') {
  Set-AuthenticodeSignature "$stage\qcglink7280.sys" $cert -HashAlgorithm SHA256 | Out-Null }
$ts = Get-Date -Format yyyyMMddHHmmss
Move-Item $dst "$dst.g8old$ts" -Force
try { Copy-Item "$stage\qcglink7280.sys" $dst -Force }
catch { Move-Item "$dst.g8old$ts" $dst -Force; throw "copy failed, G8 back: $_" }
Write-VolumeCache C
"disk now " + (Get-FileHash $dst).Hash.Substring(0,16) + " sig " + (Get-AuthenticodeSignature $dst).Status
"task " + (Get-ScheduledTask GarnetGlink7280Rescue).State
logman query autosession\glink7280 | Select-String 'Output|Status|Provider' | Out-String
