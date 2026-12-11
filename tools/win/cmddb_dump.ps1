[CmdletBinding()]
param(
    [string]$Driver = 'C:\drivers\cmddbprobe\cmddbprobe.sys',
    [string]$Out = 'C:\drivers\cmddbprobe\cmddb.bin',
    [string]$CertThumbprint
)
$ErrorActionPreference = 'Stop'
$name = 'GarnetCmddbProbe'
if (Get-Service -Name $name -ErrorAction SilentlyContinue) { throw 'Service already exists; refusing to alter it.' }
if (-not (Test-Path -LiteralPath $Driver)) { throw "Missing driver $Driver" }
if (-not $CertThumbprint) {
    $cert = Get-ChildItem Cert:\LocalMachine\My | Where-Object Subject -eq 'CN=GARNET TEST SIGNING 2020' | Select-Object -First 1
    if (-not $cert) { throw 'Cert CN=GARNET TEST SIGNING 2020 not found in LocalMachine\My.' }
    $CertThumbprint = $cert.Thumbprint
}
$sig = Set-AuthenticodeSignature -FilePath $Driver -Certificate (Get-Item "Cert:\LocalMachine\My\$CertThumbprint") -HashAlgorithm SHA256
if ($sig.Status -ne 'Valid') { throw "Signing failed: $($sig.Status)" }
Add-Type -TypeDefinition @'
using System;
using System.ComponentModel;
using System.Runtime.InteropServices;
using Microsoft.Win32.SafeHandles;
public static class GarnetCmddbRead {
    [StructLayout(LayoutKind.Sequential)] struct Luid { public uint low; public int high; }
    [StructLayout(LayoutKind.Sequential)] struct Priv { public uint count; public Luid id; public uint attrs; }
    [DllImport("kernel32.dll")] static extern IntPtr GetCurrentProcess();
    [DllImport("kernel32.dll", SetLastError=true)] static extern bool CloseHandle(IntPtr h);
    [DllImport("advapi32.dll", SetLastError=true)] static extern bool OpenProcessToken(IntPtr p, uint a, out IntPtr t);
    [DllImport("advapi32.dll", CharSet=CharSet.Unicode, SetLastError=true)] static extern bool LookupPrivilegeValue(string s, string n, out Luid l);
    [DllImport("advapi32.dll", SetLastError=true)] static extern bool AdjustTokenPrivileges(IntPtr t, bool d, ref Priv p, uint n, IntPtr prev, IntPtr ret);
    [DllImport("kernel32.dll", CharSet=CharSet.Unicode, SetLastError=true)]
    static extern SafeFileHandle CreateFile(string n, uint a, uint s, IntPtr sa, uint c, uint f, IntPtr t);
    [DllImport("kernel32.dll", SetLastError=true)]
    static extern bool DeviceIoControl(SafeFileHandle h, uint code, byte[] input, int il, byte[] output, int ol, out int returned, IntPtr ov);
    public static void Dump(string path) {
        IntPtr token;
        if (!OpenProcessToken(GetCurrentProcess(), 0x28, out token)) throw new Win32Exception();
        try {
            Luid id;
            if (!LookupPrivilegeValue(null, "SeDebugPrivilege", out id)) throw new Win32Exception();
            Priv p = new Priv { count=1, id=id, attrs=2 };
            if (!AdjustTokenPrivileges(token, false, ref p, 0, IntPtr.Zero, IntPtr.Zero) || Marshal.GetLastWin32Error()!=0) throw new Win32Exception();
        } finally { CloseHandle(token); }
        using (var h = CreateFile(@"\\.\GarnetCmddb", 0x80000000, 0, IntPtr.Zero, 3, 0, IntPtr.Zero)) {
            if (h.IsInvalid) throw new Win32Exception();
            byte[] output = new byte[0x20000];
            int count;
            if (!DeviceIoControl(h, 0x226010, null, 0, output, output.Length, out count, IntPtr.Zero)) throw new Win32Exception();
            if (count != output.Length) throw new InvalidOperationException("Short cmd-db read");
            using (var f = new System.IO.FileStream(path, System.IO.FileMode.CreateNew, System.IO.FileAccess.Write, System.IO.FileShare.None)) {
                f.Write(output, 0, count);
            }
        }
    }
}
'@
$created = $false
try {
    & sc.exe create $name type= kernel start= demand binPath= $Driver
    if ($LASTEXITCODE -ne 0) { throw 'Service creation failed.' }
    $created = $true
    & sc.exe start $name
    if ($LASTEXITCODE -ne 0) { throw 'Service start failed.' }
    [GarnetCmddbRead]::Dump($Out)
    Write-Host "CMDDUMP: $Out"
    Get-FileHash -LiteralPath $Out -Algorithm SHA256 | Format-List | Out-String | Write-Host
} finally {
    if ($created) {
        & sc.exe stop $name
        if ($LASTEXITCODE -ne 0) { Write-Warning 'Service stop failed; inspect manually.' }
        & sc.exe delete $name
        if ($LASTEXITCODE -ne 0) { Write-Warning 'Service deletion failed; inspect manually.' }
    }
}
