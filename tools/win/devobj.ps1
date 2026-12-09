# devobj.ps1 — test whether NT device objects exist (CreateFile on \\.\GLOBALROOT\Device\<name>); read-only probe, opens with 0 access.
param([string[]]$Names = @('IPCC','RPEN','GLINK','PIL'))
Add-Type -Namespace W -Name K -MemberDefinition @'
[DllImport("kernel32.dll", SetLastError=true, CharSet=CharSet.Unicode)]
public static extern IntPtr CreateFileW(string n, uint a, uint s, IntPtr sa, uint c, uint f, IntPtr t);
[DllImport("kernel32.dll")] public static extern bool CloseHandle(IntPtr h);
'@
foreach ($n in $Names) {
  $h = [W.K]::CreateFileW("\\.\GLOBALROOT\Device\$n", 0, 7, [IntPtr]::Zero, 3, 0, [IntPtr]::Zero)
  $e = [Runtime.InteropServices.Marshal]::GetLastWin32Error()
  if ($h -ne [IntPtr]-1) { [void][W.K]::CloseHandle($h); "$n open OK" } else { "$n err=$e" }
}
