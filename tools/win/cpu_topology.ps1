# Prints CPU topology as Windows sees it (efficiency class, cluster/module, caches).
# Paste into a PowerShell window (paste is not blocked by execution policy).
Add-Type @"
using System; using System.Runtime.InteropServices;
public static class Topo {
 [DllImport("kernel32.dll")] static extern bool GetLogicalProcessorInformationEx(int r, IntPtr b, ref int l);
 public static void Run() {
  int len = 0; GetLogicalProcessorInformationEx(0xffff, IntPtr.Zero, ref len);
  IntPtr b = Marshal.AllocHGlobal(len); GetLogicalProcessorInformationEx(0xffff, b, ref len);
  string[] n = {"Core","NUMA","Cache","Package","Group","Die","NumaEx","Module"};
  for (int off = 0; off < len; ) {
   IntPtr p = new IntPtr(b.ToInt64() + off);
   int rel = Marshal.ReadInt32(p), size = Marshal.ReadInt32(p, 4);
   string name = rel < n.Length ? n[rel] : rel.ToString();
   if (rel == 0 || rel == 3 || rel == 5 || rel == 7)
    Console.WriteLine("{0,-8} mask=0x{1:X2} EfficiencyClass={2}", name, Marshal.ReadInt64(p, 32), Marshal.ReadByte(p, 9));
   else if (rel == 2)
    Console.WriteLine("{0,-8} L{1} size={2}KB type={3} mask=0x{4:X2}", name, Marshal.ReadByte(p, 8), Marshal.ReadInt32(p, 12) / 1024, Marshal.ReadInt32(p, 16), Marshal.ReadInt64(p, 40));
   off += size;
  }
 }
}
"@
[Topo]::Run()
