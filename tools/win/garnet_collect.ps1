# garnet_collect.ps1 - READ-ONLY Windows diagnostic collector (garnet ARM64 / SM7435).
# PRIVATE OUTPUT: serials, MACs, user names, firmware and memory data.
# Do not upload the output folder or the zip to any public site.
# Windows PowerShell 5.1 + PowerShell 7. No config changes, no installs, no network.
# Only writes: Desktop\garnet_collect_<stamp>\ and the matching .zip.
#requires -Version 5.1
[CmdletBinding()]
param()

$ErrorActionPreference = 'Continue'
$ProgressPreference = 'SilentlyContinue'

$script:Stamp = Get-Date -Format 'yyyyMMdd_HHmmss'
$script:Desktop = Join-Path $env:USERPROFILE 'Desktop'
if (-not (Test-Path -LiteralPath $script:Desktop)) {
    try { New-Item -ItemType Directory -Path $script:Desktop -Force | Out-Null } catch { }
}
$script:OutDir = Join-Path $script:Desktop ('garnet_collect_' + $script:Stamp)
New-Item -ItemType Directory -Path $script:OutDir -Force | Out-Null
$script:LogLines = New-Object 'System.Collections.Generic.List[string]'
$script:Started = Get-Date

function Write-Log {
    param([Parameter(Mandatory = $true)][string]$Text)
    $line = '{0} {1}' -f (Get-Date -Format 'HH:mm:ss'), $Text
    $script:LogLines.Add($line)
    Write-Host $line
}

$script:IsAdmin = $false
try {
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = New-Object Security.Principal.WindowsPrincipal($identity)
    $script:IsAdmin = $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
} catch { }
if (-not $script:IsAdmin) {
    Write-Warning 'Not elevated: BCD firmware, /requests and some event/CIM queries may fail. Continuing read-only.'
    Write-Log 'WARN not elevated; continuing read-only'
}
Write-Log ("START garnet_collect {0} out={1} admin={2}" -f $script:Stamp, $script:OutDir, $script:IsAdmin)

# Summary cache. Every section fills what it can; missing data stays "n/a".
$script:S = @{
    OS = $null; LastBoot = 'n/a'; Uptime = 'n/a'; SecureBoot = 'n/a'
    BIOS = $null; Board = $null; CPUs = @(); RAM = @{}; Acpi = @(); Ranges = @()
    Problems = @(); ProblemCount = 0; PhantomCount = 0
    Whea = 0; BugCheck = 0; Shutdown = 'n/a'
    BootPerf = 'n/a'; BootKernelStart = 'n/a'; BootPrevShutdown = 'n/a'; BootDurationMs = 'n/a'
    Display = 'n/a'; NetUp = @(); NetAdapters = @()
}

function Run-Section {
    param([Parameter(Mandatory = $true)][string]$Name, [Parameter(Mandatory = $true)][scriptblock]$Body)
    $sectionPath = Join-Path $script:OutDir ($Name + '.txt')
    $sw = [Diagnostics.Stopwatch]::StartNew()
    Write-Log ('BEGIN ' + $Name)
    $bodyText = ''
    try {
        $result = & $Body
        if ($result) { $bodyText = ($result | Out-String -Width 4096) }
    } catch {
        $bodyText += 'SECTION ERROR: ' + $_.Exception.Message + "`n"
        Write-Log ('ERROR ' + $Name + ' : ' + $_.Exception.Message)
    }
    $header = @(
        'PRIVATE - serials, MACs, user names. Do not upload publicly.',
        'Section: ' + $Name,
        ('Host: ' + $env:COMPUTERNAME + '  Time: ' + (Get-Date -Format o) + '  Elevated: ' + $script:IsAdmin),
        ''
    )
    try {
        $header | Out-File -FilePath $sectionPath -Encoding ascii -Width 4096
        if ($bodyText.Trim().Length -gt 0) {
            $bodyText | Out-File -FilePath $sectionPath -Append -Encoding ascii -Width 4096
        }
    } catch {
        Write-Log ('WRITE ERROR ' + $Name + ' : ' + $_.Exception.Message)
    }
    $sw.Stop()
    Write-Log ('END   {0} {1:N1}s' -f $Name, $sw.Elapsed.TotalSeconds)
}

# One failing query inside a section must not skip the rest of that section.
function Try-Part {
    param([Parameter(Mandatory = $true)][string]$Label, [Parameter(Mandatory = $true)][scriptblock]$Body)
    '--- ' + $Label + ' ---'
    try {
        $part = & $Body
        if ($part) { $part | Out-String -Width 4096 }
    } catch {
        '[' + $Label + '] FAILED: ' + $_.Exception.Message
        Write-Log ('WARN ' + $Label + ' : ' + $_.Exception.Message)
    }
    ''
}

function Get-NativeText {
    param([Parameter(Mandatory = $true)][string]$Exe, [string[]]$ArgList)
    & $Exe @ArgList 2>&1 | ForEach-Object { [string]$_ }
}

# .NET RegistryKey.GetValue() cannot return REG_RESOURCE_LIST (type 8) as byte[].
# Read the raw value with advapi32 and report both bytes and registry type.
function Get-RegBytes {
    param([string]$RegPath, [string]$ValueName)
    try {
        if (-not ('GarnetReg' -as [type])) {
            Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class GarnetReg {
  const int ERROR_SUCCESS = 0;
  const int ERROR_MORE_DATA = 234;
  [DllImport("advapi32.dll", CharSet=CharSet.Unicode, SetLastError=true)]
  static extern int RegOpenKeyEx(IntPtr hKey, string subKey, int options, int samDesired, out IntPtr phkResult);
  [DllImport("advapi32.dll", CharSet=CharSet.Unicode, SetLastError=true)]
  static extern int RegQueryValueEx(IntPtr hKey, string valueName, IntPtr lpReserved, out uint lpType, byte[] lpData, ref uint lpcbData);
  [DllImport("advapi32.dll")]
  static extern int RegCloseKey(IntPtr hKey);
  public static byte[] GetBytes(string subKey, string valueName, out uint type) {
    type = 0;
    IntPtr hk = IntPtr.Zero;
    // HKEY_LOCAL_MACHINE = 0x80000002, KEY_READ = 0x20019.
    if (RegOpenKeyEx(new IntPtr(0x80000002L), subKey, 0, 0x20019, out hk) != 0) return null;
    try {
      uint cb = 0;
      int rc = RegQueryValueEx(hk, valueName, IntPtr.Zero, out type, null, ref cb);
      if (rc != ERROR_SUCCESS && rc != ERROR_MORE_DATA) return null;
      if (cb == 0 || cb > 64u * 1024u * 1024u) return null;
      byte[] data = new byte[cb];
      uint len = cb;
      rc = RegQueryValueEx(hk, valueName, IntPtr.Zero, out type, data, ref len);
      if (rc != ERROR_SUCCESS) return null;
      if (len < data.Length) Array.Resize(ref data, (int)len);
      return data;
    } finally { RegCloseKey(hk); }
  }
}
'@ -ErrorAction Stop
        }
        $regType = [uint32]0
        $nativeBytes = [GarnetReg]::GetBytes($RegPath, $ValueName, [ref]$regType)
        if ($null -eq $nativeBytes) { return $null }
        $typeName = switch ([int]$regType) {
            8 { 'REG_RESOURCE_LIST' }
            default { ('type=' + $regType) }
        }
        return [pscustomobject]@{ Bytes = $nativeBytes; Type = [int]$regType; TypeName = $typeName }
    } catch { return $null }
}

function Get-HexDump {
    param([byte[]]$Bytes, [int]$Max = 256)
    if ($null -eq $Bytes) { return '(absent)' }
    $n = [Math]::Min($Max, $Bytes.Length)
    $lines = @()
    for ($i = 0; $i -lt $n; $i += 16) {
        $hexParts = @()  # distinct name: PS variables are case-insensitive
        for ($j = $i; $j -lt [Math]::Min($i + 16, $n); $j++) { $hexParts += ('{0:X2}' -f $Bytes[$j]) }
        $lines += ('{0:X8}  {1}' -f $i, ($hexParts -join ' '))
    }
    if ($n -lt $Bytes.Length) { $lines += ('... truncated, total bytes=' + $Bytes.Length) }
    return $lines
}

# Batch DEVPKEY queries in small chunks. Map by the InstanceId/KeyName returned
# by Get-PnpDeviceProperty; batch calls can drop entries, so fill gaps per device.
function Get-BatchProps {
    param([string[]]$Ids, [string[]]$Keys)
    $map = @{}
    $uniqueIds = @($Ids | Where-Object { -not [string]::IsNullOrEmpty($_) } | Select-Object -Unique)
    if ($uniqueIds.Count -eq 0 -or $Keys.Count -eq 0) { return $map }
    $chunkSize = 24
    for ($start = 0; $start -lt $uniqueIds.Count; $start += $chunkSize) {
        $end = [Math]::Min($start + $chunkSize, $uniqueIds.Count) - 1
        $chunk = @($uniqueIds[$start..$end])
        try {
            $rows = @(Get-PnpDeviceProperty -InstanceId $chunk -KeyName $Keys -ErrorAction SilentlyContinue)
            foreach ($p in $rows) {
                $instId = [string]$p.InstanceId
                $propKey = [string]$p.KeyName
                if ([string]::IsNullOrEmpty($instId) -or [string]::IsNullOrEmpty($propKey)) { continue }
                $map[($instId + '|' + $propKey)] = $p.Data
            }
        } catch {
            Write-Log ('WARN batch property chunk ' + $start + ' : ' + $_.Exception.Message)
        }
        foreach ($instId in $chunk) {
            $missingKeys = @($Keys | Where-Object { -not $map.ContainsKey(($instId + '|' + $_)) })
            if ($missingKeys.Count -eq 0) { continue }
            try {
                $one = @(Get-PnpDeviceProperty -InstanceId $instId -KeyName $missingKeys -ErrorAction SilentlyContinue)
                foreach ($p in $one) {
                    $retId = [string]$p.InstanceId
                    if ([string]::IsNullOrEmpty($retId)) { $retId = $instId }
                    if ($retId -ne $instId) { continue }
                    $propKey = [string]$p.KeyName
                    if (-not [string]::IsNullOrEmpty($propKey)) { $map[($instId + '|' + $propKey)] = $p.Data }
                }
            } catch {
                Write-Log ('WARN property ' + $instId + ' : ' + $_.Exception.Message)
            }
        }
    }
    return $map
}

# Get-WinEvent throws "No events were found" for an empty result; that is count 0.
function Get-EventsOrEmpty {
    param([hashtable]$Filter, [int]$Max = 200)
    try {
        return @(Get-WinEvent -FilterHashtable $Filter -MaxEvents $Max -ErrorAction Stop)
    } catch {
        if ($_.Exception.Message -match 'No events were found') { return @() }
        throw
    }
}

function Get-EventDataTime {
    param($Event)
    try {
        $props = @($Event.Properties)
        if ($props.Count -gt 0 -and $null -ne $props[0].Value) { return [datetime]$props[0].Value }
    } catch { }
    return [datetime]$Event.TimeCreated
}

function Show-CimSection {
    param([string]$ClassName, [string[]]$Properties, [string]$Namespace = 'root\cimv2')
    $rows = @(Get-CimInstance -ClassName $ClassName -Namespace $Namespace -ErrorAction Stop)
    if ($rows.Count -eq 0) { '(no instances: ' + $ClassName + ')'; return }
    if ($Properties -and $Properties.Count -gt 0) { $rows | Format-List $Properties } else { $rows | Format-List * }
}

# ---------------------------------------------------------------- 01 OS
Run-Section '01_OS' {
    Try-Part 'Get-ComputerInfo subset' {
        Get-ComputerInfo -Property 'WindowsProductName', 'WindowsVersion', 'OsBuildNumber', 'OsArchitecture', 'CsName', 'WindowsInstallationType', 'OsName' -ErrorAction Stop | Format-List
    }
    Try-Part 'Win32_OperatingSystem' {
        $os = Get-CimInstance Win32_OperatingSystem -ErrorAction Stop
        $script:S.OS = $os
        $script:S.LastBoot = [string]$os.LastBootUpTime
        $script:S.Uptime = [string]((Get-Date) - $os.LastBootUpTime)
        $os | Select-Object Caption, Version, BuildNumber, OSArchitecture, ProductType, LastBootUpTime, LocalDateTime, TotalVisibleMemorySize, FreePhysicalMemory | Format-List
    }
    Try-Part 'systeminfo' { Get-NativeText 'systeminfo.exe' @('/fo', 'LIST') }
    Try-Part 'bcdedit /enum all' { Get-NativeText 'bcdedit.exe' @('/enum', 'all') }
    Try-Part 'bcdedit /enum firmware' { Get-NativeText 'bcdedit.exe' @('/enum', 'firmware') }
    Try-Part 'Confirm-SecureBootUEFI' {
        try {
            $sb = Confirm-SecureBootUEFI -ErrorAction Stop
            $script:S.SecureBoot = [string]$sb
            'SecureBoot = ' + $sb
        } catch {
            'Confirm-SecureBootUEFI failed: ' + $_.Exception.Message
            $sbState = Get-ItemProperty -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Control\SecureBoot\State' -ErrorAction SilentlyContinue
            if ($null -ne $sbState -and $null -ne $sbState.UEFISecureBootEnabled) {
                $script:S.SecureBoot = 'unknown (UEFI variable undefined; registry UEFISecureBootEnabled=' + $sbState.UEFISecureBootEnabled + ')'
                'Registry UEFISecureBootEnabled = ' + $sbState.UEFISecureBootEnabled + ' (fallback, not firmware proof)'
            } else {
                $script:S.SecureBoot = 'unknown (UEFI variable undefined; no registry fallback)'
            }
        }
    }
    Try-Part 'Get-HotFix (last 40)' {
        Get-HotFix -ErrorAction Stop | Sort-Object InstalledOn -Descending | Select-Object -First 40 HotFixID, InstalledBy, InstalledOn | Format-Table -AutoSize
    }
    Try-Part 'Pending reboot flags (registry read)' {
        $checks = @(
            @{ P = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending'; N = 'CBS RebootPending' },
            @{ P = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired'; N = 'WU RebootRequired' },
            @{ P = 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager'; N = 'PendingFileRenameOperations' }
        )
        foreach ($c in $checks) {
            $state = 'not set'
            if (Test-Path -LiteralPath $c.P) {
                $item = Get-ItemProperty -LiteralPath $c.P -ErrorAction SilentlyContinue
                if ($null -eq $item) {
                    $state = 'SET (value unreadable)'
                } elseif ($c.N -eq 'PendingFileRenameOperations') {
                    $state = if ($item.PSObject.Properties.Name -contains 'PendingFileRenameOperations') { 'SET' } else { 'not set' }
                } else {
                    $state = 'SET'
                }
            }
            $c.N + ': ' + $state
        }
    }
    Try-Part 'Get-Date / Get-TimeZone' {
        'Local : ' + (Get-Date -Format o)
        'UTC   : ' + (Get-Date).ToUniversalTime().ToString('o')
        Get-TimeZone -ErrorAction Stop | Format-List Id, BaseUtcOffset, SupportsDaylightSavingTime
    }
    Try-Part 'w32tm /query /status' { Get-NativeText 'w32tm.exe' @('/query', '/status') }
}

# ------------------------------------------------- 02 Firmware / SMBIOS
# GarnetFw is shared with section 03; both use kernel32 firmware-table APIs.
Run-Section '02_Firmware_SMBIOS' {
    Try-Part 'Add-Type GarnetFw' {
        Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class GarnetFw {
  [DllImport("kernel32.dll", SetLastError=true)]
  static extern uint EnumSystemFirmwareTables(uint p, [Out] byte[] b, uint n);
  [DllImport("kernel32.dll", SetLastError=true)]
  static extern uint GetSystemFirmwareTable(uint p, uint id, [Out] byte[] b, uint n);
  public static uint Sig(string s) {
    uint v = 0;
    for (int i = 0; i < s.Length; i++) v = (v << 8) | (uint)(byte)s[i];
    return v;
  }
  public static byte[] Enum(uint p) {
    uint n = EnumSystemFirmwareTables(p, null, 0);
    if (n == 0) return new byte[0];
    byte[] b = new byte[n];
    uint r = EnumSystemFirmwareTables(p, b, n);
    if (r > n) { b = new byte[r]; r = EnumSystemFirmwareTables(p, b, r); }
    if (r < b.Length) Array.Resize(ref b, (int)r);
    return b;
  }
  public static byte[] Get(uint p, uint id) {
    uint n = GetSystemFirmwareTable(p, id, null, 0);
    if (n == 0) return new byte[0];
    byte[] b = new byte[n];
    uint r = GetSystemFirmwareTable(p, id, b, n);
    if (r > n) { b = new byte[r]; r = GetSystemFirmwareTable(p, id, b, r); }
    if (r < b.Length) Array.Resize(ref b, (int)r);
    return b;
  }
  public static string Ascii(byte[] b, int off, int len) {
    char[] c = new char[len];
    for (int i = 0; i < len; i++) {
      int x = (off + i < b.Length) ? b[off + i] : 0;
      c[i] = (x >= 32 && x <= 126) ? (char)x : '.';
    }
    return new string(c);
  }
  public static int Checksum(byte[] b, int len) {
    uint s = 0;
    for (int i = 0; i < len && i < b.Length; i++) s += b[i];
    return (int)(s & 0xFF);
  }
}
'@ -ErrorAction Stop
        'GarnetFw compiled'
    }
    Try-Part 'Win32_BIOS' {
        $b = Get-CimInstance Win32_BIOS -ErrorAction Stop
        $script:S.BIOS = $b
        $b | Format-List
    }
    Try-Part 'Win32_ComputerSystem' {
        Get-CimInstance Win32_ComputerSystem -ErrorAction Stop | Format-List Manufacturer, Model, SystemType, TotalPhysicalMemory, Domain, PartOfDomain
    }
    Try-Part 'Win32_BaseBoard' {
        $bb = Get-CimInstance Win32_BaseBoard -ErrorAction Stop
        $script:S.Board = $bb
        $bb | Format-List Manufacturer, Product, Version, SerialNumber
    }
    Try-Part 'Raw SMBIOS (RSMB) -> smbios.bin' {
        if (-not ('GarnetFw' -as [type])) { throw 'GarnetFw type unavailable' }
        $provider = [GarnetFw]::Sig('RSMB')
        $fwRaw = [GarnetFw]::Get($provider, 0)
        if ($fwRaw.Length -eq 0) { throw 'GetSystemFirmwareTable(RSMB) returned 0 bytes' }
        [IO.File]::WriteAllBytes((Join-Path $script:OutDir 'smbios.bin'), $fwRaw)
        'smbios.bin bytes = ' + $fwRaw.Length
        Get-HexDump -Bytes $fwRaw -Max 128
    }
}

# ------------------------------------------------------------ 03 ACPI
Run-Section '03_ACPI_tables' {
    Try-Part 'Enum + GetSystemFirmwareTable (ACPI provider)' {
        if (-not ('GarnetFw' -as [type])) { throw 'GarnetFw type unavailable' }
        # Provider 'ACPI' = 0x41435049; table IDs are the DWORDs returned by Enum (little endian).
        $provider = [GarnetFw]::Sig('ACPI')
        ('Provider signature = 0x{0:X8}' -f $provider)
        $enum = [GarnetFw]::Enum($provider)
        if ($enum.Length -lt 4) { throw 'EnumSystemFirmwareTables(ACPI) returned no IDs' }
        $counts = @{}
        $index = @()
        for ($o = 0; $o + 4 -le $enum.Length; $o += 4) {
            $id = [BitConverter]::ToUInt32($enum, $o)
            $sig = [GarnetFw]::Ascii($enum, $o, 4)
            if ($sig -notmatch '^[A-Z0-9!_ ]{4}$') { $sig = ('{0:X8}' -f $id) }
            $n = 1
            if ($counts.ContainsKey($sig)) { $n = [int]$counts[$sig] + 1 }
            $counts[$sig] = $n
            $clean = ($sig -replace '[^A-Z0-9]', '')
            if ($clean.Length -eq 0) { $clean = 'ID' }
            $file = 'acpi_{0}_{1}.bin' -f $clean, $n
            $tbl = [GarnetFw]::Get($provider, $id)
            if ($tbl.Length -lt 36) {
                $index += ('{0,-8} id=0x{1:X8} len=0 rev=- oem=- WARN: no table data or duplicate (API returns first only)' -f $sig, $id)
                continue
            }
            $len = [BitConverter]::ToUInt32($tbl, 4)
            if ($len -gt [uint64]$tbl.Length) { $len = [uint32]$tbl.Length }
            $rev = $tbl[8]
            $ck = $tbl[9]
            $oem = [GarnetFw]::Ascii($tbl, 10, 6)
            $tid = [GarnetFw]::Ascii($tbl, 16, 8)
            $orev = [BitConverter]::ToUInt32($tbl, 24)
            $creator = [GarnetFw]::Ascii($tbl, 28, 4)
            $crev = [BitConverter]::ToUInt32($tbl, 32)
            $sum = [GarnetFw]::Checksum($tbl, [int]$len)
            [IO.File]::WriteAllBytes((Join-Path $script:OutDir $file), $tbl)
            $ok = if ($sum -eq 0) { 'OK' } else { 'BAD' }
            $line = '{0,-8} len={1,7} rev={2} oem={3} tableID={4} oemRev=0x{5:X8} creator={6} creatorRev=0x{7:X8} checksum=0x{8:X2} ({9}) file={10}' -f $sig, $len, $rev, $oem, $tid, $orev, $creator, $crev, $ck, $ok, $file
            $index += $line
            if ($script:S.Acpi.Count -lt 25) { $script:S.Acpi += $line }
        }
        'Tables enumerated = ' + ($enum.Length / 4)
        'NOTE: GetSystemFirmwareTable returns only the FIRST table per signature; see registry mirror below for duplicate SSDTs.'
        $index
    }
    Try-Part 'Registry mirror of HKLM\HARDWARE\ACPI (captures duplicate SSDTs)' {
        # Windows stores every DSDT/SSDT copy here; the Win32 API above cannot return duplicates.
        $root = [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey('HARDWARE\ACPI')
        if ($null -eq $root) { throw 'HKLM\HARDWARE\ACPI not present' }
        $script:RegAcpiCount = 0
        function Walk-AcpiKey {
            param($Key, [string]$KeyPath)
            if ($script:RegAcpiCount -ge 100) { return }
            foreach ($vn in $Key.GetValueNames()) {
                $v = $Key.GetValue($vn)
                if ($v -is [byte[]] -and $v.Length -ge 36) {
                    $sig = [GarnetFw]::Ascii($v, 0, 4)
                    $len = [BitConverter]::ToUInt32($v, 4)
                    $script:RegAcpiCount++
                    $clean = ($sig -replace '[^A-Z0-9]', '')
                    if ($clean.Length -eq 0) { $clean = 'ID' }
                    $file = 'acpi_reg_{0}_{1}.bin' -f $clean, $script:RegAcpiCount
                    [IO.File]::WriteAllBytes((Join-Path $script:OutDir $file), $v)
                    '{0,-8} len={1,7} rev={2} oem={3} checksum={4} key={5} value={6} file={7}' -f $sig, $len, $v[8], ([GarnetFw]::Ascii($v, 10, 6)), $v[9], $KeyPath, $vn, $file
                }
            }
            foreach ($sn in $Key.GetSubKeyNames()) {
                $sub = $Key.OpenSubKey($sn)
                if ($null -eq $sub) { continue }
                Walk-AcpiKey $sub ($KeyPath + '\' + $sn)
                $sub.Close()
            }
        }
        Walk-AcpiKey $root 'HARDWARE\ACPI'
        $root.Close()
    }
}

# -------------------------------------------------------------- 04 CPU
Run-Section '04_CPU_topology' {
    Try-Part 'Win32_Processor' {
        $cpus = @(Get-CimInstance Win32_Processor -ErrorAction Stop)
        $script:S.CPUs = @($cpus | ForEach-Object { [string]$_.Name })
        $cpus | Format-List Name, Manufacturer, Architecture, ProcessorId, NumberOfCores, NumberOfLogicalProcessors, MaxClockSpeed, CurrentClockSpeed, L2CacheSize, L3CacheSize, SocketDesignation
    }
    Try-Part 'Registry CentralProcessor' {
        Get-ChildItem 'HKLM:\HARDWARE\DESCRIPTION\System\CentralProcessor' -ErrorAction Stop | ForEach-Object {
            $p = Get-ItemProperty -LiteralPath $_.PSPath -ErrorAction SilentlyContinue
            [pscustomobject]@{
                Key = $_.PSChildName
                Identifier = $p.Identifier
                Name = $p.ProcessorNameString
                MHz = $p.'~MHz'
                Vendor = $p.VendorIdentifier
                FeatureSet = $p.FeatureSet
                CP4000 = $p.CP4000
            }
        } | Format-List
    }
    Try-Part 'GetLogicalProcessorInformationEx (adapted from tools/win/cpu_topology.ps1)' {
        Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class GarnetTopo {
  [DllImport("kernel32.dll")] static extern bool GetLogicalProcessorInformationEx(int r, IntPtr b, ref int l);
  public static string[] Dump() {
    int len = 0;
    GetLogicalProcessorInformationEx(0xffff, IntPtr.Zero, ref len);
    if (len <= 0) return new string[] { "GetLogicalProcessorInformationEx size query failed" };
    IntPtr b = Marshal.AllocHGlobal(len);
    var lines = new System.Collections.Generic.List<string>();
    try {
      if (!GetLogicalProcessorInformationEx(0xffff, b, ref len)) return new string[] { "GetLogicalProcessorInformationEx failed" };
      string[] n = { "Core", "NUMA", "Cache", "Package", "Group", "Die", "NumaEx", "Module" };
      for (int off = 0; off < len; ) {
        IntPtr p = new IntPtr(b.ToInt64() + off);
        int rel = Marshal.ReadInt32(p), size = Marshal.ReadInt32(p, 4);
        if (size <= 0) break;
        string name = rel < n.Length ? n[rel] : rel.ToString();
        if (rel == 0 || rel == 3 || rel == 5 || rel == 7)
          lines.Add(string.Format("{0,-8} mask=0x{1:X16} EfficiencyClass={2} rel={3} size={4}", name, Marshal.ReadInt64(p, 32), Marshal.ReadByte(p, 9), rel, size));
        else if (rel == 2)
          lines.Add(string.Format("{0,-8} L{1} size={2}KB type={3} mask=0x{4:X16} rel={5} size={6}", name, Marshal.ReadByte(p, 8), Marshal.ReadInt32(p, 12) / 1024, Marshal.ReadInt32(p, 16), Marshal.ReadInt64(p, 40), rel, size));
        else
          lines.Add(string.Format("{0,-8} rel={1} size={2}", name, rel, size));
        int dump = Math.Min(size, 56);
        string hex = "";
        for (int i = 0; i < dump; i++) hex += Marshal.ReadByte(p, i).ToString("X2");
        lines.Add("  raw: " + hex);
        off += size;
      }
    } finally { Marshal.FreeHGlobal(b); }
    return lines.ToArray();
  }
}
'@ -ErrorAction Stop
        [GarnetTopo]::Dump()
    }
}

# ------------------------------------------------------------ 05 Memory
# REG_RESOURCE_LIST: Count, then CM_FULL_RESOURCE_DESCRIPTOR{Iface u32, Bus u32,
# Version u16, Revision u16, Count u32, CM_PARTIAL_RESOURCE_DESCRIPTOR[Count]}.
# x64 descriptor = 20 bytes (4 scalar + 16-byte union); Start at +4, Length at +12.
# Candidates are scored defensively instead of trusting a single layout.
function Parse-ResourceList {
    param([byte[]]$RawBytes, [int]$DescSize, [int]$UnionOff)
    $ranges = New-Object 'System.Collections.Generic.List[object]'
    $diag = New-Object 'System.Collections.Generic.List[string]'
    if ($null -eq $RawBytes -or $RawBytes.Length -lt 20) {
        return @{ Ok = $false; End = -1; Ranges = $ranges; Diag = @('value shorter than 20 bytes') }
    }
    $fullCount = [BitConverter]::ToUInt32($RawBytes, 0)
    if ($fullCount -gt 64) { return @{ Ok = $false; End = -1; Ranges = $ranges; Diag = @('implausible full descriptor count') } }
    $off = 4
    $ok = $true
    for ($f = 0; $f -lt $fullCount -and $ok; $f++) {
        if ($off + 16 -gt $RawBytes.Length) { $ok = $false; break }
        $iface = [BitConverter]::ToUInt32($RawBytes, $off)
        $bus = [BitConverter]::ToUInt32($RawBytes, $off + 4)
        $ver = [BitConverter]::ToUInt16($RawBytes, $off + 8)
        $rev = [BitConverter]::ToUInt16($RawBytes, $off + 10)
        $pcnt = [BitConverter]::ToUInt32($RawBytes, $off + 12)
        $off += 16
        $diag.Add(('full[{0}] iface={1} bus={2} ver={3} rev={4} partials={5}' -f $f, $iface, $bus, $ver, $rev, $pcnt))
        if ($pcnt -gt 10000) { $ok = $false; break }
        for ($d = 0; $d -lt $pcnt; $d++) {
            if ($off + $DescSize -gt $RawBytes.Length) { $ok = $false; break }
            $type = $RawBytes[$off]
            $share = $RawBytes[$off + 1]
            $flags = [BitConverter]::ToUInt16($RawBytes, $off + 2)
            if ($type -gt 11) { $ok = $false; break }
            if ($type -eq 8) { $diag.Add('CmResourceTypeDeviceSpecific seen: trailing data not decoded'); $ok = $false; break }
            if ($type -eq 3 -or $type -eq 7) {  # CmResourceTypeMemory=3, MemoryLarge=7
                $start = [BitConverter]::ToUInt64($RawBytes, $off + $UnionOff)
                $encoded = [uint64][BitConverter]::ToUInt32($RawBytes, $off + $UnionOff + 8)
                $length = $encoded
                if ($type -eq 7) {
                    if (($flags -band 0x200) -ne 0) { $length = $encoded -shl 8 }
                    elseif (($flags -band 0x400) -ne 0) { $length = $encoded -shl 16 }
                    elseif (($flags -band 0x800) -ne 0) { $length = $encoded -shl 32 }
                }
                $ranges.Add([pscustomobject]@{ Start = $start; Length = $length; Type = $type; Flags = ('0x{0:X4}' -f $flags); Share = $share })
            }
            $off += $DescSize
        }
    }
    return @{ Ok = ($ok -and $off -eq $RawBytes.Length); End = $off; Ranges = $ranges; Diag = $diag }
}

# Fallback when the REG_RESOURCE_LIST is absent or cannot be decoded.
function Get-MemoryRangeFallback {
    $lines = @()
    try {
        $arrays = @(Get-CimInstance -ClassName Win32_PhysicalMemoryArray -ErrorAction Stop)
        if ($arrays.Count -eq 0) { '(no Win32_PhysicalMemoryArray instances)' }
        foreach ($a in $arrays) {
            $lines += ('Win32_PhysicalMemoryArray: MaxCapacity={0} KB ({1:N1} GB) devices={2} location={3}' -f $a.MaxCapacity, ($a.MaxCapacity / 1MB), $a.MemoryDevices, $a.Location)
        }
    } catch { 'Win32_PhysicalMemoryArray query failed: ' + $_.Exception.Message }
    try {
        $addrs = @(Get-CimInstance -ClassName Win32_DeviceMemoryAddress -ErrorAction Stop)
        if ($addrs.Count -eq 0) { '(no Win32_DeviceMemoryAddress instances)' }
        foreach ($r in @($addrs | Sort-Object StartingAddress)) {
            $start = [uint64]$r.StartingAddress
            $finish = [uint64]$r.EndingAddress
            $size = if ($finish -ge $start) { $finish - $start + 1 } else { 0 }
            $lines += ('start=0x{0:X16} end=0x{1:X16} size={2,9:N1} MB name={3}' -f $start, $finish, ($size / 1MB), [string]$r.Name)
        }
        if ($addrs.Count -gt 0) { $lines += ('Fallback ranges = ' + $addrs.Count) }
    } catch { 'Win32_DeviceMemoryAddress query failed: ' + $_.Exception.Message }
    return $lines
}

Run-Section '05_Memory' {
    Try-Part 'Add-Type GarnetMem' {
        Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
[StructLayout(LayoutKind.Sequential)]
public struct GarnetMemStatus {
  public uint dwLength, dwMemoryLoad;
  public ulong ullTotalPhys, ullAvailPhys, ullTotalPageFile, ullAvailPageFile, ullTotalVirtual, ullAvailVirtual, ullAvailExtendedVirtual;
}
public static class GarnetMem {
  [DllImport("kernel32.dll")] static extern bool GlobalMemoryStatusEx(ref GarnetMemStatus m);
  [DllImport("kernel32.dll")] static extern bool GetPhysicallyInstalledSystemMemory(out ulong kb);
  public static GarnetMemStatus Status() {
    GarnetMemStatus m = new GarnetMemStatus();
    m.dwLength = (uint)Marshal.SizeOf(typeof(GarnetMemStatus));
    if (!GlobalMemoryStatusEx(ref m)) throw new Exception("GlobalMemoryStatusEx failed");
    return m;
  }
  public static ulong InstalledKB() {
    ulong kb = 0;
    if (!GetPhysicallyInstalledSystemMemory(out kb)) throw new Exception("GetPhysicallyInstalledSystemMemory failed");
    return kb;
  }
}
'@ -ErrorAction Stop
        'GarnetMem compiled'
    }
    Try-Part 'GlobalMemoryStatusEx + GetPhysicallyInstalledSystemMemory' {
        $m = [GarnetMem]::Status()
        $installed = [GarnetMem]::InstalledKB()
        $reservedKB = [int64]$installed - [int64]($m.ullTotalPhys / 1KB)
        $script:S.RAM = @{
            InstalledGB = [math]::Round($installed / 1MB, 2)
            VisibleGB = [math]::Round($m.ullTotalPhys / 1GB, 2)
            AvailableGB = [math]::Round($m.ullAvailPhys / 1GB, 2)
            ReservedMB = [math]::Round($reservedKB / 1KB, 1)
        }
        $m | Format-List
        'Installed KB (GetPhysicallyInstalledSystemMemory) = ' + $installed
        ('Hardware reserved (installed - ullTotalPhys) = {0:N1} MB' -f $script:S.RAM.ReservedMB)
        ('Load={0}% Pagefile total={1:N1}GB free={2:N1}GB Virtual total={3:N1}GB free={4:N1}GB' -f $m.dwMemoryLoad, ($m.ullTotalPageFile / 1GB), ($m.ullAvailPageFile / 1GB), ($m.ullTotalVirtual / 1GB), ($m.ullAvailVirtual / 1GB))
    }
    Try-Part 'Win32_PhysicalMemory' {
        $mods = @(Get-CimInstance Win32_PhysicalMemory -ErrorAction Stop)
        $mods | Select-Object BankLabel, DeviceLocator, Manufacturer, PartNumber, Capacity, Speed, ConfiguredClockSpeed | Format-List
        'Module count = ' + $mods.Count
    }
    Try-Part 'Win32_OperatingSystem memory fields' {
        (Get-CimInstance Win32_OperatingSystem -ErrorAction Stop) | Select-Object TotalVisibleMemorySize, FreePhysicalMemory, TotalVirtualMemorySize, FreeVirtualMemory, SizeStoredInPagingFiles | Format-List
    }
    Try-Part 'REG_RESOURCE_LIST physical memory ranges (.Translated)' {
        $regValue = Get-RegBytes 'HARDWARE\RESOURCEMAP\System Resources\Physical Memory' '.Translated'
        if ($null -eq $regValue -or $null -eq $regValue.Bytes) {
            'Translated value absent or unreadable via RegQueryValueEx; using CIM fallback below.'
            $script:S.Ranges = @(Get-MemoryRangeFallback | Select-Object -First 20)
            return
        }
        $resBytes = $regValue.Bytes
        'Registry type = ' + $regValue.Type + ' (' + $regValue.TypeName + ')'
        'Value bytes = ' + $resBytes.Length
        Get-HexDump -Bytes $resBytes -Max 2048
        $candidates = @(
            @{ Size = 20; Off = 4 }, @{ Size = 24; Off = 8 }, @{ Size = 16; Off = 4 },
            @{ Size = 32; Off = 8 }, @{ Size = 24; Off = 4 }, @{ Size = 20; Off = 8 }
        )
        $best = $null
        foreach ($c in $candidates) {
            $parsed = Parse-ResourceList -RawBytes $resBytes -DescSize $c.Size -UnionOff $c.Off
            $score = 0
            if ($parsed.Ok) { $score += 1000 }
            if ($parsed.End -eq $resBytes.Length) { $score += 500 }
            $score += $parsed.Ranges.Count * 10
            ('candidate descSize={0} unionOff={1} ok={2} end={3} ranges={4} score={5}' -f $c.Size, $c.Off, $parsed.Ok, $parsed.End, $parsed.Ranges.Count, $score)
            if ($null -eq $best -or $score -gt $best.Score) { $best = @{ Score = $score; Parsed = $parsed; Size = $c.Size; Off = $c.Off } }
        }
        if ($null -eq $best) { throw 'no candidate layout' }
        ('SELECTED descSize={0} unionOff={1} exact={2}' -f $best.Size, $best.Off, $best.Parsed.Ok)
        $best.Parsed.Diag
        $sorted = @($best.Parsed.Ranges | Sort-Object Start)
        if ($sorted.Count -eq 0) {
            'No ranges decoded from REG_RESOURCE_LIST; using CIM fallback below.'
            $script:S.Ranges = @(Get-MemoryRangeFallback | Select-Object -First 20)
            return
        }
        $lines = @()
        $total = [uint64]0
        foreach ($r in $sorted) {
            $rangeEnd = [uint64]($r.Start + $r.Length - 1)
            $lines += ('start=0x{0:X16} end=0x{1:X16} size={2,9:N1} MB type={3} flags={4} share={5}' -f [uint64]$r.Start, $rangeEnd, ($r.Length / 1MB), $r.Type, $r.Flags, $r.Share)
            $total += $r.Length
        }
        $lines += ('Ranges = ' + $sorted.Count + '; total = ' + ('{0:N1}' -f ($total / 1GB)) + ' GB')
        $script:S.Ranges = @($lines | Select-Object -First 20)
        $lines
    }
    Try-Part 'REG_RESOURCE_LIST Reserved (.Translated)' {
        $regValue = Get-RegBytes 'HARDWARE\RESOURCEMAP\System Resources\Reserved' '.Translated'
        if ($null -eq $regValue -or $null -eq $regValue.Bytes) { 'Reserved value absent (not an error)'; return }
        $resBytes = $regValue.Bytes
        'Registry type = ' + $regValue.Type + ' (' + $regValue.TypeName + ')'
        'Value bytes = ' + $resBytes.Length
        Get-HexDump -Bytes $resBytes -Max 256
        $parsed = Parse-ResourceList -RawBytes $resBytes -DescSize 20 -UnionOff 4
        $parsed.Diag
        foreach ($r in @($parsed.Ranges | Sort-Object Start)) {
          ('start=0x{0:X16} size={1:N1} MB type={2}' -f [uint64]$r.Start, ($r.Length / 1MB), $r.Type)
        }
    }
}

# ------------------------------------------------------------ 06 Devices
Run-Section '06_Devices' {
    Try-Part 'Get-PnpDevice (all)' {
        $all = @(Get-PnpDevice -ErrorAction Stop)
        $script:AllDevices = $all
        # Phantom (non-present) devices are stale entries from earlier USB sessions.
        $script:PresentDevices = @($all | Where-Object { $_.Problem -ne 'CM_PROB_PHANTOM' })
        $script:S.PhantomCount = $all.Count - $script:PresentDevices.Count
        $all | Select-Object Status, Class, FriendlyName, InstanceId, Problem | Format-Table -AutoSize
        'Device count = ' + $all.Count + ' (present = ' + $script:PresentDevices.Count + '; phantom = ' + $script:S.PhantomCount + ')'
    }
    Try-Part 'Problem devices: details (phantom excluded)' {
        if ($null -eq $script:PresentDevices) { $script:PresentDevices = @(Get-PnpDevice -PresentOnly -ErrorAction Stop) }
        $problems = @($script:PresentDevices | Where-Object {
            $_.Problem -ne 'CM_PROB_NONE' -and $_.Problem -ne 'CM_PROB_PHANTOM'
        })
        $script:S.ProblemCount = $problems.Count
        'Real problem device count = ' + $problems.Count + ' (' + $script:S.PhantomCount + ' phantom hidden)'
        if ($problems.Count -eq 0) { '(no real problems; phantoms listed as count only)'; return }
        $propKeys = @('DEVPKEY_Device_HardwareIds', 'DEVPKEY_Device_CompatibleIds', 'DEVPKEY_Device_LocationPaths', 'DEVPKEY_Device_Parent', 'DEVPKEY_Device_ProblemCode')
        $pm = Get-BatchProps -Ids @($problems | Select-Object -ExpandProperty InstanceId) -Keys $propKeys
        'Batch property verification: devices=' + $problems.Count + ' entries=' + $pm.Count
        $rows = @()
        foreach ($d in ($problems | Select-Object -First 40)) {
            $instId = [string]$d.InstanceId
            $hw = @($pm[($instId + '|DEVPKEY_Device_HardwareIds')])
            $comp = @($pm[($instId + '|DEVPKEY_Device_CompatibleIds')])
            $loc = @($pm[($instId + '|DEVPKEY_Device_LocationPaths')])
            $parent = @($pm[($instId + '|DEVPKEY_Device_Parent')])
            $code = $pm[($instId + '|DEVPKEY_Device_ProblemCode')]
            $codeText = if ($null -ne $code) { '0x{0:X}' -f [uint32]$code } else { [string]$d.Problem }
            $h0 = if ($hw.Count -gt 0) { [string]$hw[0] } else { 'n/a' }
            $rows += [pscustomobject]@{
                FriendlyName = $d.FriendlyName; Class = $d.Class; Status = $d.Status
                ProblemCode = $codeText; Problem = $d.Problem; HardwareId0 = $h0
                CompatibleIdCount = $comp.Count; LocationPaths = ($loc -join '; ')
                Parent = ($parent -join '; '); InstanceId = $d.InstanceId
            }
            if ($script:S.Problems.Count -lt 25) {
                $script:S.Problems += ('{0} | class={1} | problem={2} | hwid={3} | id={4}' -f $d.FriendlyName, $d.Class, $codeText, $h0, $d.InstanceId)
            }
        }
        $rows | Format-List
    }
    Try-Part 'pnputil /enum-devices /problem /ids /relations' {
        $out = @(Get-NativeText 'pnputil.exe' @('/enum-devices', '/problem', '/ids', '/relations'))
        if ($out.Count -lt 3) { 'Fallback: pnputil /enum-devices /problem'; $out = @(Get-NativeText 'pnputil.exe' @('/enum-devices', '/problem')) }
        $out | Select-Object -First 3000
    }
    Try-Part 'ACPI devices and HardwareIds (driver matching)' {
        if ($null -eq $script:PresentDevices) { $script:PresentDevices = @(Get-PnpDevice -PresentOnly -ErrorAction Stop) }
        $acpi = @($script:PresentDevices | Where-Object { $_.InstanceId -like 'ACPI\*' })
        'ACPI device count = ' + $acpi.Count
        $am = Get-BatchProps -Ids @($acpi | Select-Object -ExpandProperty InstanceId) -Keys @('DEVPKEY_Device_HardwareIds', 'DEVPKEY_Device_CompatibleIds')
        $hwMapped = @($acpi | Where-Object { $am.ContainsKey(([string]$_.InstanceId) + '|DEVPKEY_Device_HardwareIds') }).Count
        'Batch verification: devices=' + $acpi.Count + ' hwids keys=' + $hwMapped + ' map entries=' + $am.Count
        foreach ($d in $acpi) {
            $instId = [string]$d.InstanceId
            $hw = @($am[($instId + '|DEVPKEY_Device_HardwareIds')])
            $cids = @($am[($instId + '|DEVPKEY_Device_CompatibleIds')])
            ('{0} | {1} | hwids={2} | compat={3} | id={4}' -f $d.Status, $d.FriendlyName, ($hw -join ','), ($cids -join ','), $instId)
        }
    }
    Try-Part 'Win32_PnPAllocatedResource for ACPI devices' {
        if ($null -eq $script:PresentDevices) { $script:PresentDevices = @(Get-PnpDevice -PresentOnly -ErrorAction Stop) }
        $res = @(Get-CimInstance Win32_PnPAllocatedResource -ErrorAction Stop | Select-Object -First 4000)
        $acpiIds = @($script:PresentDevices | Where-Object { $_.InstanceId -like 'ACPI\*' } | Select-Object -ExpandProperty InstanceId)
        $hit = @($res | Where-Object {
            $s = [string]$_.Dependent
            $matched = $false
            foreach ($id in $acpiIds) { if ($s -like ('*' + $id + '*')) { $matched = $true; break } }
            $matched
        })
        'Total resource associations = ' + $res.Count + '; ACPI-related = ' + $hit.Count
        $hit | Select-Object -First 800 Antecedent, Dependent | Format-List
    }
}

# ------------------------------------------------------------ 07 Drivers
Run-Section '07_Drivers' {
    Try-Part 'Win32_PnPSignedDriver' {
        Get-CimInstance Win32_PnPSignedDriver -ErrorAction Stop | Select-Object DeviceName, DriverProviderName, DriverVersion, InfName, HardWareID, IsSigned | Format-Table -AutoSize
    }
    Try-Part 'pnputil /enum-drivers' {
        Get-NativeText 'pnputil.exe' @('/enum-drivers') | Select-Object -First 4000
    }
    Try-Part 'driverquery /v /fo csv' {
        Get-NativeText 'driverquery.exe' @('/v', '/fo', 'csv') | Select-Object -First 5000
    }
}

# ------------------------------------------------------- 08 Storage / USB
Run-Section '08_Storage_USB' {
    Try-Part 'Get-Disk' { Get-Disk -ErrorAction Stop | Format-List }
    Try-Part 'Get-PhysicalDisk' { Get-PhysicalDisk -ErrorAction Stop | Format-List }
    Try-Part 'Get-Partition' { Get-Partition -ErrorAction Stop | Select-Object -First 200 DiskNumber, PartitionNumber, DriveLetter, Offset, Size, Type | Format-Table -AutoSize }
    Try-Part 'Get-Volume' { Get-Volume -ErrorAction Stop | Select-Object -First 200 DriveLetter, FileSystemLabel, FileSystem, DriveType, SizeRemaining, Size | Format-Table -AutoSize }
    Try-Part 'USB/HID/Disk/Net device tree with parents' {
        if ($null -eq $script:PresentDevices) { $script:PresentDevices = @(Get-PnpDevice -PresentOnly -ErrorAction Stop) }
        $all = @($script:PresentDevices)
        $map = @{}
        foreach ($d in $all) { $map[[string]$d.InstanceId] = $d }
        $sel = @($all | Where-Object { $_.Class -in @('USB', 'USBDevice', 'HIDClass', 'DiskDrive', 'Net') })
        'Selected devices = ' + $sel.Count
        $parents = Get-BatchProps -Ids @($all | Select-Object -ExpandProperty InstanceId) -Keys @('DEVPKEY_Device_Parent')
        foreach ($d in $sel) {
            $chain = @()
            $cur = $d
            for ($i = 0; $i -lt 10 -and $null -ne $cur; $i++) {
                $parentId = [string]$parents[([string]$cur.InstanceId + '|DEVPKEY_Device_Parent')]
                $chain += $cur.InstanceId
                if ([string]::IsNullOrEmpty($parentId)) { break }
                if (-not $map.ContainsKey($parentId)) { $chain += $parentId; break }
                $cur = $map[$parentId]
            }
            ('{0,-12} {1,-40} chain={2}' -f $d.Class, ([string]$d.FriendlyName), ($chain -join ' < '))
        }
    }
    Try-Part 'CrashControl registry' {
        Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\CrashControl' -ErrorAction Stop | Format-List *
    }
    Try-Part 'Pagefile settings' {
        $pf = @(Get-CimInstance -ClassName Win32_PageFileSetting -ErrorAction Stop)
        if ($pf.Count -eq 0) { '(no Win32_PageFileSetting instances; registry below)' } else { $pf | Format-List Name, InitialSize, MaximumSize }
        $mm = Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Memory Management' -ErrorAction SilentlyContinue
        if ($null -eq $mm) { '(Memory Management registry key unreadable)' } else { $mm | Select-Object PagingFiles, ExistingPageFiles | Format-List }
    }
    Try-Part 'volmgr events 46/49 (last 7 days)' {
        $e = @(Get-EventsOrEmpty -Filter @{ LogName = 'System'; ProviderName = 'volmgr'; Id = @(46, 49); StartTime = (Get-Date).AddDays(-7) } -Max 100)
        if ($e.Count -eq 0) { '(no events)' } else { $e | Select-Object TimeCreated, Id, LevelDisplayName, Message | Format-List }
    }
}

# ------------------------------------------------------------- 09 Network
Run-Section '09_Network' {
    Try-Part 'Get-NetAdapter' {
        $na = @(Get-NetAdapter -ErrorAction Stop)
        $script:S.NetUp = @($na | Where-Object { $_.Status -eq 'Up' } | Select-Object -ExpandProperty Name)
        $script:S.NetAdapters = @($na | ForEach-Object { [string]$_.Name + ' [' + [string]$_.Status + ']' })
        if ($na.Count -eq 0) { '(no Get-NetAdapter instances)' } else { $na | Select-Object Name, InterfaceDescription, Status, LinkSpeed, MacAddress, InterfaceIndex, ifIndex, HardwareInterface | Format-Table -AutoSize }
        'Adapters = ' + $na.Count + '; up = ' + $script:S.NetUp.Count
    }
    Try-Part 'Get-NetAdapterHardwareInfo' {
        $hw = @(Get-NetAdapterHardwareInfo -ErrorAction SilentlyContinue)
        if ($hw.Count -eq 0) { '(no Get-NetAdapterHardwareInfo instances)' } else { $hw | Format-List * }
    }
    Try-Part 'Get-NetIPConfiguration' {
        $ipcfg = @(Get-NetIPConfiguration -ErrorAction SilentlyContinue)
        if ($ipcfg.Count -eq 0) { '(no Get-NetIPConfiguration instances)' } else {
            $ipcfg | ForEach-Object {
                [pscustomobject]@{
                    InterfaceIndex = $_.InterfaceIndex
                    InterfaceAlias = $_.InterfaceAlias
                    IPv4 = (@($_.IPv4Address | ForEach-Object { $_.IPAddress }) -join ',')
                    IPv6 = (@($_.IPv6Address | ForEach-Object { $_.IPAddress }) -join ',')
                    Gateway = (@($_.IPv4DefaultGateway | ForEach-Object { $_.NextHop }) -join ',')
                    DNS = (@($_.DNSServer | ForEach-Object { $_.Name }) -join ',')
                }
            } | Format-List
        }
    }
}

# -------------------------------------------------------------- 10 Display
Run-Section '10_Display' {
    Try-Part 'Win32_VideoController' {
        Show-CimSection -ClassName 'Win32_VideoController' -Properties @('Name', 'Manufacturer', 'VideoProcessor', 'DriverVersion', 'DriverDate', 'AdapterRAM', 'CurrentHorizontalResolution', 'CurrentVerticalResolution', 'CurrentBitsPerPixel', 'CurrentRefreshRate', 'VideoModeDescription', 'PNPDeviceID')
    }
    Try-Part 'WMI monitor classes (root\wmi, often empty here)' {
        foreach ($cn in @('WmiMonitorID', 'WmiMonitorBasicDisplayParams', 'WmiMonitorBrightness')) {
            '--- ' + $cn + ' ---'
            try {
                Show-CimSection -ClassName $cn -Namespace 'root\wmi'
            } catch { 'not available: ' + $_.Exception.Message }
        }
    }
    Try-Part 'Win32_DesktopMonitor' {
        Show-CimSection -ClassName 'Win32_DesktopMonitor'
    }
    Try-Part 'EnumDisplaySettings (current + all modes)' {
        Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class GarnetDisplay {
  [StructLayout(LayoutKind.Sequential, CharSet=CharSet.Unicode)]
  public struct DEVMODE {
    [MarshalAs(UnmanagedType.ByValTStr, SizeConst=32)] public string dmDeviceName;
    public short dmSpecVersion, dmDriverVersion, dmSize, dmDriverExtra;
    public int dmFields;
    public int dmPositionX, dmPositionY, dmDisplayOrientation, dmDisplayFixedOutput;
    public short dmColor, dmDuplex, dmYResolution, dmTTOption, dmCollate;
    [MarshalAs(UnmanagedType.ByValTStr, SizeConst=32)] public string dmFormName;
    public short dmLogPixels;
    public int dmBitsPerPel, dmPelsWidth, dmPelsHeight, dmDisplayFlags, dmDisplayFrequency;
    public int dmICMMethod, dmICMIntent, dmMediaType, dmDitherType, dmReserved1, dmReserved2, dmPanningWidth, dmPanningHeight;
  }
  [DllImport("user32.dll", CharSet=CharSet.Unicode, SetLastError=true)]
  static extern bool EnumDisplaySettings(string dev, int mode, ref DEVMODE dm);
  static string Fmt(int i) {
    DEVMODE dm = new DEVMODE();
    dm.dmSize = (short)Marshal.SizeOf(typeof(DEVMODE));
    if (!EnumDisplaySettings(null, i, ref dm)) return null;
    return string.Format("mode={0} {1}x{2} bpp={3} freq={4} orientation={5} pos=({6},{7}) flags=0x{8:X8}",
      i, dm.dmPelsWidth, dm.dmPelsHeight, dm.dmBitsPerPel, dm.dmDisplayFrequency,
      dm.dmDisplayOrientation, dm.dmPositionX, dm.dmPositionY, dm.dmDisplayFlags);
  }
  public static string[] Dump() {
    var l = new System.Collections.Generic.List<string>();
    string cur = Fmt(-1);
    l.Add(cur == null ? "CURRENT: EnumDisplaySettings(-1) failed" : "CURRENT: " + cur.Substring(7));
    for (int i = 0; i < 256; i++) {
      string s = Fmt(i);
      if (s == null) break;
      l.Add(s);
    }
    return l.ToArray();
  }
}
'@ -ErrorAction Stop
        $modes = @([GarnetDisplay]::Dump())
        $modes
        $script:S.Display = [string]($modes | Select-Object -First 1)
    }
}

# --------------------------------------------------------------- 11 Power
Run-Section '11_Power' {
    Try-Part 'powercfg /a' { Get-NativeText 'powercfg.exe' @('/a') }
    Try-Part 'powercfg /list' { Get-NativeText 'powercfg.exe' @('/list') }
    Try-Part 'powercfg /q (active scheme)' { Get-NativeText 'powercfg.exe' @('/q') | Select-Object -First 1500 }
    Try-Part 'powercfg /devicequery wake_armed' { Get-NativeText 'powercfg.exe' @('/devicequery', 'wake_armed') }
    Try-Part 'powercfg /devicequery all_devices' { Get-NativeText 'powercfg.exe' @('/devicequery', 'all_devices') | Select-Object -First 2000 }
    Try-Part 'powercfg /requests (admin)' { Get-NativeText 'powercfg.exe' @('/requests') }
    Try-Part 'Win32_Battery' {
        $b = @(Get-CimInstance Win32_Battery -ErrorAction SilentlyContinue)
        if ($b.Count -eq 0) { 'No Win32_Battery instance (expected without PMIC driver)' } else { $b | Format-List }
    }
    Try-Part 'Kernel-Power events (last 7 days)' {
        $e = @(Get-EventsOrEmpty -Filter @{ LogName = 'System'; ProviderName = 'Microsoft-Windows-Kernel-Power'; StartTime = (Get-Date).AddDays(-7) } -Max 250)
        if ($e.Count -eq 0) { '(no events)' } else { $e | Select-Object TimeCreated, Id, LevelDisplayName, Message | Format-List }
    }
}

# -------------------------------------------------------------- 12 Events
Run-Section '12_Events' {
    $since = (Get-Date).AddDays(-7)
    Try-Part 'System Level 1-3, last 300' {
        $e = @(Get-EventsOrEmpty -Filter @{ LogName = 'System'; Level = @(1, 2, 3); StartTime = $since } -Max 300)
        if ($e.Count -eq 0) { '(no events)' } else { $e | Select-Object TimeCreated, Id, LevelDisplayName, ProviderName, Message | Format-List }
    }
    Try-Part 'WHEA-Logger (last 7 days)' {
        $e = @(Get-EventsOrEmpty -Filter @{ LogName = 'System'; ProviderName = 'Microsoft-Windows-WHEA-Logger'; StartTime = $since } -Max 300)
        $script:S.Whea = $e.Count
        'Count = ' + $e.Count
        if ($e.Count -eq 0) { '(no events)' } else { $e | Select-Object TimeCreated, Id, LevelDisplayName, Message | Format-List }
    }
    Try-Part 'BugCheck 1001 (last 7 days)' {
        $e = @(Get-EventsOrEmpty -Filter @{ LogName = 'System'; ProviderName = 'Microsoft-Windows-WER-SystemErrorReporting'; Id = 1001; StartTime = $since } -Max 100)
        $script:S.BugCheck = $e.Count
        'Count = ' + $e.Count
        if ($e.Count -eq 0) { '(no events)' } else { $e | Select-Object TimeCreated, Id, Message | Format-List }
    }
    Try-Part 'Kernel-Power 41/42/107/506/507 (last 7 days)' {
        $e = @(Get-EventsOrEmpty -Filter @{ LogName = 'System'; ProviderName = 'Microsoft-Windows-Kernel-Power'; Id = @(41, 42, 107, 506, 507); StartTime = $since } -Max 200)
        if ($e.Count -eq 0) { '(no events)' } else { $e | Select-Object TimeCreated, Id, LevelDisplayName, Message | Format-List }
    }
    Try-Part 'Kernel-Boot (last 7 days)' {
        $e = @(Get-EventsOrEmpty -Filter @{ LogName = 'System'; ProviderName = 'Microsoft-Windows-Kernel-Boot'; StartTime = $since } -Max 200)
        if ($e.Count -eq 0) { '(no events)' } else { $e | Select-Object TimeCreated, Id, LevelDisplayName, Message | Format-List }
    }
    Try-Part 'Diagnostics-Performance 100 boot / 200 shutdown (last 7 days)' {
        $e = @(Get-EventsOrEmpty -Filter @{ LogName = 'Microsoft-Windows-Diagnostics-Performance/Operational'; Id = @(100, 200); StartTime = $since } -Max 200)
        'Count = ' + $e.Count
        $boot = @($e | Where-Object { $_.Id -eq 100 } | Sort-Object TimeCreated -Descending | Select-Object -First 1)
        $shut = @($e | Where-Object { $_.Id -eq 200 } | Sort-Object TimeCreated -Descending | Select-Object -First 1)
        if ($boot.Count -gt 0) {
            $bootMs = $null
            $bootProps = @($boot[0].Properties | Where-Object { $_.Name -eq 'BootTime' })
            if ($bootProps.Count -gt 0) { try { $bootMs = [uint64]$bootProps[0].Value } catch { } }
            $bm = ($boot[0].Message -replace '\s+', ' ')
            if ($null -eq $bootMs) {
                $m = [regex]::Match($bm, 'Boot\s+Duration\s*:\s*(\d+)\s*ms')
                if ($m.Success) { $bootMs = [uint64]$m.Groups[1].Value }
            }
            $script:S.BootPerf = ('Id100 at ' + [string]$boot[0].TimeCreated + ' | BootTime=' + [string]$bootMs + 'ms | ' + $bm.Substring(0, [Math]::Min(160, $bm.Length)))
        }
        if ($shut.Count -gt 0) {
            $sm = ($shut[0].Message -replace '\s+', ' ')
            $shutMs = @([regex]::Matches($sm, '(\d+)\s*ms') | ForEach-Object { $_.Groups[1].Value + 'ms' })
            $script:S.Shutdown = ([string]$shut[0].TimeCreated) + ' | ms=' + ($shutMs -join ',') + ' | ' + $sm.Substring(0, [Math]::Min(180, $sm.Length))
        }
        if ($e.Count -eq 0) { '(no events)' } else { $e | Select-Object TimeCreated, Id, LevelDisplayName, Message | Format-List }
    }
    Try-Part 'Kernel-General 12/13 (boot/shutdown timestamps)' {
        $e = @(Get-EventsOrEmpty -Filter @{ LogName = 'System'; ProviderName = 'Microsoft-Windows-Kernel-General'; Id = @(12, 13); StartTime = $since } -Max 100)
        'Count = ' + $e.Count
        if ($e.Count -eq 0) { '(no events)' }
        $starts = @($e | Where-Object { $_.Id -eq 12 } | Sort-Object TimeCreated -Descending)
        $stops = @($e | Where-Object { $_.Id -eq 13 } | Sort-Object TimeCreated -Descending)
        if ($starts.Count -gt 0) {
            $startTime = Get-EventDataTime $starts[0]
            $script:S.BootKernelStart = [string]$startTime + ' (eventId=12)'
            $prev = @($stops | Where-Object { (Get-EventDataTime $_) -lt $startTime } | Select-Object -First 1)
            if ($prev.Count -gt 0) {
                $prevTime = Get-EventDataTime $prev[0]
                $script:S.BootPrevShutdown = [string]$prevTime + ' (eventId=13)'
                $script:S.BootDurationMs = [math]::Round(($startTime - $prevTime).TotalMilliseconds, 0)
            }
        }
        if ($e.Count -gt 0) { $e | Select-Object TimeCreated, Id, LevelDisplayName, Message | Format-List }
    }
    Try-Part 'Application Level 1-2, last 100' {
        $e = @(Get-EventsOrEmpty -Filter @{ LogName = 'Application'; Level = @(1, 2); StartTime = $since } -Max 100)
        if ($e.Count -eq 0) { '(no events)' } else { $e | Select-Object TimeCreated, Id, LevelDisplayName, ProviderName, Message | Format-List }
    }
    Try-Part 'Minidump folder listing (names/sizes/dates only)' {
        $d = 'C:\Windows\Minidump'
        if (Test-Path -LiteralPath $d) {
            Get-ChildItem -LiteralPath $d -File -ErrorAction SilentlyContinue | Select-Object Name, Length, LastWriteTime | Format-Table -AutoSize
        } else { 'No C:\Windows\Minidump folder' }
        $mem = Get-Item -LiteralPath 'C:\Windows\MEMORY.DMP' -ErrorAction SilentlyContinue
        if ($mem) { $mem | Select-Object FullName, Length, LastWriteTime | Format-List } else { 'No C:\Windows\MEMORY.DMP' }
    }
}

# --------------------------------------------------- 13 Services / perf
Run-Section '13_Services_Perf' {
    Try-Part 'Running services' {
        Get-Service -ErrorAction Stop | Where-Object { $_.Status -eq 'Running' } | Select-Object Name, DisplayName, StartType | Format-Table -AutoSize
    }
    Try-Part 'Automatic services not running' {
        Get-Service -ErrorAction Stop | Where-Object { $_.StartType -eq 'Automatic' -and $_.Status -ne 'Running' } | Select-Object Name, DisplayName, Status | Format-Table -AutoSize
    }
    Try-Part 'Top 15 processes by CPU' {
        Get-Process -ErrorAction SilentlyContinue | Where-Object { $null -ne $_.CPU } | Sort-Object CPU -Descending | Select-Object -First 15 ProcessName, Id, CPU, WorkingSet64 | Format-Table -AutoSize
    }
    Try-Part 'Top 15 processes by WorkingSet64' {
        Get-Process -ErrorAction SilentlyContinue | Sort-Object WorkingSet64 -Descending | Select-Object -First 15 ProcessName, Id, WorkingSet64, CPU | Format-Table -AutoSize
    }
    Try-Part 'Counter: \\Processor(*)\% Processor Time' {
        Get-Counter -Counter '\Processor(*)\% Processor Time' -SampleInterval 1 -MaxSamples 1 -ErrorAction Stop | Select-Object -ExpandProperty CounterSamples | Select-Object Path, CookedValue | Format-Table -AutoSize
    }
    Try-Part 'Counter: \\Processor Information(*)\% Processor Performance' {
        Get-Counter -Counter '\Processor Information(*)\% Processor Performance' -SampleInterval 1 -MaxSamples 1 -ErrorAction Stop | Select-Object -ExpandProperty CounterSamples | Select-Object Path, CookedValue | Format-Table -AutoSize
    }
    Try-Part 'Counter: \\Processor Information(*)\Processor Frequency' {
        Get-Counter -Counter '\Processor Information(*)\Processor Frequency' -SampleInterval 1 -MaxSamples 1 -ErrorAction Stop | Select-Object -ExpandProperty CounterSamples | Select-Object Path, CookedValue | Format-Table -AutoSize
    }
}

# ------------------------------------------------------------- 00 Summary
Write-Log 'BEGIN 00_SUMMARY'
$summary = New-Object 'System.Collections.Generic.List[string]'
$add = { param([string]$TextLine) $summary.Add($TextLine) }
& $add 'PRIVATE - serials, MACs, user names, firmware data. Do NOT upload publicly.'
& $add ('garnet_collect summary - ' + $script:Stamp)
& $add ('Host: ' + $env:COMPUTERNAME + '  Elevated: ' + $script:IsAdmin)
$os = $script:S.OS
if ($os) {
    & $add ('OS: ' + $os.Caption + ' | ' + $os.Version + ' | build ' + $os.BuildNumber + ' | ' + $os.OSArchitecture)
} elseif ($script:S.OS -eq $null) { & $add 'OS: n/a (see 01_OS)' }
& $add ('Last boot: ' + $script:S.LastBoot + '  Uptime: ' + $script:S.Uptime)
& $add ('Secure Boot: ' + $script:S.SecureBoot)
if ($script:S.BIOS) {
    $b = $script:S.BIOS
    & $add ('Firmware: ' + $b.Manufacturer + ' | ' + $b.SMBIOSBIOSVersion + ' | ' + $b.Version + ' | ' + $b.ReleaseDate)
} else { & $add 'Firmware: n/a' }
if ($script:S.Board) {
    & $add ('Board: ' + $script:S.Board.Manufacturer + ' | ' + $script:S.Board.Product + ' | ' + $script:S.Board.Version)
} else { & $add 'Board: n/a' }
if ($script:S.CPUs.Count -gt 0) {
    & $add ('CPU: ' + $script:S.CPUs.Count + ' socket(s): ' + ((@($script:S.CPUs) -join ' / ')))
} else { & $add 'CPU: n/a' }
if ($script:S.RAM.Count -gt 0) {
    & $add ('RAM: installed ' + $script:S.RAM.InstalledGB + ' GB | visible ' + $script:S.RAM.VisibleGB + ' GB | available ' + $script:S.RAM.AvailableGB + ' GB | hardware reserved ' + $script:S.RAM.ReservedMB + ' MB')
} else { & $add 'RAM: n/a' }
& $add ('ACPI tables (' + $script:S.Acpi.Count + ' shown):')
if ($script:S.Acpi.Count -eq 0) { & $add '  n/a' } else { foreach ($acpiLine in $script:S.Acpi) { & $add ('  ' + $acpiLine) } }
& $add ('Physical memory ranges used by Windows (' + $script:S.Ranges.Count + ' shown):')
if ($script:S.Ranges.Count -eq 0) { & $add '  n/a' } else { foreach ($rangeLine in $script:S.Ranges) { & $add ('  ' + $rangeLine) } }
& $add ('Problem devices (' + $script:S.ProblemCount + ' real, ' + $script:S.PhantomCount + ' phantom hidden):')
if ($script:S.Problems.Count -eq 0) {
    & $add ('  none (' + $script:S.PhantomCount + ' phantom hidden)')
} else { foreach ($problemLine in $script:S.Problems) { & $add ('  ' + $problemLine) } }
& $add ('Events 7d: WHEA=' + [string]$script:S.Whea + ' BugCheck=' + [string]$script:S.BugCheck)
$bootLines = @()
if ($script:S.BootPerf -ne 'n/a') { $bootLines += $script:S.BootPerf }
if ($script:S.BootKernelStart -ne 'n/a') {
    $bootLines += ('Kernel-General 12 start=' + $script:S.BootKernelStart + ' prevShutdown=' + $script:S.BootPrevShutdown)
}
if ($script:S.BootDurationMs -ne 'n/a') { $bootLines += ('bootDuration=' + $script:S.BootDurationMs + 'ms') }
if ($bootLines.Count -gt 0) { & $add ('Last boot event : ' + ($bootLines -join ' | ')) } else { & $add 'Last boot event : n/a (see 12_Events)' }
& $add ('Last shutdown   : ' + $script:S.Shutdown)
& $add ('Display: ' + $script:S.Display)
if ($script:S.NetUp.Count -gt 0) {
    & $add ('Network up: ' + ($script:S.NetUp -join ', '))
} elseif ($script:S.NetAdapters.Count -gt 0) {
    & $add ('Network up: none (adapters present: ' + ($script:S.NetAdapters -join ', ') + ')')
} else {
    & $add 'Network up: none (no Get-NetAdapter instances)'
}
$elapsed = (Get-Date) - $script:Started
& $add ('Collection time: {0:N1}s' -f $elapsed.TotalSeconds)
& $add ('Files: ' + $script:OutDir)
$summaryPath = Join-Path $script:OutDir '00_SUMMARY.txt'
$summary | Out-File -FilePath $summaryPath -Encoding ascii -Width 4096
Write-Log 'END   00_SUMMARY'

$script:LogLines.Add(('{0} TOTAL {1:N1}s' -f (Get-Date -Format 'HH:mm:ss'), $elapsed.TotalSeconds))
$logPath = Join-Path $script:OutDir '_log.txt'
$script:LogLines | Out-File -FilePath $logPath -Encoding ascii -Width 4096

$zipPath = Join-Path $script:Desktop ('garnet_collect_' + $script:Stamp + '.zip')
try {
    Compress-Archive -Path (Join-Path $script:OutDir '*') -DestinationPath $zipPath -Force -ErrorAction Stop
    Write-Log ('ZIP OK ' + $zipPath)
} catch {
    Write-Log ('ZIP FAILED: ' + $_.Exception.Message)
}
Write-Host ''
Write-Host ('ZIP: ' + $zipPath)
Write-Host 'Copy 00_SUMMARY.txt into the chat'
