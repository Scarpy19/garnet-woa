# garnet-gpu M2 on device: REAL GPU. Loads garnetgpu.sys (hw_a710), START, then the two known compute jobs. Elevated.
# One START per boot; the GPU and the driver stay up until reboot. Every live run needs the user's approval.
[CmdletBinding()]
param([string]$Dir = 'C:\drivers\garnet-gpu-m2', [ValidateRange(1, 100000)][int]$Rounds = 1, [switch]$CheckOnly)
$ErrorActionPreference = 'Stop'
$service = 'GarnetGpu'
$driver = Join-Path $Dir 'garnetgpu.sys'
$client = Join-Path $Dir 'gpu_m2.exe'
$key = 'HKLM:\SOFTWARE\GarnetGpu'
$stages = 'none', 'firmware', 'preflight', 'clocks', 'gmu_smmu', 'gmu_load', 'gmu_run', 'hfi', 'gx', 'gpu_smmu', 'gpu_regs', 'me_init', 'cp_test', 'zap', 'secure_exit', 'probe'

if (Get-Service -Name $service -ErrorAction SilentlyContinue) { throw 'Service already exists; reboot first.' }
$running = @(Get-CimInstance Win32_SystemDriver | Where-Object State -eq 'Running')
if ($running | Where-Object Name -match '^Garnet(Gpu|GmuBoot|Scm)$') { throw 'A Garnet GPU driver is already loaded; reboot first.' }
# Zap check 2: no other client of the secure image loader. Adding one voids the approval of the zap step.
$pil = @($running | Where-Object { "$($_.Name) $($_.PathName)" -match 'qcpil|qctree|qcscm|cdsp' })
if ($pil) { throw "Secure loader client present: $($pil.Name -join ', ')" }
$hiberboot = (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Power').HiberbootEnabled
$cert = Get-ChildItem Cert:\LocalMachine\My | Where-Object { $_.Subject -in 'CN=GARNET TEST SIGNING 2020', 'CN=Garnet Test Signing' } | Select-Object -First 1
if (-not $cert) { throw 'Garnet test signing certificate not found in LocalMachine\My.' }
foreach ($f in $driver, $client, (Join-Path $Dir 'garnetgpu.fw'), (Join-Path $Dir 'stg.bin'), (Join-Path $Dir 'mesa.bin')) {
    if (-not (Test-Path -LiteralPath $f)) { throw "Missing $f" }
}
if ($CheckOnly) { Write-Host "CHECK PASS (HiberbootEnabled=$hiberboot)"; return }

$hash = (Get-FileHash $driver).Hash
$sig = Set-AuthenticodeSignature -FilePath $driver -Certificate $cert -HashAlgorithm SHA256
if ($sig.Status -ne 'Valid') { throw "Signing failed: $($sig.Status)" }
Copy-Item (Join-Path $Dir 'garnetgpu.fw') "$env:SystemRoot\System32\drivers\garnetgpu.fw" -Force # the driver pins its hash
Remove-Item $key -Recurse -ErrorAction SilentlyContinue

$path = Join-Path $Dir ('m2_{0:yyyyMMdd_HHmmss}.log' -f (Get-Date))
$file = [IO.FileStream]::new($path, [IO.FileMode]::CreateNew, [IO.FileAccess]::Write, [IO.FileShare]::Read, 4096, [IO.FileOptions]::WriteThrough)
function Log([string]$line) {
    $bytes = [Text.Encoding]::ASCII.GetBytes("$line`r`n")
    $file.Write($bytes, 0, $bytes.Length)
    $file.Flush($true)
    Write-Host $line
}
function Write-Trace {
    $t = (Get-ItemProperty $key -ErrorAction SilentlyContinue).Trace
    if (-not $t) { Log 'trace: none'; return }
    $w = for ($i = 0; $i -lt 22; $i++) { [BitConverter]::ToUInt32($t, 4 * $i) }
    Log ('trace: entered {0} ({1}), first failure line {2} got {3:x} want {4:x}' -f $w[0], $stages[$w[0]], $w[1], $w[2], $w[3])
    Log ('gate: ' + (($w[4..21] | ForEach-Object { '{0:x}' -f $_ }) -join ' '))
    for ($s = 0; $s -lt 3; $s++) {
        Log ("scm$s" + ': ' + ((0..3 | ForEach-Object { '{0:x}' -f [BitConverter]::ToUInt64($t, 88 + 32 * $s + 8 * $_) }) -join ' '))
    }
    if ($w[0] -ne 15 -or $t.Length -lt 220) { Log 'E1: no data'; return }
    $e = for ($i = 0; $i -lt 9; $i++) { [BitConverter]::ToUInt32($t, 184 + 4 * $i) }
    Log ('E1: irq mask {0:x} status {1:x}, CB4 TCR {2:x} SCTLR {3:x} CBA2R {4:x}, UCHE GMEM min {6:x}_{5:x8} max {8:x}_{7:x8}' -f $e)
    # Mask 0 and a 32-bit LPAE bank: DESIGN.md section 0. The GMEM range is only recorded.
    $lpae = $e[2] -eq 2155872256 -and ($e[3] -band 1) -and -not ($e[4] -band 1)
    Log "E1 $(if ($e[0] -eq 0 -and $e[1] -eq 0 -and $lpae) { 'PASS' } else { 'FAIL' })"
}
$since = Get-Date
$created = $false
try {
    Log "unsigned sha256 $hash signed $((Get-FileHash $driver).Hash) build $([Environment]::OSVersion.Version) boot $((Get-CimInstance Win32_OperatingSystem).LastBootUpTime.ToString('s')) hiberboot $hiberboot rounds $Rounds"
    & sc.exe create $service type= kernel start= demand binPath= $driver | Out-Null
    if ($LASTEXITCODE -ne 0) { throw 'Service creation failed.' }
    $created = $true
    Log 'loading'
    & sc.exe start $service | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "Service start failed: $LASTEXITCODE" }
    $out = "$path.client"
    $p = Start-Process $client -ArgumentList "$Dir $Rounds" -PassThru -NoNewWindow -RedirectStandardOutput $out
    $null = $p.Handle # keeps ExitCode readable
    $ended = $p.WaitForExit(120000)
    if (-not $ended) { $p | Stop-Process -Force -ErrorAction Continue }
    Get-Content $out | ForEach-Object { Log $_ }
    Write-Trace
    if (-not $ended) { throw 'client hung; see the trace' }
    if ($p.ExitCode -ne 0) { throw "client exit $($p.ExitCode)" }
    Start-Sleep 2
    try { $whea = @(Get-WinEvent -FilterHashtable @{ LogName = 'System'; ProviderName = 'Microsoft-Windows-WHEA-Logger'; StartTime = $since }).Count }
    catch { if ($_.FullyQualifiedErrorId -notlike 'NoMatchingEventsFound*') { throw }; $whea = 0 }
    Log "WHEA events: $whea"
    if ($whea) { throw 'WHEA events logged' }
    if (-not (Select-String -Path $out -Pattern '^CLIENT PASS' -Quiet)) { throw 'client did not report PASS' }
    Log 'RESULT PASS'
} catch {
    Log "RESULT FAIL: $_"
    throw
} finally {
    if ($created) { & sc.exe delete $service | Out-Null } # gone after the reboot
    $file.Dispose()
    Write-Host "Log: $path"
}
