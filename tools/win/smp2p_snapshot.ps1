# Snapshot SMP2P items 0x268/0x269 via GarnetSmemProbe (qcGLINK GetEx). Elevated.
# File records: u32 item, i32 getex, u32 size, u32 copied, u32 reserved, data[copied].
param([Parameter(Mandatory=$true)][ValidatePattern('^[a-z0-9]+$')][string]$Label,
      [string]$Driver = 'C:\drivers\garnet-smemprobe\smemprobe.sys')
$ErrorActionPreference = 'Stop'
$name = 'GarnetSmemProbe'
if (Get-Service -Name $name -ErrorAction SilentlyContinue) { throw 'Service already exists; refusing.' }
if ((Get-AuthenticodeSignature $Driver).Status -ne 'Valid') { throw 'Driver signature not valid.' }
Add-Type -TypeDefinition @'
using System; using System.ComponentModel; using System.Runtime.InteropServices; using Microsoft.Win32.SafeHandles;
public static class Smp2p {
  [DllImport("kernel32.dll", CharSet=CharSet.Unicode, SetLastError=true)]
  static extern SafeFileHandle CreateFile(string n, uint a, uint s, IntPtr sa, uint c, uint f, IntPtr t);
  [DllImport("kernel32.dll", SetLastError=true)]
  static extern bool DeviceIoControl(SafeFileHandle h, uint code, byte[] i, int il, byte[] o, int ol, out int ret, IntPtr ov);
  public static byte[] Get(uint item) {
    using (var h = CreateFile(@"\\.\GarnetSmem", 0x80000000, 0, IntPtr.Zero, 3, 0, IntPtr.Zero)) {
      if (h.IsInvalid) throw new Win32Exception();
      var o = new byte[16 + 4096]; int n;
      if (!DeviceIoControl(h, 0x226004, BitConverter.GetBytes(item), 4, o, o.Length, out n, IntPtr.Zero)) throw new Win32Exception();
      var r = new byte[4 + n]; BitConverter.GetBytes(item).CopyTo(r, 0); Array.Copy(o, 0, r, 4, n); return r;
    }
  }
}
'@
[System.Diagnostics.Process]::EnterDebugMode()
$path = "C:\drivers\smp2p-$Label-$((Get-Date).ToString('yyyyMMdd-HHmmss')).bin"
$created = $false
try {
    & sc.exe create $name type= kernel start= demand binPath= $Driver
    if ($LASTEXITCODE -ne 0) { throw 'Service creation failed.' }
    $created = $true
    & sc.exe start $name
    if ($LASTEXITCODE -ne 0) { throw 'Service start failed.' }
    $f = [IO.File]::Open($path, 'CreateNew')
    try {
        foreach ($item in 0x268, 0x269) {
            $r = [Smp2p]::Get($item)
            $f.Write($r, 0, $r.Length); $f.Flush($true)
            "item 0x{0:x}: {1}" -f $item, ([BitConverter]::ToString($r) -replace '-')
        }
    } finally { $f.Close() }
    "FILE: $path"
} finally {
    if ($created) { & sc.exe stop $name; & sc.exe delete $name }
}
