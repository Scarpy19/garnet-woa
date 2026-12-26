# Prints one UEFI variable as 32-bit hex words. Read only. Needs an administrator.
#   uefi_var.ps1 [-Name BootOrder] [-Guid '{8be4df61-93ca-11d2-aa0d-00e098032b8c}']
param([string]$Name = 'BootOrder', [string]$Guid = '{8be4df61-93ca-11d2-aa0d-00e098032b8c}')
$ErrorActionPreference = 'Stop'
Add-Type -TypeDefinition @'
using System;
using System.ComponentModel;
using System.Runtime.InteropServices;
public static class UefiVar {
  [StructLayout(LayoutKind.Sequential, Pack = 4)] struct Priv { public int Count; public long Luid; public int Attr; }
  [DllImport("advapi32.dll", SetLastError = true)] static extern bool OpenProcessToken(IntPtr p, int access, out IntPtr t);
  [DllImport("advapi32.dll", SetLastError = true, CharSet = CharSet.Unicode)] static extern bool LookupPrivilegeValueW(string s, string n, out long luid);
  [DllImport("advapi32.dll", SetLastError = true)] static extern bool AdjustTokenPrivileges(IntPtr t, bool off, ref Priv p, int len, IntPtr a, IntPtr b);
  [DllImport("kernel32.dll")] static extern IntPtr GetCurrentProcess();
  [DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Unicode)] static extern int GetFirmwareEnvironmentVariableW(string n, string g, byte[] b, int size);
  public static byte[] Read(string name, string guid) {
    IntPtr t; Priv p = new Priv(); p.Count = 1; p.Attr = 2;
    if (!OpenProcessToken(GetCurrentProcess(), 0x28, out t) || !LookupPrivilegeValueW(null, "SeSystemEnvironmentPrivilege", out p.Luid)) throw new Win32Exception();
    AdjustTokenPrivileges(t, false, ref p, 0, IntPtr.Zero, IntPtr.Zero);
    if (Marshal.GetLastWin32Error() != 0) throw new Win32Exception(Marshal.GetLastWin32Error());
    byte[] b = new byte[4096];
    int n = GetFirmwareEnvironmentVariableW(name, guid, b, b.Length);
    if (n == 0) throw new Win32Exception(Marshal.GetLastWin32Error());
    Array.Resize(ref b, n);
    return b;
  }
}
'@
$b = [UefiVar]::Read($Name, $Guid)
"bytes $($b.Length)"
for ($i = 0; $i -lt $b.Length; $i += 4) {
  $w = 0L
  for ($k = [Math]::Min(3, $b.Length - $i - 1); $k -ge 0; $k--) { $w = $w * 256 + $b[$i + $k] }
  '{0:x3} {1:x8}' -f $i, $w
}
