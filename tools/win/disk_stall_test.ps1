# Per-disk write latency test (owner: docs/informes/WIN_DISK_STALLS.md). Never partitions or formats.
# Results go to stdout only, so logging adds no writes to the system disk.
#   -Mode List                          disks, partitions, USB driver (read-only)
#   -Mode Watch -Seconds 600            1 s latency of every physical disk; run in a second SSH session
#   -Mode Write -Letter E -MB 8192      1 MiB sequential, then 4 KiB random, both write-through; file deleted at the end
#   -Mode Events -From <datetime>       storage stall events since then (read-only)
param([Parameter(Mandatory)][ValidateSet('List', 'Watch', 'Write', 'Events')][string]$Mode,
    [ValidatePattern('^[A-Za-z]$')][string]$Letter, [ValidateRange(64, 65536)][int]$MB = 8192,
    [ValidateRange(1, 7200)][int]$Seconds = 120, [datetime]$From = (Get-Date).AddHours(-1))
$ErrorActionPreference = 'Stop'
[Threading.Thread]::CurrentThread.CurrentCulture = [Globalization.CultureInfo]::InvariantCulture

if ($Mode -eq 'List') {
    'boot {0:s} now {1:s}' -f (Get-CimInstance Win32_OperatingSystem).LastBootUpTime, (Get-Date)
    Get-Disk | Sort-Object Number | Format-Table Number, FriendlyName, BusType, Size, PartitionStyle, IsBoot, IsSystem, HealthStatus -AutoSize | Out-String -Width 200
    Get-Partition -EA SilentlyContinue | Format-Table DiskNumber, PartitionNumber, DriveLetter, Type, Size -AutoSize | Out-String -Width 200
    Get-Volume | Format-Table DriveLetter, FileSystem, FileSystemLabel, Size, SizeRemaining -AutoSize | Out-String -Width 200
    Get-CimInstance Win32_PnPEntity | Where-Object { $_.Service -in 'USBSTOR', 'UASPStor', 'disk', 'stornvme' } |
        Format-Table Name, Service, PNPDeviceID, ConfigManagerErrorCode -AutoSize | Out-String -Width 250
    return
}
if ($Mode -eq 'Events') {
    foreach ($q in @{LogName = 'Microsoft-Windows-Ntfs/Operational'; Id = 147; StartTime = $From },
        @{LogName = 'System'; Level = 1, 2, 3; StartTime = $From }) {
        "## $($q.LogName)"
        try { $ev = @(Get-WinEvent -FilterHashtable $q) } catch { "none or unreadable: $($_.Exception.Message)"; continue }
        "count $($ev.Count)"
        $ev | Sort-Object TimeCreated | ForEach-Object { '{0:HH:mm:ss} {1} {2} {3}' -f $_.TimeCreated, $_.ProviderName, $_.Id, ("$($_.Message)" -replace '\s+', ' ') }
    }
    return
}

# Keep the phone awake only while this process lives.
$k = Add-Type -PassThru -Name P -Namespace W -MemberDefinition '[DllImport("kernel32.dll")] public static extern uint SetThreadExecutionState(uint f);'
if ($k::SetThreadExecutionState([uint32]2147483651) -eq 0) { 'WARN keep-awake refused' }

if ($Mode -eq 'Watch') {
    '# time instance sec/transfer queue write-B/s'
    Get-Counter '\PhysicalDisk(*)\Avg. Disk sec/Transfer', '\PhysicalDisk(*)\Current Disk Queue Length', '\PhysicalDisk(*)\Disk Write Bytes/sec' -SampleInterval 1 -MaxSamples $Seconds -EA Continue |
        ForEach-Object { $t = $_.Timestamp
            $_.CounterSamples | Where-Object InstanceName -ne '_total' | Group-Object InstanceName | ForEach-Object {
                '{0:HH:mm:ss} {1} {2}' -f $t, ($_.Name -replace ' ', '_'), (($_.Group | ForEach-Object { $_.CookedValue.ToString('0.0000') }) -join ' ') } }
    return
}

if (-not $Letter) { throw 'Write needs -Letter' }
$disk = Get-Partition -DriveLetter $Letter | Get-Disk
$free = (Get-Volume -DriveLetter $Letter).SizeRemaining
'target {0}: disk {1} "{2}" {3} bytes, free {4}' -f $Letter, $disk.Number, $disk.FriendlyName, $disk.Size, $free
if ($free -lt ([long]$MB + 5120) * 1MB) { throw 'not enough free space (file + 5 GiB)' }
$path = "${Letter}:\garnet_stall_test.bin"
if (Test-Path $path) { throw "$path already exists" }

function Report($name, $lat, $bytes, $sec, $slow) {
    $s = $lat.ToArray(); [Array]::Sort($s); $n = $s.Length
    '{0}: n={1} MB/s={2:n1} ms median={3:n2} p99={4:n2} max={5:n1} over1s={6}' -f $name, $n, ($bytes / 1MB / $sec), $s[[int][Math]::Floor(.5 * ($n - 1))], $s[[int][Math]::Floor(.99 * ($n - 1))], $s[$n - 1], $slow.Count
    $slow | Select-Object -First 100
}
$rnd = New-Object Random 1
$sw = New-Object Diagnostics.Stopwatch
$fs = New-Object IO.FileStream($path, [IO.FileMode]::CreateNew, [IO.FileAccess]::ReadWrite, [IO.FileShare]::None, 4096, [IO.FileOptions]::WriteThrough)
try {
    foreach ($phase in 'seq1M', 'rand4K') {
        $buf = New-Object byte[] $(if ($phase -eq 'seq1M') { 1MB } else { 4096 }); $rnd.NextBytes($buf)
        $lat = New-Object 'Collections.Generic.List[double]'; $slow = New-Object 'Collections.Generic.List[string]'
        '{0:HH:mm:ss} start {1}' -f (Get-Date), $phase
        $all = [Diagnostics.Stopwatch]::StartNew(); $i = 0
        while ($(if ($phase -eq 'seq1M') { $i -lt $MB } else { $all.Elapsed.TotalSeconds -lt $Seconds })) {
            if ($phase -eq 'rand4K') { [void]$fs.Seek([long]$rnd.Next(0, $MB * 256) * 4096, 'Begin') }
            $sw.Restart(); $fs.Write($buf, 0, $buf.Length); $fs.Flush(); $ms = $sw.Elapsed.TotalMilliseconds
            $lat.Add($ms); $i++
            if ($ms -gt 1000) { $slow.Add(('  slow {0:HH:mm:ss} #{1} {2:n0} ms' -f (Get-Date), $i, $ms)) }
            if ($phase -eq 'seq1M' -and $i % 1024 -eq 0) { '{0:HH:mm:ss} {1} MiB' -f (Get-Date), $i }
        }
        Report $phase $lat ([long]$i * $buf.Length) $all.Elapsed.TotalSeconds $slow
    }
} finally { $fs.Dispose(); Remove-Item $path -Force; "deleted: $(-not (Test-Path $path))" }
