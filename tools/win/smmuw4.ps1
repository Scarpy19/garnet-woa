[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)][ValidateSet('Install','Status','Apply','Teardown','Remove')][string]$Action,
    [string]$Driver = 'C:\drivers\garnet-smmuw4\smmuw4.sys',
    [string]$CertThumbprint
)
$ErrorActionPreference = 'Stop'
$name = 'GarnetSmmuW4'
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
public static class GarnetSmmuW4Run {
 [StructLayout(LayoutKind.Sequential)] struct Luid { public uint low; public int high; }
 [StructLayout(LayoutKind.Sequential)] struct Priv { public uint count; public Luid id; public uint attrs; }
 [DllImport("kernel32.dll")] static extern IntPtr GetCurrentProcess();
 [DllImport("kernel32.dll",SetLastError=true)] static extern bool CloseHandle(IntPtr h);
 [DllImport("advapi32.dll",SetLastError=true)] static extern bool OpenProcessToken(IntPtr p,uint a,out IntPtr t);
 [DllImport("advapi32.dll",CharSet=CharSet.Unicode,SetLastError=true)] static extern bool LookupPrivilegeValue(string s,string n,out Luid l);
 [DllImport("advapi32.dll",SetLastError=true)] static extern bool AdjustTokenPrivileges(IntPtr t,bool d,ref Priv p,uint n,IntPtr prev,IntPtr ret);
 [DllImport("kernel32.dll",CharSet=CharSet.Unicode,SetLastError=true)] static extern SafeFileHandle CreateFile(string n,uint a,uint s,IntPtr sa,uint c,uint f,IntPtr t);
 [DllImport("kernel32.dll",SetLastError=true)] static extern bool DeviceIoControl(SafeFileHandle h,uint code,byte[] input,int il,byte[] output,int ol,out int returned,IntPtr ov);
 public static string Call(uint code) {
  IntPtr token; if(!OpenProcessToken(GetCurrentProcess(),0x28,out token)) throw new Win32Exception();
  try { Luid id; if(!LookupPrivilegeValue(null,"SeDebugPrivilege",out id)) throw new Win32Exception(); Priv p=new Priv{count=1,id=id,attrs=2}; if(!AdjustTokenPrivileges(token,false,ref p,0,IntPtr.Zero,IntPtr.Zero)||Marshal.GetLastWin32Error()!=0) throw new Win32Exception(); } finally { CloseHandle(token); }
  using(SafeFileHandle h=CreateFile(@"\\.\GarnetSmmuW4",0x80000000,0,IntPtr.Zero,3,0,IntPtr.Zero)) {
   if(h.IsInvalid) throw new Win32Exception(); byte[] b=new byte[92]; int n;
   if(!DeviceIoControl(h,code,null,0,b,b.Length,out n,IntPtr.Zero)) throw new Win32Exception();
   if(n!=b.Length) throw new InvalidOperationException("Short reply.");
   string[] names={"state","step","reason","vote","SMR0","S2CR0","CBAR3","CBA2R3","SCTLR","TCR","MAIR0","TTBR0lo","TTBR0hi","CONTEXTIDR","FSR","FARlo","FARhi","FSYNR0","tablePAlo","tablePAhi","tlbPolls","votePolls","tlbPollsTd"};
   System.Text.StringBuilder x=new System.Text.StringBuilder(); for(int i=0;i<names.Length;i++) x.AppendFormat("{0}=0x{1:x8} ",names[i],BitConverter.ToUInt32(b,i*4)); return x.ToString();
  }
 }
}
'@
if ($Action -eq 'Remove') {
    $status = [GarnetSmmuW4Run]::Call(0x00226040)
    Write-Host $status
    if ($status -notmatch 'state=0x00000000') { throw 'Remove refused: driver is not IDLE.' }
    & sc.exe stop $name
    if ($LASTEXITCODE -ne 0) { throw 'Service stop failed.' }
    & sc.exe delete $name
    if ($LASTEXITCODE -ne 0) { throw 'Service delete failed.' }
    return
}
$code = switch ($Action) { Status { 0x00226040 } Apply { 0x00226044 } Teardown { 0x00226048 } }
Write-Host ([GarnetSmmuW4Run]::Call([uint32]$code))
