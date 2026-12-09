# Read-only QRTR cache lookup via qcipcrouter7280 (\\.\IPC, IOCTL 0x00122008).
# ABI: drivers/qcipcrouter7280-garnet/OBSERVER.md. No send/bind/register.
# Usage (elevated): qrtr_lookup.ps1 [-Service 0x45] [-Version 1] [-Scan]   (-Scan = ids 1..255 v1)
param([int]$Service = 0x45, [int]$Version = 1, [switch]$Scan)
Add-Type -TypeDefinition @'
using System; using System.Runtime.InteropServices; using Microsoft.Win32.SafeHandles;
public static class Qr {
  [DllImport("kernel32.dll", SetLastError=true, CharSet=CharSet.Unicode)]
  public static extern SafeFileHandle CreateFile(string n, uint a, uint s, IntPtr sa, uint c, uint f, IntPtr t);
  [DllImport("kernel32.dll", SetLastError=true)]
  public static extern bool DeviceIoControl(SafeFileHandle h, uint code, byte[] i, int il, byte[] o, int ol, out int ret, IntPtr ov);
}
'@
$h = [Qr]::CreateFile('\\.\IPC', [uint32]3221225472, 3, [IntPtr]::Zero, 3, 0, [IntPtr]::Zero)
if ($h.IsInvalid) { throw "open \\.\IPC failed, Win32 " + [Runtime.InteropServices.Marshal]::GetLastWin32Error() }
function Find([int]$svc, [int]$ver) {
  $cap = 64
  $in = New-Object byte[] 16
  [BitConverter]::GetBytes([uint32]$svc).CopyTo($in, 0)
  [BitConverter]::GetBytes([uint32]($ver -band 0xff)).CopyTo($in, 4)
  [BitConverter]::GetBytes([uint32]0).CopyTo($in, 8)
  [BitConverter]::GetBytes([uint32]$cap).CopyTo($in, 12)
  $out = New-Object byte[] (8 + 16 * $cap); $ret = 0
  if (-not [Qr]::DeviceIoControl($h, 0x00122008, $in, 16, $out, $out.Length, [ref]$ret, [IntPtr]::Zero)) {
    $e = [Runtime.InteropServices.Marshal]::GetLastWin32Error()
    if ($e -eq 1168) { return } ; "svc 0x{0:x} v{1}: IOCTL error {2}" -f $svc, $ver, $e; return }
  $total = [BitConverter]::ToUInt32($out, 0); $n = [BitConverter]::ToUInt32($out, 4)
  if ($ret -lt 8 -or $n -gt $cap -or $ret -lt 8 + 16 * $n) { "svc 0x{0:x}: inconsistent output ret={1} n={2}" -f $svc, $ret, $n; return }
  for ($k = 0; $k -lt $n; $k++) { $o = 8 + 16 * $k
    $s = [BitConverter]::ToUInt32($out, $o); $iv = [BitConverter]::ToUInt32($out, $o + 4)
    "svc 0x{0:x} ver {1} inst {2} (raw 0x{3:x}) node {4} port {5}" -f $s, ($iv -band 0xff), ($iv -shr 8), $iv, [BitConverter]::ToUInt32($out, $o + 8), [BitConverter]::ToUInt32($out, $o + 12) }
  if ($total -gt $n) { "svc 0x{0:x}: truncated {1}/{2}" -f $svc, $n, $total }
}
if ($Scan) { 1..255 | % { Find $_ 1 } } else { Find $Service $Version }
"done"
$h.Close()
