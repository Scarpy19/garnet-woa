# Started elevated by REMOVE_DRIVERS.cmd. Removes everything DRIVERS.cmd installed, as on a fresh Windows.
# First run: disables the drivers. After a restart, second run: deletes them. Removing them while they
# run could crash Windows, so nothing is deleted while one is loaded.
#   remove_drivers.ps1 -List   only show what would be removed
param([switch]$List)
$ErrorActionPreference = 'Stop'
# Reverse install order.
$infs = 'qcwlan7180-garnet', 'qcpdsr-garnet', 'qcsubsys7280-garnet', 'qcipcrouter7280-garnet', 'qcbtfmuart7180',
    'qcbtaddvscregistry7180', 'qcuart7180', 'qcbattminiclass8280', 'qcpmicglink8280', 'qcglink7280', 'qcrpen', 'qcipcc8280',
    'qcpmicgpio7280', 'qcpmic7280', 'qcspmi8380', 'ft3683touch', 'qcspi8380', 'minipep', 'qcgpi7280', 'qcgpio7280'
# Not BthMini, BTHPORT or vwifibus: those belong to Windows.
$services = 'qcwlan', 'GarnetAmssStats', 'qcpdsr', 'qcsubsys', 'QCIPC_ROUTER', 'QcBluetooth', 'qcuart', 'qcbattminiclass',
    'qcpmicglink', 'qcGLINK', 'QCRPEN', 'qcipcc', 'qcpmgpio', 'qcpmic', 'qcspmi', 'Ft3683Touch', 'qcspi', 'garnetminipep', 'qcGPI', 'qcgpio'
$subject = 'CN=Garnet Test Signing'
$svcKey = 'HKLM:\SYSTEM\CurrentControlSet\Services'
$wlan = 'C:\Windows\ServiceState\qcwlan'
$paths = @('C:\Windows\System32\drivers\amssstats.sys*', 'C:\Windows\System32\drivers\minipep.sys', 'C:\garnet\drivers_*.txt',
    'C:\garnet\garnet-test.cer', $wlan) + @('ft3683touch', 'garnet-driver-backup', 'garnet-kit', 'minipep', 'qcbt7180', 'qcipcc',
    'qcipcrouter7280', 'qcpdsr', 'qcpmic', 'qcsubsys7280', 'qcwlan7180' | ForEach-Object { "C:\drivers\$_" })
$log = Join-Path $PSScriptRoot 'results'

function Get-Packages {
    $all = @(Get-WindowsDriver -Online)
    foreach ($i in $infs) { $all | Where-Object { (Split-Path $_.OriginalFileName -Leaf) -eq "$i.inf" } }
}
function Get-Services { $services | Where-Object { Test-Path -LiteralPath "$svcKey\$_" } }
function Get-Loaded { @(Get-CimInstance Win32_SystemDriver | Where-Object { $_.Name -in $services -and $_.State -ne 'Stopped' } | ForEach-Object Name) }
function Get-Certs {
    foreach ($store in 'My', 'Root', 'TrustedPublisher') {
        Get-ChildItem "Cert:\LocalMachine\$store" -ErrorAction SilentlyContinue | Where-Object { $_.Subject -eq $subject } |
            ForEach-Object { [pscustomobject]@{ Store = $store; Cert = $_ } }
    }
}
function Show-Found {
    Write-Host "Packages: $(@(Get-Packages | ForEach-Object { "$($_.Driver)=$(Split-Path $_.OriginalFileName -Leaf)" }) -join ', ')"
    Write-Host "Services: $(@(Get-Services) -join ', ')"
    Write-Host "Loaded:   $((Get-Loaded) -join ', ')"
    Write-Host "Certificates: $(@(Get-Certs | ForEach-Object { "$($_.Store)=$($_.Cert.Thumbprint)" }) -join ', ')"
    Write-Host "Files:    $(@($paths | Where-Object { Test-Path $_ }) -join ', ')"
}
function Stop-Here($text, $color) {
    Write-Host "`n$text" -ForegroundColor $color
    try { Stop-Transcript | Out-Null } catch { }
    Write-VolumeCache C
    if ($PSScriptRoot -match '^([D-Z]):') { Write-VolumeCache $Matches[1] -ErrorAction SilentlyContinue }
    Read-Host 'Press Enter to close' | Out-Null
    exit
}

if ($List) { Show-Found; return }
New-Item -ItemType Directory -Path $log -Force | Out-Null
Start-Transcript -Path (Join-Path $log 'remove.txt') -Append | Out-Null
try {
    Show-Found
    if (Get-Loaded) {
        Write-Host "`nTouch, buttons, battery, Bluetooth and Wi-Fi will stop working. Use a USB mouse and keyboard." -ForegroundColor Yellow
        if ((Read-Host 'Remove all the drivers of this project? (y/N)') -ne 'y') { Stop-Here 'Cancelled. Nothing was changed.' Yellow }
        foreach ($s in Get-Services) { Set-ItemProperty -LiteralPath "$svcKey\$s" -Name Start -Value 4 -Type DWord }
        Stop-Here 'RUN 1 FINISHED: drivers disabled. Restart Windows, start the same image with fastboot boot and open REMOVE_DRIVERS.cmd again.' Green
    }

    $restart = $false
    foreach ($p in @(Get-Packages)) {
        pnputil.exe /delete-driver $p.Driver /uninstall | Out-Host
        if ($LASTEXITCODE -eq 3010) { $restart = $true }
        elseif ($LASTEXITCODE -notin 0, 259) { throw "pnputil could not delete $($p.Driver) ($LASTEXITCODE)" }
    }
    foreach ($s in @(Get-Services)) {
        sc.exe delete $s | Out-Host
        if ($LASTEXITCODE) { throw "sc delete $s failed ($LASTEXITCODE)" }
    }
    if (Test-Path -LiteralPath $wlan) {
        # The Wi-Fi driver leaves this folder read-only, also for administrators.
        takeown.exe /f $wlan /a /r | Out-Null
        icacls.exe $wlan /grant '*S-1-5-32-544:(OI)(CI)F' /t | Out-Null
    }
    foreach ($p in $paths) { if (Test-Path $p) { Remove-Item $p -Recurse -Force } }
    foreach ($c in @(Get-Certs)) {
        if ($c.Store -eq 'My') { Remove-Item -LiteralPath $c.Cert.PSPath -DeleteKey } else { Remove-Item -LiteralPath $c.Cert.PSPath }
    }
    pnputil.exe /scan-devices | Out-Host
    Start-Sleep 10

    Write-Host "`nLeft:"; Show-Found
    Get-CimInstance Win32_PnPEntity | Where-Object { [int]$_.CimInstanceProperties['ConfigManagerErrorCode'].Value -ne 0 } |
        Format-Table Name, PNPDeviceID, @{ n = 'Code'; e = { [int]$_.CimInstanceProperties['ConfigManagerErrorCode'].Value } } -AutoSize | Out-Host
    if (@(Get-Packages) + @(Get-Services) + @(Get-Certs) + @($paths | Where-Object { Test-Path $_ })) { throw 'Something was not removed; see "Left" above.' }
} catch {
    Write-Host $_ -ForegroundColor Red
    Write-Host $_.ScriptStackTrace
    Stop-Here 'SOMETHING FAILED. See the message above and results\remove.txt.' Red
}
if ($restart) {
    # Same volatile key as drivers_step.ps1: DRIVERS.cmd waits for the restart.
    [Microsoft.Win32.Registry]::LocalMachine.CreateSubKey('SOFTWARE\GarnetRestartPending', [Microsoft.Win32.RegistryKeyPermissionCheck]::Default, [Microsoft.Win32.RegistryOptions]::Volatile).Close()
    Stop-Here 'ALL DRIVERS REMOVED. Restart Windows before installing them again.' Green
}
Stop-Here 'ALL DRIVERS REMOVED. You can open DRIVERS.cmd to install them again.' Green
