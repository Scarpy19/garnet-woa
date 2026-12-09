# Start a process on the interactive console session (e.g. pre-login winlogon desktop).
# Must run as SYSTEM (SeTcbPrivilege). Logs to C:\tools\console\start.log.
param($Exe='C:\Windows\System32\taskmgr.exe', $Desktop='winsta0\winlogon', $Session=1)
$log = 'C:\tools\console\start.log'
New-Item -ItemType Directory -Force -Path (Split-Path $log) | Out-Null
function L($m){ "$(Get-Date -Format s) $m" | Out-File -Append -Encoding ascii $log }

Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class GC1 {
  [StructLayout(LayoutKind.Sequential, CharSet=CharSet.Unicode)]
  public struct STARTUPINFO { public int cb; public string lpReserved; public string lpDesktop; public string lpTitle;
    public int dwX, dwY, dwXSize, dwYSize, dwXCountChars, dwYCountChars, dwFillAttribute, dwFlags;
    public short wShowWindow, cbReserved2; public IntPtr lpReserved2, hStdInput, hStdOutput, hStdError; }
  [StructLayout(LayoutKind.Sequential)]
  public struct PROCESS_INFORMATION { public IntPtr hProcess, hThread; public int dwProcessId, dwThreadId; }
  [StructLayout(LayoutKind.Sequential)]
  public struct LUID { public uint Low; public int High; }
  [StructLayout(LayoutKind.Sequential)]
  public struct TP { public int Count; public LUID Luid; public int Attr; }
  [DllImport("kernel32.dll")] public static extern IntPtr GetCurrentProcess();
  [DllImport("kernel32.dll")] public static extern bool CloseHandle(IntPtr h);
  [DllImport("advapi32.dll", SetLastError=true)] public static extern bool OpenProcessToken(IntPtr p, int acc, out IntPtr t);
  [DllImport("advapi32.dll", SetLastError=true)] public static extern bool DuplicateTokenEx(IntPtr t, int acc, IntPtr sa, int imp, int type, out IntPtr nt);
  [DllImport("advapi32.dll", SetLastError=true)] public static extern bool SetTokenInformation(IntPtr t, int cls, ref int v, int len);
  [DllImport("advapi32.dll", SetLastError=true, CharSet=CharSet.Unicode)] public static extern bool LookupPrivilegeValue(string s, string n, out LUID l);
  [DllImport("advapi32.dll", SetLastError=true)] public static extern bool AdjustTokenPrivileges(IntPtr t, bool dis, ref TP n, int len, IntPtr p, IntPtr r);
  [DllImport("userenv.dll", SetLastError=true)] public static extern bool CreateEnvironmentBlock(out IntPtr env, IntPtr t, bool inherit);
  [DllImport("advapi32.dll", SetLastError=true, CharSet=CharSet.Unicode)]
  public static extern bool CreateProcessAsUserW(IntPtr t, string app, string cmd, IntPtr pa, IntPtr ta, bool inh, int flags, IntPtr env, string cwd, ref STARTUPINFO si, out PROCESS_INFORMATION pi);

  static string E(string s){ return s + " err=" + Marshal.GetLastWin32Error(); }
  static void Priv(IntPtr t, string n){ TP tp = new TP(); tp.Count=1; tp.Attr=2; LookupPrivilegeValue(null, n, out tp.Luid); AdjustTokenPrivileges(t, false, ref tp, 0, IntPtr.Zero, IntPtr.Zero); }

  public static string Run(string exe, string desktop, int session) {
    IntPtr tok, dup, env = IntPtr.Zero;
    if (!OpenProcessToken(GetCurrentProcess(), 0xF01FF, out tok)) return E("OpenProcessToken FAIL");
    Priv(tok, "SeTcbPrivilege"); Priv(tok, "SeAssignPrimaryTokenPrivilege"); Priv(tok, "SeIncreaseQuotaPrivilege");
    if (!DuplicateTokenEx(tok, 0xF01FF, IntPtr.Zero, 2 /*SecurityImpersonation*/, 1 /*TokenPrimary*/, out dup)) return E("DuplicateTokenEx FAIL");
    int s = session;
    if (!SetTokenInformation(dup, 12 /*TokenSessionId*/, ref s, 4)) return E("SetTokenInformation FAIL");
    CreateEnvironmentBlock(out env, dup, false);
    STARTUPINFO si = new STARTUPINFO(); si.cb = Marshal.SizeOf(typeof(STARTUPINFO)); si.lpDesktop = desktop;
    si.dwFlags = 1; si.wShowWindow = 5; // STARTF_USESHOWWINDOW, SW_SHOW
    PROCESS_INFORMATION pi;
    int flags = 0x10 /*CREATE_NEW_CONSOLE*/ | 0x400 /*CREATE_UNICODE_ENVIRONMENT*/;
    bool ok = CreateProcessAsUserW(dup, exe, "\"" + exe + "\"", IntPtr.Zero, IntPtr.Zero, false, flags, env, null, ref si, out pi);
    string r = ok ? ("OK pid=" + pi.dwProcessId) : E("CreateProcessAsUserW FAIL");
    if (ok) { CloseHandle(pi.hProcess); CloseHandle(pi.hThread); }
    CloseHandle(dup); CloseHandle(tok);
    return r;
  }
}
'@

try {
  $who = [Security.Principal.WindowsIdentity]::GetCurrent().Name
  L "user=$who exe=$Exe desktop=$Desktop session=$Session"
  $r = [GC1]::Run($Exe, $Desktop, [int]$Session)
  L "result: $r"
} catch { L "EXC: $_" }
