# Estimate real clock of each core: a chain of dependent 1-cycle integer ops
# runs at ~1 op/cycle on A55 and A78, so ops/s ~= Hz. Read-only, ~20 s.
# Usage: powershell -ExecutionPolicy Bypass -File .\cpu_freq_bench.ps1
Add-Type -TypeDefinition @'
using System;
using System.Diagnostics;
using System.Runtime.InteropServices;
public static class GarnetBench {
  [DllImport("kernel32.dll")] static extern IntPtr GetCurrentThread();
  [DllImport("kernel32.dll")] static extern UIntPtr SetThreadAffinityMask(IntPtr h, UIntPtr m);
  static ulong Chain(long n, ulong x, ulong y, ulong z) {
    for (long i = 0; i < n; i++) {
      // 16 dependent ops per iteration (add/xor, latency 1 each)
      x += y; x ^= z; x += y; x ^= z; x += y; x ^= z; x += y; x ^= z;
      x += y; x ^= z; x += y; x ^= z; x += y; x ^= z; x += y; x ^= z;
    }
    return x;
  }
  public static string Run(int cpu, int ms) {
    SetThreadAffinityMask(GetCurrentThread(), (UIntPtr)(1UL << cpu));
    ulong y = (ulong)Environment.TickCount | 1, z = y * 3, sink = 0;
    sink += Chain(2000000, 1, y, z);               // warm-up, JIT, wake core
    long n = 1000000; double sec = 0;
    while (true) {
      var sw = Stopwatch.StartNew(); sink += Chain(n, sink, y, z); sw.Stop();
      sec = sw.Elapsed.TotalSeconds;
      if (sec * 1000 >= ms) break;
      n *= 2;
    }
    double mhz = (n * 16.0) / sec / 1e6;
    return String.Format("CPU{0}: ~{1:F0} MHz (ops={2}, {3:F2}s) [{4}]", cpu, mhz, n * 16, sec, sink & 1);
  }
}
'@
$p = [Diagnostics.Process]::GetCurrentProcess(); $p.PriorityClass = 'High'
Write-Host "Estimated clock per core (dependent-op chain; +-10%):"
for ($c = 0; $c -lt [Environment]::ProcessorCount; $c++) { Write-Host ([GarnetBench]::Run($c, 1500)) }
$p.PriorityClass = 'Normal'
