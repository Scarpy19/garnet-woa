param(
    [int]$LeaveFreeMB = 400,
    [int]$ChunkMB     = 64,
    [int]$HoldSeconds = 120
)

# Fill RAM to test the reclaimed 512 MiB region at PA 0xC0000000. PS5.1 + PS7.
if (-not [Environment]::Is64BitProcess) { Write-Warning "32-bit process cannot allocate enough RAM" }
if ($LeaveFreeMB -lt 1 -or $ChunkMB -lt 1) { Write-Error "LeaveFreeMB and ChunkMB must be >= 1"; exit 1 }

function Get-MemMB {
    $os = Get-CimInstance Win32_OperatingSystem
    @{ Free = [math]::Round($os.FreePhysicalMemory / 1024, 1);
       Total = [math]::Round($os.TotalVisibleMemorySize / 1024, 1) }
}

$start = Get-MemMB
Write-Host "Start: total=$($start.Total) MB, free=$($start.Free) MB"
$chunks = $null
try { $chunks = [System.Collections.Generic.List[byte[]]]::new() }
catch { $chunks = New-Object 'System.Collections.Generic.List[byte[]]' }
if ($null -eq $chunks) { Write-Error "Could not create chunk list"; exit 1 }

$chunkBytes = [int64]$ChunkMB * 1MB
$minFree = $start.Free; $peak = [int64]0; $allocated = [int64]0
while ($true) {
    $free = (Get-MemMB).Free
    if ($free -lt $minFree) { $minFree = $free }
    if ($free -le $LeaveFreeMB) { break }

    $stop = $false
    try { $buf = New-Object byte[] $chunkBytes }
    catch [System.OutOfMemoryException] { Write-Host "OutOfMemoryException at $allocated MB; stopping"; $stop = $true }
    catch { Write-Host "Allocation failed ($($_.Exception.Message)); stopping"; $stop = $true }
    if ($stop) { break }

    # Mark one byte per 4096-byte page so the page is committed in physical RAM.
    $seq = $chunks.Count; $mark = [byte]($seq -band 0xFF)
    for ($i = 0; $i -lt $buf.Length; $i += 4096) { $buf[$i] = $mark }
    $chunks.Add($buf)
    $allocated += $ChunkMB
    if ($allocated -gt $peak) { $peak = $allocated }
    $freeNow = (Get-MemMB).Free
    if ($freeNow -lt $minFree) { $minFree = $freeNow }
    Write-Host "Allocated $allocated MB, free $freeNow MB"
}

# Hold: re-read all pages every 10 s and check the stored marks.
$mismatch = [int64]0; $end = (Get-Date).AddSeconds($HoldSeconds)
while ((Get-Date) -lt $end) {
    $wait = [math]::Min(10, [math]::Ceiling(($end - (Get-Date)).TotalSeconds))
    if ($wait -lt 1) { break }
    Start-Sleep -Seconds $wait
    $bad = 0
    for ($c = 0; $c -lt $chunks.Count; $c++) {
        $buf = $chunks[$c]; $want = [byte]($c -band 0xFF)
        for ($i = 0; $i -lt $buf.Length; $i += 4096) { if ($buf[$i] -ne $want) { $bad++ } }
    }
    $mismatch += $bad
    Write-Host "Hold ${wait}s tick, $($chunks.Count) chunks, mismatches=$bad (total=$mismatch)"
}

$chunks.Clear(); [GC]::Collect(); [GC]::WaitForPendingFinalizers()
Write-Host "Summary: peak=$peak MB, minFree=$minFree MB, mismatches=$mismatch"
if ($mismatch -gt 0) { Write-Warning "Memory corruption detected"; exit 1 }
Write-Host "OK: no corruption detected"; exit 0
