# Started elevated by DRIVERS.cmd. First run: installs every driver. After a restart, second run: checks them.
# Needs next to it: install-drivers.ps1, its two Install-*.ps1 helpers and kit\ (build.py output).
#   DRIVERS.cmd -ByGroup   to find a bad driver: one group per run, restart and check between runs
#   DRIVERS.cmd -Remove    uninstall the last installed group
param([switch]$ByGroup, [switch]$Remove)
$ErrorActionPreference = 'Stop'
# Id: hardware ID part to check after the restart; none for a driver without its own ACPI device.
$groups = @(
    @{ Name = 'touch'; Try = 'Try the touch screen with one finger and with several.'; Drivers = @(
        @{ Package = 'qcgpio7280'; Inf = 'qcgpio7280.inf'; Id = 'QCOM0A0C' }
        @{ Package = 'qcgpi7280'; Inf = 'qcgpi7280.inf'; Id = 'QCOM0A88' }
        @{ Package = 'minipep'; Inf = 'minipep.inf'; Id = 'GRNT0001' }
        @{ Package = 'qcspi8380'; Inf = 'qcspi8380.inf'; Id = 'QCOM0C0E' }
        @{ Package = 'ft3683touch'; Inf = 'Ft3683Touch.inf'; Id = 'FTTS3683' }) }
    @{ Name = 'buttons'; Try = 'Try both volume buttons, then a short press on Power (screen off, and on again).'; Drivers = @(
        @{ Package = 'qcspmi8380'; Inf = 'qcspmi8380.inf'; Id = 'QCOM0C0B' }
        @{ Package = 'qcpmic'; Inf = 'qcpmic7280.inf'; Id = 'QCOM0A2B' }
        @{ Package = 'qcpmicgpio7280'; Inf = 'qcpmicgpio7280.inf'; Id = 'QCOM0A2D' }) }
    @{ Name = 'battery'; Try = 'Look at the battery icon: it must show a percentage.'; Drivers = @(
        @{ Package = 'qcipcc'; Inf = 'qcipcc8280.inf'; Id = 'QCOM06C2' }
        @{ Package = 'qcrpen'; Inf = 'qcrpen.inf'; Id = 'QCOM06E1' }
        @{ Package = 'qcglink7280'; Inf = 'qcglink7280.inf'; Id = 'QCOM0684' }
        @{ Package = 'qcpmicglink8280'; Inf = 'QcPmicGlink8280.inf'; Id = 'QCOM068E' }
        @{ Package = 'qcbattminiclass8280'; Inf = 'qcbattminiclass8280.inf'; Id = 'QCOM062A' }) }
    @{ Name = 'bluetooth'; Try = 'Turn Bluetooth on in Settings and look for a device.'; Drivers = @(
        @{ Package = 'qcuart7180'; Inf = 'qcuart7180.inf'; Id = 'QCOM0818' }
        @{ Package = 'qcbtaddvscregistry7180'; Inf = 'qcbtaddvscregistry7180.inf' }
        @{ Package = 'qcbt7180'; Inf = 'qcbtfmuart7180.inf'; Id = 'QCOM0871' }) }
    @{ Name = 'wifi'; Try = 'Look for your Wi-Fi network (it can take a minute) and connect.'; Drivers = @(
        @{ Package = 'qcipcrouter7280'; Inf = 'qcipcrouter7280-garnet.inf'; Id = 'QCOM0A0D' }
        @{ Package = 'qcsubsys7280'; Inf = 'qcsubsys7280-garnet.inf'; Id = 'QCOM0AE2' }
        @{ Package = 'qcpdsr'; Inf = 'qcpdsr-garnet.inf'; Id = 'QCOM06DF' }
        @{ Package = 'amssstats' }
        @{ Package = 'qcwlan7180'; Inf = 'qcwlan7180-garnet.inf'; Id = 'QCOM0A28' }) }
)
$pending = 'HKLM:\SOFTWARE\GarnetRestartPending'  # volatile key: gone after a restart, whatever the clock says
$subject = 'CN=Garnet Test Signing'
$log = Join-Path $PSScriptRoot 'results'
New-Item -ItemType Directory -Path $log, 'C:\garnet' -Force | Out-Null
function Get-Marker($group) { "C:\garnet\drivers_$($group.Name).txt" }
function Save-Disks {
    Write-VolumeCache C
    if ($PSScriptRoot -match '^([D-Z]):') { Write-VolumeCache $Matches[1] -ErrorAction SilentlyContinue }
}
function Stop-Here($text, $color) {
    Write-Host "`n$text" -ForegroundColor $color
    try { Stop-Transcript | Out-Null } catch { }
    Save-Disks
    Read-Host 'Press Enter to close' | Out-Null
    exit
}
# Clean Windows has no TrustedPublisher store and the Cert: drive does not see one created later in
# the session (Import-Certificate then says "Access is denied"). X509Store creates it and reads it back.
function Add-Trust($store, $cert) {
    $type = 'Security.Cryptography.X509Certificates.X509Store'
    $s = New-Object $type -ArgumentList $store, 'LocalMachine'
    $s.Open('ReadWrite')
    $s.Add((New-Object Security.Cryptography.X509Certificates.X509Certificate2(, $cert.RawData)))
    $s.Close()
    $s = New-Object $type -ArgumentList $store, 'LocalMachine'
    $s.Open('ReadOnly')
    $found = @($s.Certificates | Where-Object { $_.Thumbprint -eq $cert.Thumbprint }).Count
    $s.Close()
    if (-not $found) { throw "The certificate is not in LocalMachine\$store. No driver was installed." }
    Write-Host "Certificate trusted in $store"
}
function Get-SigningCert {
    $c = Get-ChildItem Cert:\LocalMachine\My | Where-Object { $_.Subject -eq $subject -and $_.HasPrivateKey } | Select-Object -First 1
    if (-not $c) {
        # The phone clock can be years behind: fixed dates keep the certificate valid before and after it syncs.
        $c = New-SelfSignedCertificate -Type CodeSigningCert -Subject $subject -CertStoreLocation Cert:\LocalMachine\My `
            -NotBefore ([datetime]'2020-01-01') -NotAfter ([datetime]'2040-01-01')
    }
    foreach ($store in 'Root', 'TrustedPublisher') { Add-Trust $store $c }
    $c
}
function Get-Code($device) { [int]$device.CimInstanceProperties['ConfigManagerErrorCode'].Value }
function Show-Devices($group) {
    $all = @(Get-CimInstance Win32_PnPEntity)
    foreach ($g in $group.Drivers | Where-Object { $_.Id }) {
        # A device with _SUB is named VEN_QCOM&DEV_0871..., the others QCOM0871. Not HID\...: those are its children.
        $match = "^(ACPI|WPSS)\\($($g.Id)\\|$($g.Id -replace '^QCOM', 'VEN_QCOM&DEV_')\b)"
        $d = $all | Where-Object { $_.PNPDeviceID -match $match } | Select-Object -First 1
        $get = { param($key) if ($d) { (Get-PnpDeviceProperty -InstanceId $d.PNPDeviceID -KeyName $key -ErrorAction SilentlyContinue).Data } }
        $inf = & $get DEVPKEY_Device_DriverInfPath
        $code = if ($d) { Get-Code $d } else { 'absent' }
        [pscustomobject]@{ Driver = $g.Package; Device = $g.Id; Version = & $get DEVPKEY_Device_DriverVersion; Inf = $inf; Code = $code
            OK = ($code -eq 0 -and $inf -like 'oem*') }  # not oem*: Windows chose a driver of its own
    }
}
function Confirm-Group($group) {
    # Right after the restart some devices are still starting.
    foreach ($try in 1..6) {
        $rows = @(Show-Devices $group)
        if (-not ($rows | Where-Object { -not $_.OK })) { break }
        Write-Host 'Waiting for the devices...'; Start-Sleep 10
    }
    $rows | Format-Table -AutoSize | Out-Host
    if ($group.Name -eq 'touch') {
        Get-ChildItem 'HKLM:\SYSTEM\CurrentControlSet\Enum\ACPI\FTTS3683' -ErrorAction SilentlyContinue |
            ForEach-Object { Get-ItemProperty "$($_.PSPath)\Device Parameters" } | Format-List Ft* | Out-Host
    }
    if ($group.Name -eq 'battery') { Get-CimInstance Win32_Battery | Format-List Name, EstimatedChargeRemaining, BatteryStatus | Out-Host }
    if ($group.Name -eq 'wifi') { Get-NetAdapter | Format-Table Name, InterfaceDescription, Status -AutoSize | Out-Host }
    -not ($rows | Where-Object { -not $_.OK })
}
function Show-Problems {
    Get-CimInstance Win32_PnPEntity | Where-Object { (Get-Code $_) -ne 0 } |
        Format-Table Name, PNPDeviceID, @{ n = 'Code'; e = { Get-Code $_ } } -AutoSize | Out-Host
}
function Set-WlanMac {
    # On a fresh install the folder may only exist after the first start of the Wi-Fi driver.
    $mac = Join-Path $PSScriptRoot 'kit\qcwlan7180\macaddress.txt'
    $target = 'C:\Windows\ServiceState\qcwlan\Data\macaddress.txt'
    if (-not (Test-Path -LiteralPath $mac)) { return $false }
    if ((Test-Path -LiteralPath $target) -and (Get-FileHash $mac).Hash -eq (Get-FileHash $target).Hash) { return $false }
    & (Join-Path $PSScriptRoot 'Install-GarnetWlanMac.ps1') -MacFile $mac | Out-Host
    $true
}

$last = $groups | Where-Object { Test-Path -LiteralPath (Get-Marker $_) } | Select-Object -Last 1
$todo = @($groups | Where-Object { -not (Test-Path -LiteralPath (Get-Marker $_)) })
if ($ByGroup) { $todo = @($todo | Select-Object -First 1) }
Start-Transcript -Path (Join-Path $log 'drivers.txt') -Append | Out-Null
try {
    if ($Remove) {
        if (-not $last) { Stop-Here 'Nothing to remove.' Yellow }
        $installed = Get-WindowsDriver -Online
        $list = @($last.Drivers); [array]::Reverse($list)
        foreach ($g in $list) {
            if ($g.Package -eq 'amssstats') { & (Join-Path $PSScriptRoot 'Install-GarnetAmssStats.ps1') -Rollback | Out-Host; continue }
            foreach ($d in $installed | Where-Object { (Split-Path $_.OriginalFileName -Leaf) -eq $g.Inf }) {
                pnputil.exe /delete-driver $d.Driver /uninstall | Out-Host
            }
        }
        Remove-Item -LiteralPath (Get-Marker $last)
        Stop-Here "REMOVED: $($last.Name). Restart Windows." Yellow
    }
    if (Test-Path -LiteralPath $pending) { Stop-Here 'Restart Windows first, then open DRIVERS.cmd again.' Yellow }
    # All at once: check only when everything is installed. By group: check the last one before going on.
    $check = if (-not $todo) { $groups } elseif ($ByGroup -and $last) { $last }
    if ($check) {
        $bad = @(foreach ($g in $check) {
            Write-Host "Checking: $($g.Name)" -ForegroundColor Cyan
            if (-not (Confirm-Group $g)) { $g.Name }
        })
        Show-Problems
        if ($check.Name -contains 'wifi' -and (Set-WlanMac)) { Stop-Here 'Wi-Fi address written. Restart Windows once more and open DRIVERS.cmd again.' Yellow }
        if ($bad) { Stop-Here "CHECK FAILED: $($bad -join ', '). A row above has OK = False. The report is in results\drivers.txt." Red }
        Write-Host 'Drivers loaded. Now try them:' -ForegroundColor Green
        foreach ($g in $check) { Write-Host "  $($g.Name): $($g.Try)" }
        if (-not $todo) { Stop-Here 'ALL DRIVERS INSTALLED.' Green }
        if ((Read-Host "Does it work? Press Enter to install the next group ($($todo.Name)), or type N to stop") -eq 'n') { Stop-Here "Stopped: $($last.Name) does not work. The report is in results\drivers.txt." Red }
    }
    if (-not ((bcdedit.exe /enum '{current}') -match '^testsigning\s+\S+' -notmatch '\sNo$')) { throw 'Test mode is off: run "bcdedit /set testsigning on" and restart.' }
    foreach ($g in $todo.Drivers) {
        $file = if ($g.Inf) { $g.Inf } else { "$($g.Package).sys" }
        if (-not (Test-Path (Join-Path $PSScriptRoot "kit\$($g.Package)\$file"))) { throw "Missing on the USB stick: kit\$($g.Package)" }
    }
    # The phone clock can be older than the driver signatures, which would then be "not yet valid".
    $kitDate = (Get-ChildItem (Join-Path $PSScriptRoot 'kit') -Recurse -File | Sort-Object LastWriteTime | Select-Object -Last 1).LastWriteTime
    if ((Get-Date) -lt $kitDate) { Set-Date $kitDate | Out-Null; Write-Host "Clock moved forward to $(Get-Date -Format 'yyyy-MM-dd HH:mm')" }
    $cert = Get-SigningCert
    Write-Host "Certificate: $($cert.Thumbprint)"
    foreach ($group in $todo) {
        Write-Host "`nInstalling: $($group.Name)" -ForegroundColor Cyan
        foreach ($g in $group.Drivers) {
            Write-Host "`n== $($g.Package)" -ForegroundColor Cyan
            Save-Disks
            & (Join-Path $PSScriptRoot 'install-drivers.ps1') -KitDir (Join-Path $PSScriptRoot 'kit') -CertThumbprint $cert.Thumbprint -Package $g.Package
        }
        Show-Devices $group | Format-Table -AutoSize | Out-Host
        Set-Content -LiteralPath (Get-Marker $group) -Value $cert.Thumbprint
    }
    [Microsoft.Win32.Registry]::LocalMachine.CreateSubKey('SOFTWARE\GarnetRestartPending', [Microsoft.Win32.RegistryKeyPermissionCheck]::Default, [Microsoft.Win32.RegistryOptions]::Volatile).Close()
} catch {
    Write-Host $_ -ForegroundColor Red
    Write-Host $_.ScriptStackTrace
    Stop-Here 'SOMETHING FAILED. Do NOT restart; see the message above and results\drivers.txt.' Red
}
Stop-Here "INSTALLED: $($todo.Name -join ', '). Restart Windows, start the same image with fastboot boot and open DRIVERS.cmd again." Green
