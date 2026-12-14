[CmdletBinding()]
param(
    [string]$Driver = 'C:\drivers\garnet-gpuccprobe\gpuccprobe.sys',
    [string]$CertThumbprint
)
$ErrorActionPreference = 'Stop'
$name = 'GarnetGpuccProbe'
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
using System.Text;
using Microsoft.Win32.SafeHandles;
public static class GarnetGpuccRead {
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
    public static string Read() {
        IntPtr token;
        if (!OpenProcessToken(GetCurrentProcess(), 0x28, out token)) throw new Win32Exception();
        try {
            Luid id;
            if (!LookupPrivilegeValue(null, "SeDebugPrivilege", out id)) throw new Win32Exception();
            Priv p = new Priv { count=1, id=id, attrs=2 };
            if (!AdjustTokenPrivileges(token, false, ref p, 0, IntPtr.Zero, IntPtr.Zero) || Marshal.GetLastWin32Error()!=0) throw new Win32Exception();
        } finally { CloseHandle(token); }
        using (var h = CreateFile(@"\\.\GarnetGpucc", 0x80000000, 0, IntPtr.Zero, 3, 0, IntPtr.Zero)) {
            if (h.IsInvalid) throw new Win32Exception();
            byte[] output = new byte[432];
            int count;
            if (!DeviceIoControl(h, 0x22600C, null, 0, output, output.Length, out count, IntPtr.Zero)) throw new Win32Exception();
            if (count != 432) throw new InvalidOperationException("Short GPUCC read");
            string[] n = { "cfg_ahb", "cx_gdscr", "cx_hw", "cx_gmu", "gpucc_ahb", "hub_cx_int", "memnoc_gfx", "snoc_dvm_gfx", "smmu_vote", "smmu_idr0", "smmu_idr1", "smmu_idr2", "smmu_idr7", "smmu_scr0" };
            var names = new System.Collections.Generic.List<string>(n);
            for (int k = 0; k < 24; k++) names.Add("smr" + k);
            for (int k = 0; k < 24; k++) names.Add("s2cr" + k);
            for (int k = 0; k < 22; k++) names.Add("cbar" + k);
            for (int k = 0; k < 22; k++) names.Add("cba2r" + k);
            var sb = new StringBuilder();
            for (int i = 0; i < 106; i++) sb.AppendFormat("{0}={1:x8} ", names[i], BitConverter.ToUInt32(output, i * 4));
            sb.AppendFormat("stop={0} reason={1}", BitConverter.ToUInt32(output, 424), BitConverter.ToUInt32(output, 428));
            return sb.ToString();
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
    Write-Host "GPUCC: $([GarnetGpuccRead]::Read())"
} finally {
    if ($created) {
        & sc.exe stop $name
        if ($LASTEXITCODE -ne 0) { Write-Warning 'Service stop failed; inspect manually.' }
        & sc.exe delete $name
        if ($LASTEXITCODE -ne 0) { Write-Warning 'Service deletion failed; inspect manually.' }
    }
}
