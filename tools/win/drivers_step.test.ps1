# Self-check of drivers_step.ps1 on Linux with a simulated Windows: pwsh -NoProfile -File drivers_step.test.ps1
param($Case)
$ErrorActionPreference = 'Stop'
if (-not $Case) {
    $want = @{
        'new'                   = 'trust.*INSTALL qcgpio7280.*INSTALL ft3683touch.*INSTALL qcpmic .*INSTALL qcipcc.*INSTALL qcbt7180.*INSTALL amssstats.*INSTALL qcwlan7180.*INSTALLED: touch, buttons, battery, bluetooth, wifi\.'
        'buttons'               = '^(?!.*INSTALL (qcpmic|qcgpio7280) ).*INSTALL qcipcc.*INSTALLED: battery, bluetooth, wifi\.'
        'wifi'                  = '^(?!.*INSTALL ).*Checking: touch.*Checking: wifi.*ALL DRIVERS INSTALLED'
        'wifi-mac'              = 'MAC WRITTEN.*Restart Windows once more'
        'wifi-bad'              = '^(?!.*(INSTALL |ALL DRIVERS)).*CHECK FAILED: touch\.'
        'wifi-inbox'            = '^(?!.*(INSTALL |ALL DRIVERS)).*CHECK FAILED: buttons\.'
        'wifi-pending'          = '^(?!.*INSTALL ).*Restart Windows first'
        'new-fail'              = '^(?!.*(INSTALLED|INSTALL qcrpen)).*INSTALL qcpmic .*SOMETHING FAILED'
        'new-missing'           = '^(?!.*(trust|INSTALL )).*Missing on the USB stick: kit.qcwlan7180.*SOMETHING FAILED'
        'touch-remove'          = 'PNP /delete-driver oem5.inf.*PNP /delete-driver oem1.inf.*REMOVED: touch'
        'new-none-group'        = 'INSTALL ft3683touch.*INSTALLED: touch\.'
        'touch-none-group'      = 'Checking: touch.*INSTALL qcspmi8380.*INSTALLED: buttons\.'
        'touch-no-group'        = '^(?!.*INSTALL ).*Stopped: touch does not work'
        'touch-bad-group'       = '^(?!.*INSTALL ).*CHECK FAILED: touch'
        'wifi-none-group'       = '^(?!.*INSTALL ).*ALL DRIVERS INSTALLED'
    }
    foreach ($c in $want.Keys) {
        $out = (pwsh -NoProfile -File $PSCommandPath $c) -join ' '
        if ($out -notmatch $want[$c]) { throw "FAIL ${c}: $out" }
        "ok   $c"
    }
    'ALL OK'
    return
}
$dir = Join-Path ([IO.Path]::GetTempPath()) "garnet-drivers-$PID"
[void][IO.Directory]::CreateDirectory($dir)
$code = [IO.File]::ReadAllText("$PSScriptRoot/drivers_step.ps1").Replace('function Get-SigningCert', "function Add-Trust(`$a) { `"trust `$a`" | Out-Host }`nfunction Get-SigningCert")
[IO.File]::WriteAllText("$dir/drivers_step.ps1", ($code -replace '\[Microsoft\.Win32\.Registry\].*Close\(\)', "'KEY' | Out-Host"))
[IO.File]::WriteAllText("$dir/install-drivers.ps1", 'param($KitDir, $CertThumbprint, $Package) if ($case -eq "new-fail" -and $Package -eq "qcipcc") { throw "boom" }; "INSTALL $Package ." | Out-Host')
[IO.File]::WriteAllText("$dir/Install-GarnetWlanMac.ps1", 'param($MacFile) "MAC WRITTEN" | Out-Host')
$global:case = $Case; $name, $global:mode, $group = $Case -split '-'
$order = 'touch', 'buttons', 'battery', 'bluetooth', 'wifi'
$global:installed = if ($name -in $order) { $order[0..$order.IndexOf($name)] } else { @() }
function Join-Path($a, $b) { "$a/$($b -replace '\\', '/')" }
function Test-Path($LiteralPath) {
    if ($LiteralPath -like 'HKLM:*') { $mode -eq 'pending' }
    elseif ($LiteralPath -match 'drivers_(\w+)\.txt') { $Matches[1] -in $installed }
    else { -not ($mode -eq 'missing' -and $LiteralPath -like '*kit*qcwlan7180*') }
}
function New-Item { } function Start-Transcript { } function Stop-Transcript { } function Write-VolumeCache { } function Start-Sleep { }
function Set-Content { } function Remove-Item { } function Set-Date { } function Get-NetAdapter { } function Get-ItemProperty { }
function Read-Host($p) { if ($p -like 'Does it work*' -and $mode -eq 'no') { 'n' } else { '' } }
function bcdedit.exe { 'identifier {current}', 'testsigning             Yes' }
function Get-ChildItem($p) { if ($p -like '*kit') { [pscustomobject]@{ LastWriteTime = [datetime]'2020-01-01' } } }
function New-SelfSignedCertificate { [pscustomobject]@{ Thumbprint = 'ABC' } }
function Get-FileHash($p) { [pscustomobject]@{ Hash = $(if ($mode -eq 'mac') { $p } else { 'same' }) } }
function Get-CimInstance($c) {
    if ($c -ne 'Win32_PnPEntity') { return }
    # The HID child of the touch driver uses an inbox driver and must not be taken for the device.
    foreach ($i in 'HID\FTTS3683\3&1&0&0000', 'ACPI\QCOM0A0C\0', 'ACPI\QCOM0A88\1', 'ACPI\GRNT0001\0', 'ACPI\QCOM0C0E\C', 'ACPI\FTTS3683\0', 'ACPI\QCOM0C0B\1', 'ACPI\QCOM0A2B\0', 'ACPI\QCOM0A2D\1',
        'ACPI\QCOM06C2\0', 'ACPI\QCOM06E1\0', 'ACPI\QCOM0684\0', 'ACPI\QCOM068E\0', 'ACPI\QCOM062A\0', 'ACPI\QCOM0818\9', 'ACPI\VEN_QCOM&DEV_0871&SUBSYS_IDP07180\0',
        'ACPI\QCOM0A0D\0', 'ACPI\QCOM0AE2\0', 'ACPI\QCOM06DF\0', 'WPSS\VEN_QCOM&DEV_0A28&REV_0320\1&2&0') {
        [pscustomobject]@{ Name = $i; PNPDeviceID = $i; CimInstanceProperties = @{ ConfigManagerErrorCode = @{ Value = [uint32]$(if ($mode -eq 'bad' -and $i -like '*FTTS*') { 10 } else { 0 }) } } }
    }
}
function Get-PnpDeviceProperty($InstanceId, $KeyName) {
    [pscustomobject]@{ Data = $(if ($KeyName -like '*InfPath') { if ($InstanceId -like 'HID*') { 'input.inf' } elseif ($mode -eq 'inbox' -and $InstanceId -like '*0A2B*') { 'genpass.inf' } else { 'oem1.inf' } } else { '1.0' }) }
}
function Get-WindowsDriver { $n = 0; foreach ($i in 'qcgpio7280.inf', 'qcgpi7280.inf', 'minipep.inf', 'qcspi8380.inf', 'Ft3683Touch.inf') { $n++; [pscustomobject]@{ OriginalFileName = "x/$i"; Driver = "oem$n.inf" } } }
function pnputil.exe { "PNP $args" }
try { if ($mode -eq 'remove') { & "$dir/drivers_step.ps1" -Remove } else { & "$dir/drivers_step.ps1" -ByGroup:([bool]$group) } } finally { [IO.Directory]::Delete($dir, $true) }
