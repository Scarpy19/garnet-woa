# G79 shutdown-latency tracer. Run elevated on the phone.
#   -Arm    : boot ETW autologger 'GarnetShutdown' (boot -> shutdown, flushed at shutdown),
#             FileMax=5 (Windows writes shutdown.etl.NNNN each boot, keeps last 5),
#             set VerboseStatus=1, optionally start a live session now.
#   -Read   : pick newest rotated ETL ending at previous shutdown (Kernel-General 13 near trace
#             end), tracerpt it to CSV/XML in C:\garnet, print a compact timeline
#             (gaps >2 s, slowest service stops / PnP device spans, power events).
#   -Disarm : remove autologger + live session, restore VerboseStatus from the backup JSON.
# Example: powershell -NoProfile -ExecutionPolicy Bypass -File C:\garnet\shutdown_trace.ps1 -Arm
# Read:    ... -Read            (or -Read -Path C:\garnet\shutdown-20261208-123456.etl)
[CmdletBinding()]
param(
    [switch]$Arm,
    [switch]$Read,
    [switch]$Disarm,
    [string]$Path,
    [switch]$NoLive
)
$ErrorActionPreference = 'Stop'
$dir       = 'C:\garnet'
$name      = 'GarnetShutdown'
$liveName  = 'GarnetShutdownLive'
$etl       = Join-Path $dir 'shutdown.etl'
$liveEtl   = Join-Path $dir 'shutdown-live.etl'
$backup    = Join-Path $dir 'shutdown_trace_backup.json'
$regBase   = "HKLM:\SYSTEM\CurrentControlSet\Control\WMI\Autologger\$name"
$polKey    = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System'
$sessionId = '{7a1d2c3e-5f60-4b78-9a0b-1c2d3e4f5061}'

# GUIDs verified with `logman query providers` on G79 (20261208), except qcwlan WPP which is
# only registered while the driver is loaded -> taken from prepare_gap_test.ps1.
$providers = @(
    @{ n = 'SCM';            g = '{555908d1-a6d7-4695-8e1e-26931d2012f4}'; lvl = 4 }
    @{ n = 'Kernel-PnP';     g = '{9c205a39-1250-487d-abd7-e831c6290539}'; lvl = 4 }
    @{ n = 'Kernel-Power';   g = '{331c3b3a-2005-44c2-ac5e-77220c37d6b4}'; lvl = 4 }
    @{ n = 'Winlogon';       g = '{dbe9b383-7cf3-4331-91cc-a3cb16a3b538}'; lvl = 5 }
    @{ n = 'Wininit';        g = '{206f6dea-d3c5-4d10-bc72-989f03c8b84b}'; lvl = 4 }
    @{ n = 'SMSS';           g = '{43e63da5-41d1-4fbf-aded-1bbed98fdd1d}'; lvl = 5 }
    @{ n = 'WLAN-AutoConfig';g = '{9580d7dd-0379-4658-9870-d5be7d52d6de}'; lvl = 4 }
    @{ n = 'NDIS';           g = '{cdead503-17f5-4a3e-b7ae-df8cc2902eb9}'; lvl = 4 }
    @{ n = 'qcwlan-WPP';     g = '{bb6f5b93-635c-47be-816f-e895e77064a8}'; lvl = 4 }
    @{ n = 'Kernel-General'; g = '{a68ca8b7-004f-d7b6-a698-07e2de0f1f5d}'; lvl = 4 }
)

function Start-Autologger {
    if (-not (Test-Path $dir)) { New-Item $dir -ItemType Directory -Force | Out-Null }
    # FileMax let Windows name each boot's file shutdown.etl.NNNN and keep the last 5;
    # no manual rotation. Do not wipe the key: FileCounter is managed by ETW.
    # Backup VerboseStatus once (keep the first/original value across repeated -Arm).
    if (-not (Test-Path $backup)) {
        $v = (Get-ItemProperty $polKey -Name VerboseStatus -ErrorAction SilentlyContinue).VerboseStatus
        [ordered]@{ VerboseStatus = @{ Exists = ($null -ne $v); Value = $v }; ArmedAt = (Get-Date).ToString('s') } |
            ConvertTo-Json -Depth 4 | Set-Content $backup -Encoding UTF8
    }
    New-ItemProperty $polKey -Name VerboseStatus -PropertyType DWord -Value 1 -Force | Out-Null

    New-Item $regBase -Force | Out-Null
    $vals = [ordered]@{
        Start         = 1            # boot autologger
        Guid          = $sessionId
        FileName      = $etl
        # Circular (2), not sequential (1): at the measured ~7.7 MB/min a 192 MB
        # sequential file fills in ~25 min and stops before shutdown. Circular keeps the
        # most recent 192 MB, which always contains the shutdown phase, and flushes at stop.
        # FileMax with circular is supported (only NEWFILE is incompatible): ETW starts a
        # numbered file each boot, keeps the last 5, and still wraps within each 192 MB file.
        LogFileMode   = 2
        MaxFileSize   = 192          # MB cap
        FileMax       = 5            # boots retained (max 16); ETW manages FileCounter
        BufferSize    = 64
        MaximumBuffers= 64
        FlushTimer    = 1            # flush every second -> little loss at shutdown
    }
    foreach ($k in $vals.Keys) {
        $t = if ($k -in 'Guid', 'FileName') { 'String' } else { 'DWord' }
        New-ItemProperty $regBase -Name $k -PropertyType $t -Value $vals[$k] -Force | Out-Null
    }
    foreach ($p in $providers) {
        $pk = Join-Path $regBase $p.g
        New-Item $pk -Force | Out-Null
        New-ItemProperty $pk -Name Enabled -PropertyType DWord -Value 1 -Force | Out-Null
        New-ItemProperty $pk -Name EnableLevel -PropertyType DWord -Value $p.lvl -Force | Out-Null
        New-ItemProperty $pk -Name MatchAnyKeyword -PropertyType QWord -Value ([long]-1) -Force | Out-Null
    }
    "Autologger '$name' armed -> $etl (Start=1, circular 192 MB, FileMax=5, $($providers.Count) providers)"
    "VerboseStatus=1 (backup: $backup)"
}

function Start-Live {
    & logman stop $liveName -ets *> $null
    # -ets accepts one -p per command: start with the first, add the rest via update.
    $first = $providers[0]
    & logman start $liveName -ets -o $liveEtl -f bincirc -ft 1 -max 256 -bs 64 -nb 64 `
        -p $first.g 0xffffffffffffffff $first.lvl *> $null
    if ($LASTEXITCODE -ne 0) { throw 'logman start failed' }
    $skipped = @()
    foreach ($p in $providers | Select-Object -Skip 1) {
        & logman update trace $liveName -p $p.g 0xffffffffffffffff $p.lvl -ets *> $null
        if ($LASTEXITCODE -ne 0) { $skipped += $p.n }   # e.g. qcwlan WPP already enabled elsewhere
    }
    "Live session '$liveName' started -> $liveEtl" + $(if ($skipped) { " (skipped: $($skipped -join ', '))" } else { '' })
    # A -ets session is global: survives this ssh shell. File tail after ETW teardown is lost;
    # the boot autologger is the authoritative boot->shutdown capture.
}

function Test-Armed {
    $k = Get-ItemProperty $regBase -ErrorAction SilentlyContinue
    if ($k) {
        "Registry: Start=$($k.Start) FileName=$($k.FileName) LogFileMode=$($k.LogFileMode) MaxFileSize=$($k.MaxFileSize) FileMax=$($k.FileMax) FileCounter=$($k.FileCounter) Status=$($k.Status)"
        $subs = Get-ChildItem $regBase | Select-Object -ExpandProperty PSChildName
        $pnames = @($providers | Where-Object { $subs -contains $_.g } | ForEach-Object n)
        "Providers: $($subs.Count) -> $($pnames -join ', ')"
    } else { "Registry: $regBase MISSING" }
    $s = & logman query $liveName -ets 2>$null
    if ($LASTEXITCODE -eq 0) { "Live: '$liveName' running" } else { "Live: '$liveName' not running" }
    $vs = (Get-ItemProperty $polKey -Name VerboseStatus -ErrorAction SilentlyContinue).VerboseStatus
    "VerboseStatus: $vs"
}

function Stop-Armed {
    Remove-Item $regBase -Recurse -ErrorAction SilentlyContinue
    & logman stop $liveName -ets *> $null
    if (Test-Path $backup) {
        $b = Get-Content $backup -Raw | ConvertFrom-Json
        if ($b.VerboseStatus.Exists) {
            New-ItemProperty $polKey -Name VerboseStatus -PropertyType DWord -Value $b.VerboseStatus.Value -Force | Out-Null
            "VerboseStatus restored to $($b.VerboseStatus.Value)"
        } else {
            Remove-ItemProperty $polKey -Name VerboseStatus -ErrorAction SilentlyContinue
            'VerboseStatus removed (was not set before arming)'
        }
    } else {
        "No backup JSON; leaving VerboseStatus untouched"
    }
    'Autologger removed, live session stopped.'
}

# ---------------------------------------------------------------- -Read
$deviceRe = '^(USB|PCI|ACPI|SWD|ROOT|BTH|SD|DISPLAY|HDAUDIO|WPD)\\'
# tracerpt XML often carries only Provider Guid; map the ones we arm.
$guidNames = @{}
foreach ($p in $providers) { $guidNames[$p.g.ToLower()] = $p.n }
$guidNames['{555908d1-a6d7-4695-8e1e-26931d2012f4}'] = 'SCM'
$guidNames['{9e814aad-3204-11d2-9a82-006008a86939}'] = 'EventTrace'
$guidNames['{43e63da5-41d1-4fbf-aded-1bbed98fdd1d}'] = 'SMSS'
function Get-Detail($ev) {
    if ($ev.prov -eq 'Service Control Manager' -and $ev.data.Count -ge 2) {
        return "$($ev.data[0]) $($ev.data[1])"
    }
    foreach ($k in 'ServiceName', 'DeviceInstanceId', 'DeviceInstance', 'DeviceName', 'DriverName', 'InstanceName', 'TargetInstance', 'param1') {
        $d = $ev.data | Where-Object { $_.name -eq $k -and $_.value } | Select-Object -First 1
        if ($d) { return $d.value }
    }
    $v = $ev.data | Where-Object value | Select-Object -First 1 -ExpandProperty value
    if ($v) { if ($v.Length -gt 90) { $v = $v.Substring(0, 90) } ; return $v }
    ''
}
function Get-TraceEvents([string]$xmlPath) {
    [xml]$doc = Get-Content $xmlPath -Raw
    $evts = foreach ($e in $doc.SelectNodes('//*[local-name()="Event"]')) {
        $sys = $e.SelectSingleNode('*[local-name()="System"]')
        $provNode = $sys.SelectSingleNode('*[local-name()="Provider"]')
        $guid = $provNode.GetAttribute('Guid').ToLower()
        if ($guid -eq '{9e814aad-3204-11d2-9a82-006008a86939}') { continue }   # trace header/metadata
        $pname = $provNode.GetAttribute('Name')
        if (-not $pname) { $pname = if ($guidNames.ContainsKey($guid)) { $guidNames[$guid] } else { $guid.Substring(1, 8) } }
        $tc = $sys.SelectSingleNode('*[local-name()="TimeCreated"]').GetAttribute('SystemTime')
        $t = [datetime]::Parse($tc, [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::RoundtripKind)
        if ($t.Kind -eq 'Utc') { $t = $t.ToLocalTime() }
        $data = foreach ($d in $e.SelectNodes('*[local-name()="EventData"]/*[local-name()="Data"]')) {
            [pscustomobject]@{ name = $d.GetAttribute('Name'); value = $d.InnerText }
        }
        $o = [pscustomobject]@{
            t    = $t
            prov = $pname
            id   = [int]$sys.SelectSingleNode('*[local-name()="EventID"]').InnerText
            task = $sys.SelectSingleNode('*[local-name()="Task"]').InnerText
            lvl  = $sys.SelectSingleNode('*[local-name()="Level"]').InnerText
            data = @($data)
        }
        $o | Add-Member -NotePropertyName detail -NotePropertyValue (Get-Detail $o) -PassThru
    }
    return @($evts | Sort-Object t)
}
function Test-ShutdownTail($evts) {
    # Previous boot's file: last events end at OS shutdown (Kernel-General 13), not at boot.
    if (-not $evts -or $evts.Count -eq 0) { return $false }
    $k13 = $evts | Where-Object { $_.id -eq 13 -and $_.prov -in 'Kernel-General', 'Microsoft-Windows-Kernel-General' } | Select-Object -Last 1
    if (-not $k13) { return $false }
    return (($evts[-1].t - $k13.t).TotalSeconds -le 30)
}
function Find-ShutdownTrace {
    $cands = @()
    $cands += Get-ChildItem -LiteralPath $dir -Filter 'shutdown.etl.*' -File -ErrorAction SilentlyContinue
    $cands += Get-ChildItem -LiteralPath $dir -Filter 'shutdown-*.etl' -File -ErrorAction SilentlyContinue |
        Where-Object { $_.FullName -ne $liveEtl }
    if (Test-Path $etl) { $cands += Get-Item -LiteralPath $etl }
    $cands = @($cands | Sort-Object LastWriteTime -Descending)
    $tmpXml = Join-Path $dir "shutdown_select_$((Get-Date).ToString('yyyyMMdd-HHmmss')).xml"
    try {
        foreach ($f in $cands) {
            Remove-Item $tmpXml -Force -ErrorAction SilentlyContinue
            & tracerpt $f.FullName -o $tmpXml -of XML -y | Out-Null
            if (-not (Test-Path $tmpXml)) { continue }
            $evts = Get-TraceEvents $tmpXml
            if (Test-ShutdownTail $evts) { return $f.FullName }
        }
    } finally { Remove-Item $tmpXml -Force -ErrorAction SilentlyContinue }
    # No KG13 in any file (old traces): newest non-live ETL, then live session.
    $fallback = $cands | Select-Object -First 1
    if ($fallback) { return $fallback.FullName }
    if (Test-Path $liveEtl) { return $liveEtl }
    return $null
}
function Read-Trace([string]$file) {
    if (-not (Test-Path $file)) { throw "No ETL found: $file" }
    if (-not (Test-Path $dir)) { New-Item $dir -ItemType Directory -Force | Out-Null }
    $ts = Get-Date -Format 'yyyyMMdd-HHmmss'
    $csv = Join-Path $dir "shutdown_trace_$ts.csv"
    $xmlPath = Join-Path $dir "shutdown_trace_$ts.xml"
    & tracerpt $file -o $csv -of CSV -y | Out-Null
    & tracerpt $file -o $xmlPath -of XML -y | Out-Null
    if (-not (Test-Path $xmlPath)) { throw 'tracerpt failed' }
    "ETL: $file  ($([math]::Round((Get-Item $file).Length / 1MB, 1)) MB)"
    "CSV: $csv"
    $evts = Get-TraceEvents $xmlPath
    if ($evts.Count -eq 0) { 'No events in ETL'; return }
    $end = $evts[-1].t
    # Shutdown window: last dense cluster ending at trace end (trace is flushed at shutdown).
    $start = $evts[-1].t
    for ($i = $evts.Count - 1; $i -gt 0; $i--) {
        if (($evts[$i].t - $evts[$i - 1].t).TotalSeconds -gt 180) { break }
        $start = $evts[$i - 1].t
    }
    $win = @($evts | Where-Object { $_.t -ge $start -and $_.t -le $end })
    $k13 = $win | Where-Object { $_.id -eq 13 -and $_.prov -in 'Kernel-General', 'Microsoft-Windows-Kernel-General' } | Select-Object -First 1
    $elog = $win | Where-Object { $_.prov -eq 'Service Control Manager' -and $_.id -eq 7036 -and $_.detail -match '^EventLog stopped' } | Select-Object -First 1
    ''
    "Window: $($start.ToString('HH:mm:ss.fff')) -> $($end.ToString('HH:mm:ss.fff'))  ($([math]::Round(($end - $start).TotalSeconds, 1)) s, $($win.Count) events)"
    if ($k13) { "Kernel-General 13 (OS shutdown): $($k13.t.ToString('HH:mm:ss.fff'))" }
    if ($elog) { "EventLog service stopped (6006): $($elog.t.ToString('HH:mm:ss.fff'))" }
    ''
    # Gaps > 2 s.
    'GAPS > 2 s:'
    $gaps = for ($i = 1; $i -lt $win.Count; $i++) {
        $g = ($win[$i].t - $win[$i - 1].t).TotalSeconds
        if ($g -gt 2) {
            [pscustomobject]@{ g = $g; before = $win[$i - 1]; after = $win[$i] }
        }
    }
    if (-not $gaps) { '  none' }
    foreach ($x in ($gaps | Sort-Object g -Descending | Select-Object -First 40)) {
        '  {0,6:N1}s  {1} {2} {3} [{4}] -> {5} {6} {7} [{8}]' -f $x.g,
            $x.before.t.ToString('HH:mm:ss.fff'), $x.before.prov, $x.before.id, $x.before.detail,
            $x.after.t.ToString('HH:mm:ss.fff'), $x.after.prov, $x.after.id, $x.after.detail
    }
    ''
    # Condensed timeline: consecutive same provider+id coalesced, gaps shown inline.
    'TIMELINE:'
    $lines = 0
    $i = 0
    while ($i -lt $win.Count -and $lines -lt 120) {
        $j = $i
        while ($j + 1 -lt $win.Count -and $win[$j + 1].prov -eq $win[$i].prov -and
               $win[$j + 1].id -eq $win[$i].id -and ($win[$j + 1].t - $win[$j].t).TotalSeconds -le 1) { $j++ }
        $gap = if ($i -gt 0) { ($win[$i].t - $win[$i - 1].t).TotalSeconds } else { 0 }
        if ($gap -gt 2) { '  ---- GAP {0:N1}s ----' -f $gap }
        $n = $j - $i + 1
        '  {0} {1,-28} {2,5} x{3,-2} {4}' -f $win[$i].t.ToString('HH:mm:ss.fff'), $win[$i].prov, $win[$i].id, $n,
            ($win[$i].detail -replace '\s+', ' ')
        $i = $j + 1
        $lines++
    }
    if ($i -lt $win.Count) { "  ... $($win.Count - $i) more events (see CSV)" }
    ''
    # Slowest service stops (SCM 7036: previous state -> stopped).
    'TOP SERVICE STOPS:'
    $scm = $win | Where-Object { $_.prov -eq 'Service Control Manager' -and $_.id -eq 7036 -and $_.data.Count -ge 2 }
    $tops = foreach ($grp in ($scm | Group-Object { $_.data[0] })) {
        $stop = $grp.Group | Where-Object { $_.data[1] -eq 'stopped' } | Select-Object -First 1
        if ($stop) {
            $prev = $grp.Group | Where-Object { $_.t -lt $stop.t } | Select-Object -Last 1
            if ($prev) { [pscustomobject]@{ svc = $grp.Name; dur = ($stop.t - $prev.t).TotalSeconds; at = $stop.t } }
        }
    }
    if (-not $tops) { '  none' }
    foreach ($x in ($tops | Sort-Object dur -Descending | Select-Object -First 10)) {
        '  {0,6:N1}s  {1}  (stopped {2})' -f $x.dur, $x.svc, $x.at.ToString('HH:mm:ss.fff')
    }
    ''
    # Slowest PnP device spans.
    'TOP PNP DEVICE SPANS:'
    $pnp = $win | Where-Object { $_.prov -eq 'Microsoft-Windows-Kernel-PnP' }
    $spans = foreach ($grp in ($pnp | Group-Object { if ($_.detail -match $deviceRe) { $_.detail } else { '' } })) {
        if ($grp.Name) {
            $g = $grp.Group | Sort-Object t
            [pscustomobject]@{ dev = $grp.Name; span = ($g[-1].t - $g[0].t).TotalSeconds; n = $g.Count; at = $g[0].t }
        }
    }
    if (-not $spans) { '  none' }
    foreach ($x in ($spans | Sort-Object span -Descending | Select-Object -First 10)) {
        '  {0,6:N1}s  {1}  ({2} events, from {3})' -f $x.span, $x.dev, $x.n, $x.at.ToString('HH:mm:ss.fff')
    }
    ''
    # Power transitions.
    'POWER:'
    $pwr = $win | Where-Object { $_.prov -eq 'Microsoft-Windows-Kernel-Power' }
    if (-not $pwr) { '  none' }
    foreach ($x in ($pwr | Select-Object -First 25)) {
        '  {0} {1,5} {2}' -f $x.t.ToString('HH:mm:ss.fff'), $x.id, (($x.detail -replace '\s+', ' '))
    }
    if ($pwr.Count -gt 25) { "  ... $($pwr.Count - 25) more" }
    ''
    'TAIL:'
    foreach ($x in ($win | Select-Object -Last 15)) {
        '  {0} {1,-28} {2,5} {3}' -f $x.t.ToString('HH:mm:ss.fff'), $x.prov, $x.id, (($x.detail -replace '\s+', ' '))
    }
}

if ($Arm)     { Start-Autologger; if (-not $NoLive) { Start-Live }; Test-Armed }
elseif ($Disarm) { Stop-Armed }
elseif ($Read) {
    if (-not $Path) {
        $Path = Find-ShutdownTrace
        if (-not $Path) { throw "No shutdown ETL in $dir" }
    }
    Read-Trace $Path
}
else { 'Use -Arm, -Read or -Disarm. See header.' }
