[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)][ValidateSet('Install','Status','Boot','Halt','Remove','Dump','Hfi','Peek','Oob','GpuWr','GpuRw','Mem','MemBlk','GpuCtx','Sqe')][string]$Action,
    [string]$Driver = 'C:\drivers\garnet-gmuboot\gmuboot.sys',
    [string]$CertThumbprint,
    [string]$Msg,
    [string]$Map,
    [string]$Off,
    [string]$Set,
    [string]$Check,
    [string]$Val,
    [string]$Ops,
    [string]$File,
    [string]$Iova,
    [uint32]$Len,
    [string]$Out
)
$ErrorActionPreference = 'Stop'
function U32([string]$v){ if(-not $v){return [uint32]0}; if($v -match '^0x'){ return [Convert]::ToUInt32($v.Substring(2),16) }; return [Convert]::ToUInt32($v,10) }
$name = 'GarnetGmuBoot'
if ($Action -eq 'Install') {
    if (Get-Service -Name $name -ErrorAction SilentlyContinue) { throw 'Service already exists; refusing to alter it.' }
    if (-not (Test-Path -LiteralPath $Driver)) { throw "Missing driver $Driver" }
    if (-not $CertThumbprint) {
        $cert = Get-ChildItem Cert:\LocalMachine\My | Where-Object Subject -eq 'CN=GARNET TEST SIGNING 2020' | Select-Object -First 1
        if (-not $cert) { throw 'Certificate CN=GARNET TEST SIGNING 2020 not found.' }
        $CertThumbprint = $cert.Thumbprint
    }
    $sig = Set-AuthenticodeSignature -FilePath $Driver -Certificate (Get-Item "Cert:\LocalMachine\My\$CertThumbprint") -HashAlgorithm SHA256
    if ($sig.Status -ne 'Valid') { throw "Signing failed: $($sig.Status)" }
    & sc.exe create $name type= kernel start= demand binPath= $Driver
    if ($LASTEXITCODE -ne 0) { throw 'Service creation failed.' }
    & sc.exe start $name
    if ($LASTEXITCODE -ne 0) { throw 'Service start failed.' }
    return
}
Add-Type -TypeDefinition @'
using System;
using System.ComponentModel;
using System.Runtime.InteropServices;
using Microsoft.Win32.SafeHandles;
public static class GarnetGmuBootRun {
 [StructLayout(LayoutKind.Sequential)] struct Luid { public uint low; public int high; }
 [StructLayout(LayoutKind.Sequential)] struct Priv { public uint count; public Luid id; public uint attrs; }
 [DllImport("kernel32.dll")] static extern IntPtr GetCurrentProcess();
 [DllImport("kernel32.dll",SetLastError=true)] static extern bool CloseHandle(IntPtr h);
 [DllImport("advapi32.dll",SetLastError=true)] static extern bool OpenProcessToken(IntPtr p,uint a,out IntPtr t);
 [DllImport("advapi32.dll",CharSet=CharSet.Unicode,SetLastError=true)] static extern bool LookupPrivilegeValue(string s,string n,out Luid l);
 [DllImport("advapi32.dll",SetLastError=true)] static extern bool AdjustTokenPrivileges(IntPtr t,bool d,ref Priv p,uint n,IntPtr prev,IntPtr ret);
 [DllImport("kernel32.dll",CharSet=CharSet.Unicode,SetLastError=true)] static extern SafeFileHandle CreateFile(string n,uint a,uint s,IntPtr sa,uint c,uint f,IntPtr t);
 [DllImport("kernel32.dll",SetLastError=true)] static extern bool DeviceIoControl(SafeFileHandle h,uint code,byte[] input,int il,byte[] output,int ol,out int returned,IntPtr ov);
 static void Priv0() {
  IntPtr token; if(!OpenProcessToken(GetCurrentProcess(),0x28,out token)) throw new Win32Exception();
  try { Luid id; if(!LookupPrivilegeValue(null,"SeDebugPrivilege",out id)) throw new Win32Exception(); Priv p=new Priv{count=1,id=id,attrs=2}; if(!AdjustTokenPrivileges(token,false,ref p,0,IntPtr.Zero,IntPtr.Zero)||Marshal.GetLastWin32Error()!=0) throw new Win32Exception(); } finally { CloseHandle(token); }
 }
 public static string Hfi(uint[] msg) {
  Priv0();
  using(SafeFileHandle h=CreateFile(@"\\.\GarnetGmuBoot",0xC0000000,0,IntPtr.Zero,3,0,IntPtr.Zero)) {
   if(h.IsInvalid) throw new Win32Exception();
   byte[] inb=new byte[msg.Length*4]; Buffer.BlockCopy(msg,0,inb,0,inb.Length);
   byte[] b=new byte[4*(11+64)]; int n;
   if(!DeviceIoControl(h,0x0022E090,inb,inb.Length,b,b.Length,out n,IntPtr.Zero)) throw new Win32Exception();
   string[] nm={"status","info","waited_ms","cmd_rd","cmd_wr","msg_rd","msg_wr","ndw","initResult","aoStatus","cbFSR"};
   var x=new System.Text.StringBuilder(); for(int i=0;i<11;i++) x.AppendFormat("{0}=0x{1:x8} ",nm[i],BitConverter.ToUInt32(b,i*4));
   int nd=(int)BitConverter.ToUInt32(b,28); x.Append("msg=");
   for(int i=0;i<nd && i<64;i++) x.AppendFormat("{0:x8} ",BitConverter.ToUInt32(b,44+i*4));
   return x.ToString();
  }
 }
 public static string Peek(uint map, uint off) {
  Priv0();
  using(SafeFileHandle h=CreateFile(@"\\.\GarnetGmuBoot",0x80000000,0,IntPtr.Zero,3,0,IntPtr.Zero)) {
   if(h.IsInvalid) throw new Win32Exception();
   byte[] inb=new byte[8]; Buffer.BlockCopy(new uint[]{map,off},0,inb,0,8); byte[] b=new byte[4]; int n;
   if(!DeviceIoControl(h,0x00226094,inb,8,b,4,out n,IntPtr.Zero)) throw new Win32Exception();
   return string.Format("peek map={0} off=0x{1:x} val=0x{2:x8}",map,off,BitConverter.ToUInt32(b,0));
  }
 }
 public static string GpuWr(uint map, uint off, uint val) {
  Priv0();
  using(SafeFileHandle h=CreateFile(@"\\.\GarnetGmuBoot",0xC0000000,0,IntPtr.Zero,3,0,IntPtr.Zero)) {
   if(h.IsInvalid) throw new Win32Exception();
   byte[] inb=new byte[12]; Buffer.BlockCopy(new uint[]{map,off,val},0,inb,0,12); byte[] b=new byte[12]; int n;
   if(!DeviceIoControl(h,0x0022E09C,inb,12,b,12,out n,IntPtr.Zero)) throw new Win32Exception();
   return string.Format("gpuwr map={0} off=0x{1:x} val=0x{2:x8} before=0x{3:x8} after=0x{4:x8} rbbmStatus=0x{5:x8}",map,off,val,BitConverter.ToUInt32(b,0),BitConverter.ToUInt32(b,4),BitConverter.ToUInt32(b,8));
  }
 }
 public static uint[] Io(uint code, uint[] inw, int outw) {
  Priv0();
  using(SafeFileHandle h=CreateFile(@"\\.\GarnetGmuBoot",0xC0000000,0,IntPtr.Zero,3,0,IntPtr.Zero)) {
   if(h.IsInvalid) throw new Win32Exception();
   byte[] inb=new byte[inw.Length*4]; Buffer.BlockCopy(inw,0,inb,0,inb.Length); byte[] b=new byte[outw*4]; int n;
   if(!DeviceIoControl(h,code,inb.Length>0?inb:null,inb.Length,b,b.Length,out n,IntPtr.Zero)) throw new Win32Exception();
   uint[] o=new uint[outw]; Buffer.BlockCopy(b,0,o,0,b.Length); return o;
  }
 }
 public static byte[] MemBlk(uint iova, byte[] data, bool write) {
  if(data.Length==0 || (data.Length&3)!=0 || (iova&3)!=0) throw new ArgumentException("Length and IOVA must be nonzero/aligned.");
  ulong end=(ulong)iova+(uint)data.Length;
  if(!((iova>=0x01000000 && end<=0x01009000) || (iova>=0x01010000 && end<=0x01011000) || (iova>=0x01020000 && end<=0x01028000) || (iova>=0x01200000 && end<=0x01400000))) throw new ArgumentException("Range crosses or exceeds mapped region.");
  Priv0();
  using(SafeFileHandle h=CreateFile(@"\\.\GarnetGmuBoot",0xC0000000,0,IntPtr.Zero,3,0,IntPtr.Zero)) {
   if(h.IsInvalid) throw new Win32Exception();
   for(int off=0;off<data.Length;) {
    int len=Math.Min(60*1024,data.Length-off), n;
    byte[] input=new byte[12+(write?len:0)], output=new byte[write?4:len];
    Buffer.BlockCopy(new uint[]{write?1u:0u,iova+(uint)off,(uint)len},0,input,0,12);
    if(write) Buffer.BlockCopy(data,off,input,12,len);
    if(!DeviceIoControl(h,0x0022E0B0,input,input.Length,output,output.Length,out n,IntPtr.Zero)) throw new Win32Exception();
    if(n!=output.Length) throw new InvalidOperationException("Short reply.");
    if(write) {
     uint sum=0; for(int j=0;j<len;j+=4) sum=unchecked(sum+BitConverter.ToUInt32(data,off+j));
     uint remote=BitConverter.ToUInt32(output,0);
     Console.WriteLine("iova=0x{0:x8} len={1} sum=0x{2:x8} local=0x{3:x8}",iova+(uint)off,len,remote,sum);
     if(remote!=sum) throw new InvalidOperationException("Sum mismatch.");
    } else Buffer.BlockCopy(output,0,data,off,len);
    off+=len;
   }
  }
  return data;
 }
 public static string Oob(uint set, uint check) {
  Priv0();
  using(SafeFileHandle h=CreateFile(@"\\.\GarnetGmuBoot",0xC0000000,0,IntPtr.Zero,3,0,IntPtr.Zero)) {
   if(h.IsInvalid) throw new Win32Exception();
   byte[] inb=new byte[8]; Buffer.BlockCopy(new uint[]{set,check},0,inb,0,8); byte[] b=new byte[36]; int n;
   if(!DeviceIoControl(h,0x0022E098,inb,8,b,36,out n,IntPtr.Zero)) throw new Win32Exception();
   string[] nm={"status","waited_ms","info_before","info_after","gfxPwrClk","gxGdscr","cxGdscr","cbFSR","initResult"};
   var x=new System.Text.StringBuilder(); for(int i=0;i<9;i++) x.AppendFormat("{0}=0x{1:x8} ",nm[i],BitConverter.ToUInt32(b,i*4));
   return x.ToString();
  }
 }
 public static byte[] Dump() {
  IntPtr token; if(!OpenProcessToken(GetCurrentProcess(),0x28,out token)) throw new Win32Exception();
  try { Luid id; if(!LookupPrivilegeValue(null,"SeDebugPrivilege",out id)) throw new Win32Exception(); Priv p=new Priv{count=1,id=id,attrs=2}; if(!AdjustTokenPrivileges(token,false,ref p,0,IntPtr.Zero,IntPtr.Zero)||Marshal.GetLastWin32Error()!=0) throw new Win32Exception(); } finally { CloseHandle(token); }
  using(SafeFileHandle h=CreateFile(@"\\.\GarnetGmuBoot",0x80000000,0,IntPtr.Zero,3,0,IntPtr.Zero)) {
   if(h.IsInvalid) throw new Win32Exception(); byte[] b=new byte[0xa000]; int n;
   if(!DeviceIoControl(h,0x0022608C,null,0,b,b.Length,out n,IntPtr.Zero)) throw new Win32Exception();
   if(n!=b.Length) throw new InvalidOperationException("Short dump."); return b;
  }
 }
 public static string Call(uint code) {
  IntPtr token; if(!OpenProcessToken(GetCurrentProcess(),0x28,out token)) throw new Win32Exception();
  try { Luid id; if(!LookupPrivilegeValue(null,"SeDebugPrivilege",out id)) throw new Win32Exception(); Priv p=new Priv{count=1,id=id,attrs=2}; if(!AdjustTokenPrivileges(token,false,ref p,0,IntPtr.Zero,IntPtr.Zero)||Marshal.GetLastWin32Error()!=0) throw new Win32Exception(); } finally { CloseHandle(token); }
  using(SafeFileHandle h=CreateFile(@"\\.\GarnetGmuBoot",0x80000000,0,IntPtr.Zero,3,0,IntPtr.Zero)) {
   if(h.IsInvalid) throw new Win32Exception(); byte[] b=new byte[140]; int n;
   if(!DeviceIoControl(h,code,null,0,b,b.Length,out n,IntPtr.Zero)) throw new Win32Exception();
   if(n!=b.Length) throw new InvalidOperationException("Short reply.");
   string[] names={"state","step","reason","smmuVote","gccVote","gmuCfg","hubCfg","sysresetPre","initPre","tcmRetPre","dtcmFE0","dtcmFE4","dtcmFE8","dtcmFEC","dtcmFF0","itcmW0","itcmW1","initPost","polls100us","fwBusy","aoHostStatus","gmu2hostInfo","cbFSR","cbFARlo","cbFARhi","cbFSYNR0","general9","gfxPwrClk","rpmhPowerState","tablePAlo","tablePAhi","hfiCtrlStatus","sysresetPost","SMR0","S2CR0"};
   System.Text.StringBuilder x=new System.Text.StringBuilder(); for(int i=0;i<names.Length;i++) x.AppendFormat("{0}=0x{1:x8} ",names[i],BitConverter.ToUInt32(b,i*4)); return x.ToString();
  }
 }
}
'@
if ($Action -eq 'Remove') {
    $status = [GarnetGmuBootRun]::Call(0x00226080)
    Write-Host $status
    if ($status -notmatch 'state=0x0000000[02]') { throw 'Remove refused: driver is not IDLE.' }
    & sc.exe stop $name
    if ($LASTEXITCODE -ne 0) { throw 'Service stop failed.' }
    & sc.exe delete $name
    if ($LASTEXITCODE -ne 0) { throw 'Service delete failed.' }
    return
}
if ($Action -eq 'Hfi') { $w = [uint32[]]($Msg -split '[ ,]+' | Where-Object { $_ } | ForEach-Object { [Convert]::ToUInt32($_,16) }); Write-Host ([GarnetGmuBootRun]::Hfi($w)); return }
if ($Action -eq 'Peek') { $m=U32 $Map; $o=U32 $Off; Write-Host ([GarnetGmuBootRun]::Peek($m,$o)); return }
if ($Action -eq 'MemBlk') {
    if (-not $Iova -or (($File -and ($Out -or $Len)) -or (-not $File -and (-not $Out -or -not $Len)))) { throw 'Use -Iova <hex> -File <bin>, or -Iova <hex> -Len <bytes> -Out <bin>.' }
    $addr = [Convert]::ToUInt32(($Iova -replace '^0x',''),16)
    if ($File) { $data = [System.IO.File]::ReadAllBytes($File); [void][GarnetGmuBootRun]::MemBlk($addr,$data,$true) }
    else { if ($Len -gt 2MB) { throw 'Length exceeds mapped range.' }; $data = [GarnetGmuBootRun]::MemBlk($addr,[byte[]]::new($Len),$false); [System.IO.File]::WriteAllBytes($Out,$data) }
    return
}
if ($Action -eq 'GpuCtx' -or $Action -eq 'Sqe') {
    $nm = if ($Action -eq 'GpuCtx') { 'status','tblPAlo','tblPAhi','SMR1','S2CR1','CBAR4','CB4sctlr','CB4fsr','CB4farLo','CB4farHi','CB4fsynr0','CB3fsr','rbbmStatus','sqeW0','x14','x15' } else { 'status','preRbbm','preHwFault','polls','rbbmStatus','cpHwFault','cpIntStatus','rbbmInt0','sqeCntl','CB4fsr','CB4farLo','CB4farHi','CB4fsynr0','CB3fsr','instrBaseLo','x15' }
    $o = [GarnetGmuBootRun]::Io($(if ($Action -eq 'GpuCtx') { 0x0022E0A0 } else { 0x0022E0A4 }), [uint32[]]@(), 16)
    Write-Host (($(for ($i = 0; $i -lt 15; $i++) { '{0}=0x{1:x8}' -f $nm[$i], $o[$i] })) -join ' '); return
}
if ($Action -eq 'GpuRw' -or $Action -eq 'Mem') {
    # Ops: file path or ';'-separated. Lines: R a | W a v | WR a v | P a mask expect  (hex, '#' comments)
    $src = if (Test-Path -LiteralPath $Ops) { Get-Content -LiteralPath $Ops } else { $Ops -split ';' }
    $ents = @()
    foreach ($l in $src) {
        $t = (($l -split '#')[0]).Trim() -split '\s+' | Where-Object { $_ }
        if (-not $t) { continue }
        $h = { param($s) [Convert]::ToUInt32(($s -replace '^0x',''),16) }
        switch ($t[0].ToUpper()) {
            'R'  { $ents += ,@(0, (& $h $t[1]), 0, 0, 0) }
            'W'  { $ents += ,@(1, (& $h $t[1]), (& $h $t[2]), 0, 0) }
            'WR' { $ents += ,@(2, (& $h $t[1]), (& $h $t[2]), 0, 0) }
            'P'  { $ents += ,@(3, (& $h $t[1]), 10000, (& $h $t[2]), (& $h $t[3])) }
            default { throw "bad op line: $l" }
        }
    }
    $code = if ($Action -eq 'GpuRw') { 0x0022E0A8 } else { 0x0022E0AC }
    $opn = 'R','W','WR','P'
    for ($s = 0; $s -lt $ents.Count; $s += 64) {
        $chunk = $ents[$s..([Math]::Min($s + 63, $ents.Count - 1))]
        $inw = [uint32[]](@($chunk.Count) + ($chunk | ForEach-Object { $_ }))
        $o = [GarnetGmuBootRun]::Io($code, $inw, 129)
        for ($j = 0; $j -lt $chunk.Count; $j++) {
            $e = $chunk[$j]
            if ($j -ge $o[0]) { Write-Host ('{0} {1:x5} NOT-DONE (gate)' -f $opn[$e[0]], $e[1]); continue }
            $tail = if ($e[0] -eq 3) { 'val=0x{0:x8} polls={1}' -f $o[1+2*$j], $o[2+2*$j] } else { 'before=0x{0:x8} after=0x{1:x8}' -f $o[1+2*$j], $o[2+2*$j] }
            Write-Host ('{0} {1:x8} v={2:x8} -> {3}' -f $opn[$e[0]], $e[1], $e[2], $tail)
        }
        if ($o[0] -lt $chunk.Count) { break }
    }
    return
}
if ($Action -eq 'GpuWr') { Write-Host ([GarnetGmuBootRun]::GpuWr((U32 $Map),(U32 $Off),(U32 $Val))); return }
if ($Action -eq 'Oob') { $set=U32 $Set; $check=U32 $Check; Write-Host ([GarnetGmuBootRun]::Oob($set,$check)); return }
if ($Action -eq 'Dump') { $out = Join-Path (Split-Path -Parent $Driver) 'gmudump.bin'; [System.IO.File]::WriteAllBytes($out, [GarnetGmuBootRun]::Dump()); Write-Host "dump=$out"; return }
$code = switch ($Action) { Status { 0x00226080 } Boot { 0x00226084 } Halt { 0x00226088 } }
Write-Host ([GarnetGmuBootRun]::Call([uint32]$code))
