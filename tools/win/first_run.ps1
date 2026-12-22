# Started elevated by GARNET.cmd. First run: baseline and settings. After the reboot: check.
# Logs go to results\ next to this file. Steps: docs/INSTALL.md, section 5.
$ErrorActionPreference = 'Continue'
$script = Join-Path $PSScriptRoot 'garnet_settings.ps1'
$log = Join-Path $PSScriptRoot 'results'
$backup = 'C:\garnet\settings_backup.xml'
New-Item -ItemType Directory -Path $log -Force | Out-Null
function Invoke-Settings($option, $file) {
    $a = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $script) + @($option | Where-Object { $_ })
    powershell.exe @a 2>&1 | Out-String -Stream -Width 200 | Tee-Object -FilePath (Join-Path $log $file) | Out-Host
    $LASTEXITCODE
}
function Stop-Here($text, $color) {
    Write-Host "`n$text" -ForegroundColor $color
    if ($PSScriptRoot -match '^([D-Z]):') { Write-VolumeCache $Matches[1] -ErrorAction SilentlyContinue }
    Read-Host 'Press Enter to close' | Out-Null
    exit
}

$boot = (Get-CimInstance Win32_OperatingSystem).LastBootUpTime
if ((Test-Path -LiteralPath $backup) -and (Get-Item -LiteralPath $backup).LastWriteTime -lt $boot) {
    $code = Invoke-Settings '-Read' 'after.txt'
    if ($code) { Stop-Here 'ERROR reading the settings. See results\after.txt.' Red }
    Stop-Here 'RUN 2 FINISHED. Compare the Now and Wanted columns above. You can eject this USB stick.' Green
}

if (-not (Test-Path -LiteralPath $backup)) {
    $null = Invoke-Settings '-Read' 'before.txt'
    Get-CimInstance Win32_PnPEntity | Where-Object ConfigManagerErrorCode -ne 0 |
        Select-Object Name, PNPDeviceID, ConfigManagerErrorCode |
        Export-Csv (Join-Path $log 'problem_devices.csv') -NoTypeInformation -Encoding UTF8
}
# The phone clock can start in 2024, before the start of the Windows Update pause.
$newest = (Get-ChildItem -LiteralPath $PSScriptRoot -File | Sort-Object LastWriteTime | Select-Object -Last 1).LastWriteTime
if ($newest -and (Get-Date) -lt $newest) { Set-Date $newest | Out-Null; Write-Host "Clock moved forward to $(Get-Date -Format 'yyyy-MM-dd HH:mm')" }
Write-Host "`nWindows will get no automatic security updates. Turning Defender off also leaves it without antivirus." -ForegroundColor Yellow
$option = if ((Read-Host 'Turn Defender off too? (y/N)') -eq 'y') { '-Defender' }
while ($option -and (Get-MpComputerStatus).IsTamperProtected -ne $false) {
    Write-Host "`nIn the window that opens, turn Tamper Protection Off:" -ForegroundColor Yellow
    Write-Host 'Virus & threat protection settings > Manage settings > Tamper Protection'
    Start-Process 'windowsdefender://threatsettings'
    if ((Read-Host 'Press Enter when it is Off (or type Q to quit)') -eq 'q') { Stop-Here 'Cancelled. Nothing was changed in this run.' Yellow }
}
$code = Invoke-Settings $option 'apply.txt'
if ($code) { Stop-Here 'SOMETHING FAILED. Do NOT restart; see results\apply.txt.' Red }
Stop-Here 'RUN 1 FINISHED. Restart Windows, start the same image with fastboot boot and open GARNET.cmd again.' Green
