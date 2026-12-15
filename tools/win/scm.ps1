[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)][ValidateSet('Install','Query','Zap','Remove')][string]$Action,
    [string]$Driver = 'C:\drivers\garnet-scm\scm.sys',
    [string]$Fn = '0x02000201',
    [string]$Meta = 'C:\drivers\garnet-scm\metadata.bin',
    [string]$Image = 'C:\drivers\garnet-scm\carveout.bin',
    [uint32]$SetupLen = 0x1000
)
# drivers/garnet-scm runner. Query = one INFO_IS_CALL_AVAIL for an allowlisted PAS ID.
# Zap = one PAS 13 init -> mem_setup -> carveout copy -> auth (driver allows one per load).
$ErrorActionPreference = 'Stop'
$name = 'GarnetScm'
if ($Action -eq 'Install') {
    if (Get-Service -Name $name -ErrorAction SilentlyContinue) { throw 'Service already exists; refusing to alter it.' }
    if (-not (Test-Path -LiteralPath $Driver)) { throw "Missing driver $Driver" }
    $cert = Get-ChildItem Cert:\LocalMachine\My | Where-Object Subject -eq 'CN=GARNET TEST SIGNING 2020' | Select-Object -First 1
    if (-not $cert) { throw 'Certificate CN=GARNET TEST SIGNING 2020 not found.' }
    $sig = Set-AuthenticodeSignature -FilePath $Driver -Certificate $cert -HashAlgorithm SHA256
    if ($sig.Status -ne 'Valid') { throw "Signing failed: $($sig.Status)" }
    & sc.exe create $name type= kernel start= demand binPath= $Driver
    if ($LASTEXITCODE -ne 0) { throw 'Service creation failed.' }
    & sc.exe start $name
    if ($LASTEXITCODE -ne 0) { throw 'Service start failed.' }
    return
}
if ($Action -eq 'Remove') {
    & sc.exe stop $name
    & sc.exe delete $name
    return
}
Add-Type -TypeDefinition @'
using System;
using System.ComponentModel;
using System.Runtime.InteropServices;
using Microsoft.Win32.SafeHandles;
public static class GarnetScmIo {
    [DllImport("kernel32.dll", SetLastError=true, CharSet=CharSet.Unicode)]
    static extern SafeFileHandle CreateFile(string n, uint a, uint s, IntPtr sa, uint c, uint f, IntPtr t);
    [DllImport("kernel32.dll", SetLastError=true)]
    static extern bool DeviceIoControl(SafeFileHandle h, uint code, byte[] inb, int inl, byte[] outb, int outl, out int ret, IntPtr ov);
    public static byte[] Call(uint code, byte[] inb, int outl) {
        using (var h = CreateFile(@"\\.\GarnetScm", 0xC0000000, 0, IntPtr.Zero, 3, 0, IntPtr.Zero)) {
            if (h.IsInvalid) throw new Win32Exception(Marshal.GetLastWin32Error());
            var o = new byte[outl]; int r;
            if (!DeviceIoControl(h, code, inb, inb.Length, o, o.Length, out r, IntPtr.Zero)) throw new Win32Exception(Marshal.GetLastWin32Error());
            return o;
        }
    }
}
'@
$code = [uint32]0x22E100  # CTL_CODE(FILE_DEVICE_UNKNOWN, 0x840, METHOD_BUFFERED, FILE_READ_DATA|FILE_WRITE_DATA)
if ($Action -eq 'Zap') {
    $m = [IO.File]::ReadAllBytes($Meta); $img = [IO.File]::ReadAllBytes($Image)
    if ($m.Length -gt 4096 -or $img.Length -ne 8192) { throw 'bad metadata/image size' }
    $in = New-Object byte[] (8 + 4096 + 8192)
    [BitConverter]::GetBytes([uint32]$m.Length).CopyTo($in, 0)
    [BitConverter]::GetBytes($SetupLen).CopyTo($in, 4)
    $m.CopyTo($in, 8); $img.CopyTo($in, 8 + 4096)
    $o = [GarnetScmIo]::Call([uint32]0x22E104, $in, 144)
    'zap reached={0} ok=0x{1:x} meta_pa=0x{2:x} mismatch={3} leaked_meta={4}' -f [BitConverter]::ToUInt32($o,0), [BitConverter]::ToUInt32($o,4), [BitConverter]::ToUInt64($o,8), [BitConverter]::ToUInt32($o,16), [BitConverter]::ToUInt32($o,20)
    foreach ($s in @(@('init',24),@('setup',64),@('auth',104))) {
        $b = $s[1]
        '{0} x0=0x{1:x} x1=0x{2:x} x2=0x{3:x} x3=0x{4:x} smcs={5}' -f $s[0], [BitConverter]::ToUInt64($o,$b), [BitConverter]::ToUInt64($o,$b+8), [BitConverter]::ToUInt64($o,$b+16), [BitConverter]::ToUInt64($o,$b+24), [BitConverter]::ToUInt32($o,$b+32)
    }
    return
}
$fnv = [Convert]::ToUInt32(($Fn -replace '^0x',''), 16)
$o = [GarnetScmIo]::Call($code, [BitConverter]::GetBytes($fnv), 48)
$r = 0..4 | ForEach-Object { [BitConverter]::ToUInt64($o, $_ * 8) }
'avail fn=0x{0:x8} x0=0x{1:x} x1=0x{2:x} x2=0x{3:x} x3=0x{4:x} x6=0x{5:x} smcs={6}' -f $fnv, $r[0], $r[1], $r[2], $r[3], $r[4], [BitConverter]::ToUInt32($o, 40)
