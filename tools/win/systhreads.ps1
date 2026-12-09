# Map busy System (PID 4) kernel threads to modules. Read-only. Run as SYSTEM (kernel addrs visible).
# Output: C:\tools\console\systhreads.txt
param($Out='C:\tools\console\systhreads.txt', [int]$GapMs=3000, [int]$Top=10)
New-Item -ItemType Directory -Force -Path (Split-Path $Out) | Out-Null
$sb = New-Object System.Text.StringBuilder
function W($m){ [void]$sb.AppendLine($m) }

Add-Type -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Text;
public static class ST {
  [DllImport("ntdll.dll")] static extern int NtQuerySystemInformation(int c, IntPtr b, int l, out int r);
  [DllImport("psapi.dll")] static extern bool EnumDeviceDrivers([Out] IntPtr[] a, int cb, out int need);
  [DllImport("psapi.dll", CharSet=CharSet.Unicode)] static extern int GetDeviceDriverBaseNameW(IntPtr b, StringBuilder s, int n);
  public static byte[] Q(int cls) { return Q(cls, 1 << 20); }
  public static byte[] Q(int cls, int len) {
    for (int i = 0; i < 10; i++) {
      IntPtr p = Marshal.AllocHGlobal(len); int r;
      int st = NtQuerySystemInformation(cls, p, len, out r);
      if (st == 0) { byte[] b = new byte[len]; Marshal.Copy(p, b, 0, len); Marshal.FreeHGlobal(p); return b; }
      Marshal.FreeHGlobal(p);
      if ((uint)st != 0xC0000004) throw new Exception("NtQSI " + cls + " st=0x" + st.ToString("X8"));
      len = Math.Max(len * 2, r + 65536);
    }
    throw new Exception("NtQSI too big");
  }
  public class Mod { public ulong Base; public uint Size; public string Name; }
  public static List<Mod> Modules() {
    byte[] b = Q(11); var l = new List<Mod>();
    int n = BitConverter.ToInt32(b, 0);
    for (int i = 0; i < n; i++) {
      int o = 8 + i * 296;
      var m = new Mod(); m.Base = BitConverter.ToUInt64(b, o + 16); m.Size = BitConverter.ToUInt32(b, o + 24);
      int fo = BitConverter.ToUInt16(b, o + 38);
      int e = o + 40; while (e < o + 296 && b[e] != 0) e++;
      m.Name = Encoding.ASCII.GetString(b, o + 40 + fo, Math.Max(0, e - (o + 40 + fo)));
      l.Add(m);
    }
    return l;
  }
  public static string Psapi() {
    IntPtr[] a = new IntPtr[1024]; int need;
    if (!EnumDeviceDrivers(a, a.Length * 8, out need)) return "EnumDeviceDrivers FAIL";
    int n = need / 8, nz = 0; var sb = new StringBuilder();
    for (int i = 0; i < n; i++) if (a[i] != IntPtr.Zero) nz++;
    sb.Append("psapi drivers=" + n + " nonzeroBases=" + nz);
    for (int i = 0; i < Math.Min(n, 3); i++) { var s = new StringBuilder(260); GetDeviceDriverBaseNameW(a[i], s, 260); sb.Append(" | " + s + "@0x" + a[i].ToInt64().ToString("X")); }
    return sb.ToString();
  }
  public class Thr { public ulong Tid; public long K, U; public ulong Start, W32; public int State, Wait, Prio; public uint Cs; }
  // cls 57 = SystemExtendedProcessInformation (thread entry 136 B), 5 = 80 B
  public static Dictionary<ulong, Thr> Threads(int cls, ulong pid) {
    byte[] b = Q(cls); var d = new Dictionary<ulong, Thr>(); int ts = cls == 57 ? 136 : 80; int o = 0;
    while (true) {
      uint next = BitConverter.ToUInt32(b, o); int nt = BitConverter.ToInt32(b, o + 4);
      ulong p = BitConverter.ToUInt64(b, o + 80);
      if (p == pid) {
        for (int i = 0; i < nt; i++) {
          int t = o + 256 + i * ts; var x = new Thr();
          x.K = BitConverter.ToInt64(b, t); x.U = BitConverter.ToInt64(b, t + 8);
          x.Start = BitConverter.ToUInt64(b, t + 32); x.Tid = BitConverter.ToUInt64(b, t + 48);
          x.Prio = BitConverter.ToInt32(b, t + 56); x.Cs = BitConverter.ToUInt32(b, t + 64);
          x.State = BitConverter.ToInt32(b, t + 68); x.Wait = BitConverter.ToInt32(b, t + 72);
          if (cls == 57) x.W32 = BitConverter.ToUInt64(b, t + 96);
          d[x.Tid] = x;
        }
        break;
      }
      if (next == 0) break; o += (int)next;
    }
    return d;
  }
  // cls 8: per-CPU Idle,Kernel,User,Dpc,Interrupt (LARGE_INTEGER) + InterruptCount ULONG; 48 B each
  public static long[][] Cpu() {
    int n = Environment.ProcessorCount; byte[] b = Q(8, 48 * n); var r = new long[n][];
    for (int i = 0; i < n; i++) { int o = i * 48; r[i] = new long[] { BitConverter.ToInt64(b,o), BitConverter.ToInt64(b,o+8), BitConverter.ToInt64(b,o+16), BitConverter.ToInt64(b,o+24), BitConverter.ToInt64(b,o+32), BitConverter.ToUInt32(b,o+40) }; }
    return r;
  }
}
'@

try {
  W "$(Get-Date -Format s) user=$([Security.Principal.WindowsIdentity]::GetCurrent().Name) cpus=$([Environment]::ProcessorCount)"
  W ([ST]::Psapi())
  $mods = [ST]::Modules() | Sort-Object Base
  W "modules=$($mods.Count) first=$($mods[0].Name)@0x$('{0:X}' -f $mods[0].Base)"
  function Map([UInt64]$a){
    if ($a -eq 0) { return '-' }
    foreach ($m in $mods) { if ($a -ge $m.Base -and $a -lt ($m.Base + [UInt64]$m.Size)) { return ('{0}+0x{1:X}' -f $m.Name, ($a - $m.Base)) } }
    return '?'
  }
  $cls = 57
  try { $a = [ST]::Threads(57, 4) } catch { W "cls57 fail: $_"; $cls = 5; $a = [ST]::Threads(5, 4) }
  $c0 = [ST]::Cpu(); $t0 = [Diagnostics.Stopwatch]::StartNew()
  Start-Sleep -Milliseconds $GapMs
  $b = [ST]::Threads($cls, 4); $c1 = [ST]::Cpu(); $el = $t0.Elapsed.TotalMilliseconds
  W "class=$cls systemThreads=$($b.Count) elapsedMs=$([int]$el)"
  $rows = foreach ($k in $b.Keys) {
    $x = $b[$k]; $k0 = if ($a.ContainsKey($k)) { $a[$k].K } else { 0 }
    $cs0 = if ($a.ContainsKey($k)) { $a[$k].Cs } else { 0 }
    [pscustomobject]@{ Tid=$k; DMs=[math]::Round(($x.K - $k0)/10000.0,1); DCs=($x.Cs - $cs0); Start=$x.Start; W32=$x.W32; St=$x.State; Wr=$x.Wait; Pr=$x.Prio; New=(-not $a.ContainsKey($k)) }
  }
  W "TOP $Top by KernelTime delta (ms over $([int]$el) ms); State 2=Running 5=Waiting 1=Ready; WaitReason"
  $rows | Sort-Object DMs -Descending | Select-Object -First $Top | ForEach-Object {
    W ('tid={0} dK={1}ms dCS={2} st={3} wr={4} pr={5} new={6} start=0x{7:X} {8} w32=0x{9:X} {10}' -f $_.Tid,$_.DMs,$_.DCs,$_.St,$_.Wr,$_.Pr,$_.New,$_.Start,(Map $_.Start),$_.W32,(Map $_.W32))
  }
  W "Sum dK all System threads ms: $([math]::Round(($rows | Measure-Object DMs -Sum).Sum,1))"
  W "Start-module histogram of threads with dK>=50ms:"
  $rows | Where-Object { $_.DMs -ge 50 } | Group-Object { (Map $_.Start) -replace '\+0x.*','' } | ForEach-Object { W ("  {0} n={1} ms={2}" -f $_.Name,$_.Count,[math]::Round(($_.Group | Measure-Object DMs -Sum).Sum,1)) }
  W "Per-CPU deltas ms: kernel(incl idle)/idle/dpc/intr intrCount"
  for ($i=0; $i -lt $c1.Length; $i++) {
    $d = 0..5 | ForEach-Object { $c1[$i][$_] - $c0[$i][$_] }
    W ('  cpu{0} k={1} idle={2} dpc={3} intr={4} ints={5}' -f $i,[math]::Round($d[1]/1e4),[math]::Round($d[0]/1e4),[math]::Round($d[3]/1e4),[math]::Round($d[4]/1e4),$d[5])
  }
  try {
    $g = Get-Counter '\Processor(*)\% Privileged Time','\Processor(*)\% DPC Time','\Processor(*)\% Interrupt Time','\Processor(*)\Interrupts/sec' -SampleInterval 1 -MaxSamples 1 -ErrorAction Stop
    $g.CounterSamples | ForEach-Object { W ('  {0} {1}' -f ($_.Path -replace '^.*\\processor','proc'), [math]::Round($_.CookedValue,1)) }
  } catch { W "Get-Counter fail: $_" }
  W "Modules (base size name):"
  foreach ($m in $mods) { W ('  0x{0:X} 0x{1:X} {2}' -f $m.Base,$m.Size,$m.Name) }
} catch { W "EXC: $_ $($_.ScriptStackTrace)" }
$sb.ToString() | Out-File -Encoding ascii $Out
