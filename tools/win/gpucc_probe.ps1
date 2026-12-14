[CmdletBinding()]
param(
    [string]$Driver = 'C:\drivers\garnet-gpuccprobe\gpuccprobe.sys',
    [string]$CertThumbprint,
    [switch]$StageI,
    [switch]$GmuClk,
    [switch]$StageJ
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
    public static string Read(string[] names) {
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
            int nv = names.Length;
            byte[] output = new byte[4 * (nv + 2)];
            int count;
            if (!DeviceIoControl(h, 0x22600C, null, 0, output, output.Length, out count, IntPtr.Zero)) throw new Win32Exception();
            if (count != output.Length) throw new InvalidOperationException("Short GPUCC read");
            var sb = new StringBuilder();
            for (int i = 0; i < nv; i++) sb.AppendFormat("{0}={1:x8} ", names[i], BitConverter.ToUInt32(output, i * 4));
            sb.AppendFormat("stop={0} reason={1}", BitConverter.ToUInt32(output, nv * 4), BitConverter.ToUInt32(output, nv * 4 + 4));
            return sb.ToString();
        }
    }
}
'@
if ($StageJ) {
    $names = @('cfg_ahb','cx_gdscr','cx_gmu','gpucc_ahb','tcm_ret','cm3_sysreset','cm3_fw_busy','cm3_fw_init_result','gfx_pwr_clk_status','rpmh_power_state','hfi_ctrl_status','general_9')
} elseif ($GmuClk) {
    $names = @('vote0','cmd0','cfg0','cbcr0','vote1','cfg1','upd_polls','cmd1','cbcr1','cbcr_1ms','rst_polls','cmd2','cfg2','vote3','cbcr3','flags')
} elseif ($StageI) {
    $names = @('cfg_ahb','cx_gdscr','cx_hw','cx_gmu','cxo','gpucc_ahb','hub_cx_int','hub_aon','gmu_cmd','gmu_cfg','hub_cmd','hub_cfg','hub_cx_int_div','hub_ahb_div','gcc_gpll0_vote','pll1_mode','pll1_l','ddrss_gpu_axi','memnoc_gfx','snoc_dvm_gfx','qmip_gpu_ahb')
} else {
    $names = @('cfg_ahb','cx_gdscr','cx_hw','cx_gmu','gpucc_ahb','hub_cx_int','memnoc_gfx','snoc_dvm_gfx','smmu_vote','smmu_idr0','smmu_idr1','smmu_idr2','smmu_idr7','smmu_scr0')
    foreach ($p in @(@('smr',24),@('s2cr',24),@('cbar',22),@('cba2r',22))) { for ($k = 0; $k -lt $p[1]; $k++) { $names += "$($p[0])$k" } }
}
$created = $false
try {
    & sc.exe create $name type= kernel start= demand binPath= $Driver
    if ($LASTEXITCODE -ne 0) { throw 'Service creation failed.' }
    $created = $true
    & sc.exe start $name
    if ($LASTEXITCODE -ne 0) { throw 'Service start failed.' }
    Write-Host "GPUCC: $([GarnetGpuccRead]::Read([string[]]$names))"
} finally {
    if ($created) {
        & sc.exe stop $name
        if ($LASTEXITCODE -ne 0) { Write-Warning 'Service stop failed; inspect manually.' }
        & sc.exe delete $name
        if ($LASTEXITCODE -ne 0) { Write-Warning 'Service deletion failed; inspect manually.' }
    }
}
