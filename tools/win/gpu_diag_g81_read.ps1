[CmdletBinding()]
param(
    [string]$InputPath,
    [string]$OutputPath = "C:\drivers\gpu-g81-$((Get-Date).ToString('yyyyMMdd-HHmmss')).bin"
)
# No installation/service changes. User loads the G81 signed smemprobe first.
# -InputPath parses an existing dump offline without opening the driver.
$ErrorActionPreference = 'Stop'
Add-Type -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Runtime.InteropServices;
using Microsoft.Win32.SafeHandles;
public static class GpuDiagG81 {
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
    public static byte[] Read() {
        IntPtr token;
        if (!OpenProcessToken(GetCurrentProcess(),0x28,out token)) throw new Win32Exception();
        try {
            Luid id;
            if (!LookupPrivilegeValue(null,"SeDebugPrivilege",out id)) throw new Win32Exception();
            Priv p=new Priv { count=1,id=id,attrs=2 };
            if (!AdjustTokenPrivileges(token,false,ref p,0,IntPtr.Zero,IntPtr.Zero) || Marshal.GetLastWin32Error()!=0) throw new Win32Exception();
        } finally { CloseHandle(token); }
        using (var h=CreateFile(@"\\.\GarnetSmem",0x80000000,0,IntPtr.Zero,3,0,IntPtr.Zero)) {
            if (h.IsInvalid) throw new Win32Exception();
            byte[] data=new byte[0x8000];
            int count;
            if (!DeviceIoControl(h,0x226008,null,0,data,data.Length,out count,IntPtr.Zero)) throw new Win32Exception();
            if (count!=data.Length) throw new InvalidOperationException("Short GD read");
            return data;
        }
    }
    static uint U(byte[] b,int offset) { return BitConverter.ToUInt32(b,offset); }
    public static string[] Decode(byte[] b) {
        if (b.Length!=0x8000 || BitConverter.ToUInt64(b,0)!=0x4744555047313847UL ||
            U(b,8)!=1 || U(b,12)!=0x8000 || BitConverter.ToUInt64(b,40)!=0xc1000000UL)
            throw new InvalidOperationException("GD signature/version/size/base mismatch");
        ulong nonce=BitConverter.ToUInt64(b,88);
        if (nonce==0) throw new InvalidOperationException("GD nonce absent; cannot match this boot");
        uint used=U(b,16), records=U(b,24), expected=U(b,20);
        if (records>(0x8000-128)/24 || used!=128+24*records)
            throw new InvalidOperationException("GD record bounds invalid");
        byte[] copy=(byte[])b.Clone();
        Array.Clear(copy,20,4);
        uint crc=0xffffffff;
        for (int i=0;i<used;i++) {
            crc^=copy[i];
            for (int j=0;j<8;j++) crc=(crc>>1)^((0U-(crc&1))&0xedb88320U);
        }
        crc=~crc;
        if (crc!=expected) throw new InvalidOperationException(String.Format("GD CRC mismatch: stored={0:x8} actual={1:x8}",expected,crc));
        var text=new List<string>();
        text.Add(String.Format("GD nonce=0x{0:x16} crc={1:x8} — MUST match this boot's GD:INIT/GD:END screen nonce and final CRC",nonce,crc));
        text.Add(String.Format("GD signature/version/CRC OK ram=0xc1000000 bytes={0} records={1} phase={2} flags=0x{3:x8}",
            used,records,U(b,28),U(b,32)));
        text.Add(String.Format("FB base=0x{0:x} bytes={1} {2}x{3} pitch={4} format={5} modes={6}; panel=UNKNOWN xml=NONE FPS=UNKNOWN",
            BitConverter.ToUInt64(b,48),BitConverter.ToUInt64(b,56),U(b,64),U(b,68),U(b,72),U(b,76),U(b,80)));
        string[] kinds={"INVALID","BEFORE","VALUE","SKIP","DELTA_XOR","PROTOCOL_RAM","ORDER","FDT_RAM"};
        string[] gates={"ALWAYS","GPU_IF","CX","GX","DISP_IF","DISP","INT2","MDSS","DSI"};
        string[] reasons={"INVALID","GATE","BUDGET","FULL","ORDER","UNKNOWN"};
        for (int i=0;i<records;i++) {
            int o=128+i*24;
            uint phase=U(b,o), seq=U(b,o+4), kind=U(b,o+8), gate=U(b,o+12), addr=U(b,o+16), value=U(b,o+20);
            if (kind==0 || kind>=kinds.Length || seq!=(uint)i+1) throw new InvalidOperationException("Invalid GD record kind/sequence");
            string detail="";
            if (kind==3 || kind==6) detail=" reason="+(value<reasons.Length?reasons[value]:"INVALID");
            if (kind==7) detail=" text="+System.Text.Encoding.ASCII.GetString(BitConverter.GetBytes(value)).Replace("\0","\\0");
            if (kind==2 && (addr==0xae94004))
                detail=String.Format(" host={0} video={1} cmd={2}",value&1,(value>>1)&1,(value>>2)&1);
            if (kind==2 && addr==0xae9402c)
                detail=String.Format(" total_raw_lo={0} total_raw_hi={1}; FPS=UNKNOWN",value&0xffff,value>>16);
            string gateName=kind==7?(gate==0?"bootargs":gate==1?"panel-name":"UNKNOWN_FDT"):
                (gate<gates.Length?gates[gate]:gate.ToString());
            text.Add(String.Format("{0} seq={1} {2} gate={3} addr=0x{4:x8} value=0x{5:x8}{6}",
                phase==1?"DXE_END":phase==2?"EBS_TAIL":"METADATA",seq,kinds[kind],
                gateName,addr,value,detail));
        }
        return text.ToArray();
    }
}
'@
if ($InputPath) {
    $bytes = [IO.File]::ReadAllBytes((Resolve-Path -LiteralPath $InputPath).Path)
} else {
    $bytes = [GpuDiagG81]::Read()
    # Preserve raw bytes before parsing, including a corrupt/incomplete capture.
    $stream = [IO.File]::Open($OutputPath, [IO.FileMode]::CreateNew, [IO.FileAccess]::Write, [IO.FileShare]::None)
    try { $stream.Write($bytes, 0, $bytes.Length) } finally { $stream.Dispose() }
    Write-Host "DUMP: $OutputPath"
}
[GpuDiagG81]::Decode($bytes)
