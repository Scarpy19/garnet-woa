# garnet-gpu M1 on device: loads garnetgpu.sys (fake GPU, no MMIO/SCM) and runs gpu_m1.exe. Elevated.
# The driver has no unload: it stays loaded until reboot, and only one PASS per boot is possible.
[CmdletBinding()]
param([string]$Dir = 'C:\drivers\garnet-gpu')
$ErrorActionPreference = 'Stop'
$service = 'GarnetGpu'
$driver = Join-Path $Dir 'garnetgpu.sys'
$client = Join-Path $Dir 'gpu_m1.exe'
if (Get-Service -Name $service -ErrorAction SilentlyContinue) { throw 'Service already exists; reboot first.' }
$cert = Get-ChildItem Cert:\LocalMachine\My | Where-Object { $_.Subject -in 'CN=GARNET TEST SIGNING 2020', 'CN=Garnet Test Signing' } | Select-Object -First 1 # 23H2 stick, 25H2 SSD
if (-not $cert) { throw 'Garnet test signing certificate not found in LocalMachine\My.' }
$hash = (Get-FileHash $driver).Hash
$sig = Set-AuthenticodeSignature -FilePath $driver -Certificate $cert -HashAlgorithm SHA256
if ($sig.Status -ne 'Valid') { throw "Signing failed: $($sig.Status)" }

$path = Join-Path $Dir ('m1_{0:yyyyMMdd_HHmmss}.log' -f (Get-Date))
$file = [IO.FileStream]::new($path, [IO.FileMode]::CreateNew, [IO.FileAccess]::Write, [IO.FileShare]::Read, 4096, [IO.FileOptions]::WriteThrough)
function Log([string]$line) {
    $bytes = [Text.Encoding]::ASCII.GetBytes("$line`r`n")
    $file.Write($bytes, 0, $bytes.Length)
    $file.Flush($true)
    Write-Host $line
}
function Assert-StopRefused([string]$when) {
    $text = & sc.exe stop $service
    # 1052 = ERROR_INVALID_SERVICE_CONTROL
    if ($LASTEXITCODE -ne 1052) { throw "sc stop ${when}: expected 1052, got $LASTEXITCODE $text" }
    Log "sc stop refused $when"
}
$since = Get-Date
$created = $false
try {
    Log "unsigned sha256 $hash build $([Environment]::OSVersion.Version) boot $((Get-CimInstance Win32_OperatingSystem).LastBootUpTime.ToString('s'))"
    & sc.exe create $service type= kernel start= demand binPath= $driver | Out-Null
    if ($LASTEXITCODE -ne 0) { throw 'Service creation failed.' }
    $created = $true
    Log 'loading'
    & sc.exe start $service | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "Service start failed: $LASTEXITCODE" }
    Assert-StopRefused 'before START'
    $out = "$path.client"
    $p = Start-Process $client -PassThru -NoNewWindow -RedirectStandardOutput $out
    $null = $p.Handle # keeps ExitCode readable
    $ended = $p.WaitForExit(120000) # the client has no deadlines of its own
    if (-not $ended) { Get-Process gpu_m1 -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction Continue }
    Get-Content $out | ForEach-Object { Log $_ }
    if (-not $ended) { throw 'client hung; the last step above is the culprit' }
    if ($p.ExitCode -ne 0) { throw "client exit $($p.ExitCode)" }
    Assert-StopRefused 'after the client'
    try { $whea = @(Get-WinEvent -FilterHashtable @{ LogName = 'System'; ProviderName = 'Microsoft-Windows-WHEA-Logger'; StartTime = $since }).Count }
    catch { if ($_.FullyQualifiedErrorId -notlike 'NoMatchingEventsFound*') { throw }; $whea = 0 }
    Log "WHEA events: $whea"
    if ($whea) { throw 'WHEA events logged' }
    Log 'RESULT PASS'
} catch {
    Log "RESULT FAIL: $_"
    throw
} finally {
    if ($created) { & sc.exe delete $service | Out-Null } # gone after the reboot
    $file.Dispose()
    Write-Host "Log: $path"
}
