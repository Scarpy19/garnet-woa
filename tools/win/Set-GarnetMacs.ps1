#Requires -RunAsAdministrator
<#
.SYNOPSIS
Applies manual Wi-Fi and BT MAC addresses from C:\garnet\macs.txt. Reboot after.

.DESCRIPTION
Empty wifi value -> no Wi-Fi change: macaddress.txt is left absent/removed (driver generic MAC).
Empty bt value -> CSPRNG random unicast MAC (locally administered bit set), saved
back into macs.txt once, then applied like a manual value.
Wi-Fi: writes C:\Windows\ServiceState\qcwlan\Data\macaddress.txt (17 ASCII bytes, no
newline, read by qcwlan7180 at boot via IoGetDriverDirectory(DriverDirectoryData)).
Legacy C:\Windows\System32\drivers\macaddress.txt is written only with -LegacySystem32.
BT: patches NVM tag 2 (6 bytes, LSB first, offset 0x14) in the installed
qcbtfmuart7180 DriverStore crnv32.bin/crnv32u.bin. Backup: <file>.garnet-orig (first run).

Usage (elevated): .\Set-GarnetMacs.ps1 [-WhatIf] [-WifiOnly] [-LegacySystem32] [-Rollback]
-WifiOnly: touch only the Wi-Fi MAC; BT NVM is left untouched.
-LegacySystem32: also write the legacy drivers\macaddress.txt.
-Rollback: restore the Wi-Fi file from C:\garnet\macaddress.servicestate.generic.bak.
First run creates C:\garnet\macs.txt from a template and exits. No MAC values in repo.
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [string]$ConfigPath = 'C:\garnet\macs.txt',
    [switch]$WifiOnly,
    [switch]$LegacySystem32,
    [switch]$Rollback
)

$ErrorActionPreference = 'Stop'
$WifiFile   = 'C:\Windows\ServiceState\qcwlan\Data\macaddress.txt'
$WifiLegacy = 'C:\Windows\System32\drivers\macaddress.txt'
$WifiBackup = 'C:\garnet\macaddress.servicestate.generic.bak'
$StoreRoot = 'C:\Windows\System32\DriverStore\FileRepository'
$BtNames   = @('crnv32.bin', 'crnv32u.bin')
$BtSize    = 5407
$BtOffset  = 0x14
$BtPlaceholder = [byte[]](0xAD, 0x5A, 0x00, 0x00, 0x98, 0x39)
$BtProvision = 'C:\QCOM\BT.PROVISION'

$Template = @'
# Garnet manual MAC addresses. Applied by tools/win/Set-GarnetMacs.ps1 (elevated), then reboot.
# Value: 6 bytes, ':' or '-' or no separators, unicast (first octet even). Example: XX:XX:XX:XX:XX:XX
# Empty wifi = no Wi-Fi change (generic). Empty bt = script generates a random unicast local MAC once and writes it back here.
# PRIVATE: do not commit real values.
wifi=
bt=
'@

function Get-MacBytes([string]$Value, [string]$Name) {
    $hex = $Value -replace '[:\-]', ''
    if ($hex -notmatch '^[0-9A-Fa-f]{12}$') { throw "${Name}: not a 6-byte MAC" }
    $b = [byte[]]::new(6)
    for ($i = 0; $i -lt 6; $i++) { $b[$i] = [Convert]::ToByte($hex.Substring(2 * $i, 2), 16) }
    if ($b[0] -band 1) { throw "${Name}: multicast bit set (not unicast)" }
    if (-not ($b | Where-Object { $_ -ne 0 })) { throw "${Name}: all-zero" }
    if ($b[0] -band 2) { Write-Warning "${Name}: locally administered address" }
    , $b
}

function Get-Masked([byte[]]$b) { 'XX:XX:XX:XX:XX:{0:X2}' -f $b[5] }
function Get-Colon([byte[]]$b) { ($b | ForEach-Object { '{0:X2}' -f $_ }) -join ':' }

# The ServiceState file is owned by Administrators but its DACL only grants read:
# grant Modify temporarily, then restore the exact SDDL.
function Invoke-FileWrite([string]$Path, [scriptblock]$Action) {
    New-Item -ItemType Directory -Force -Path (Split-Path $Path) | Out-Null
    if (-not (Test-Path -LiteralPath $Path)) { & $Action; return }
    $sddl = (Get-Acl -LiteralPath $Path).Sddl
    icacls $Path /grant '*S-1-5-32-544:(M)' | Out-Null
    try { & $Action } finally {
        $fs = New-Object System.Security.AccessControl.FileSecurity
        $fs.SetSecurityDescriptorSddlForm($sddl)
        Set-Acl -LiteralPath $Path -AclObject $fs
    }
}

if ($Rollback) {
    if (-not (Test-Path -LiteralPath $WifiBackup)) { throw "no backup $WifiBackup" }
    $bak = [IO.File]::ReadAllBytes($WifiBackup)
    if ($PSCmdlet.ShouldProcess($WifiFile, "restore $WifiBackup")) {
        Invoke-FileWrite $WifiFile { [IO.File]::WriteAllBytes($WifiFile, $bak) }
        if ((Get-FileHash -LiteralPath $WifiFile -Algorithm SHA256).Hash -ne (Get-FileHash -LiteralPath $WifiBackup -Algorithm SHA256).Hash) { throw 'rollback hash mismatch' }
        Write-Host "wifi : restored $WifiBackup"
    }
    return
}

if (-not (Test-Path -LiteralPath $ConfigPath)) {
    if ($PSCmdlet.ShouldProcess($ConfigPath, 'create template')) {
        New-Item -ItemType Directory -Force -Path (Split-Path $ConfigPath) | Out-Null
        [IO.File]::WriteAllText($ConfigPath, $Template, [Text.Encoding]::ASCII)
        Write-Host "Created template $ConfigPath. Fill it and rerun. Nothing changed."
    }
    return
}

$cfg = @{ wifi = ''; bt = '' }
$lines = @(Get-Content -LiteralPath $ConfigPath)
foreach ($line in $lines) {
    $s = ($line -replace '#.*$', '').Trim()
    if ($s -eq '') { continue }
    if ($s -notmatch '^(wifi|bt)\s*=\s*(.*)$') { throw "bad line in ${ConfigPath}: '$line'" }
    $cfg[$Matches[1]] = $Matches[2].Trim()
}

# Validate everything before touching anything.
$wifiBytes = if ($cfg.wifi) { Get-MacBytes $cfg.wifi 'wifi' } else { $null }
$btBytes   = if (-not $WifiOnly -and $cfg.bt) { Get-MacBytes $cfg.bt 'bt' } else { $null }

# Empty bt -> CSPRNG unicast, locally administered (bit1=1, bit0=0), generated once and saved to macs.txt.
# Empty wifi -> no generation: the file is left absent/removed, driver generic MAC applies.
$rng = [Security.Cryptography.RandomNumberGenerator]::Create()
function New-RandomMac {
    $b = [byte[]]::new(6)
    $rng.GetBytes($b)
    $b[0] = ($b[0] -band 0xFC) -bor 0x02
    , $b
}
$generated = @{}
if (-not $WifiOnly -and -not $btBytes) { $btBytes = New-RandomMac; $generated.bt = $btBytes }
$rng.Dispose()

if ($generated.Count -gt 0) {
    $newLines = [Collections.Generic.List[string]]::new()
    $done = @{}
    foreach ($line in $lines) {
        $m = [regex]::Match($line, '^\s*(wifi|bt)\s*=')
        if ($m.Success -and $generated.ContainsKey($m.Groups[1].Value)) {
            $k = $m.Groups[1].Value
            $newLines.Add("$k=$(Get-Colon $generated[$k])"); $done[$k] = $true
        } else { $newLines.Add($line) }
    }
    foreach ($k in $generated.Keys) { if (-not $done.ContainsKey($k)) { $newLines.Add("$k=$(Get-Colon $generated[$k])") } }
    if ($PSCmdlet.ShouldProcess($ConfigPath, "save generated: $((@($generated.Keys) | Sort-Object) -join ', ')")) {
        [IO.File]::WriteAllText($ConfigPath, (($newLines -join "`r`n") + "`r`n"), [Text.Encoding]::ASCII)
    }
    foreach ($k in $generated.Keys) { Write-Host "generated $k : $(Get-Masked $generated[$k]) (saved to macs.txt)" }
}

$changed = $false

# Wi-Fi
if ($wifiBytes) {
    $text = Get-Colon $wifiBytes
    if ($PSCmdlet.ShouldProcess($WifiFile, "write $(Get-Masked $wifiBytes)")) {
        if ((Test-Path -LiteralPath $WifiFile) -and -not (Test-Path -LiteralPath $WifiBackup)) { Copy-Item -LiteralPath $WifiFile -Destination $WifiBackup }
        Invoke-FileWrite $WifiFile { [IO.File]::WriteAllBytes($WifiFile, [Text.Encoding]::ASCII.GetBytes($text)) }
        if ($LegacySystem32) { Invoke-FileWrite $WifiLegacy { [IO.File]::WriteAllBytes($WifiLegacy, [Text.Encoding]::ASCII.GetBytes($text)) } }
        $changed = $true
    }
    $wifiMsg = "set $(Get-Masked $wifiBytes)"
} else {
    if (Test-Path -LiteralPath $WifiFile) {
        if ($PSCmdlet.ShouldProcess($WifiFile, 'delete (generic)')) {
            $sddl = (Get-Acl -LiteralPath $WifiFile).Sddl
            icacls $WifiFile /grant '*S-1-5-32-544:(M)' | Out-Null
            Remove-Item -LiteralPath $WifiFile -Force
            $changed = $true
        }
    }
    $wifiMsg = 'generic (file removed)'
}
Write-Host "wifi : $wifiMsg"

# BT
if ($WifiOnly) {
    Write-Host 'bt   : skipped (-WifiOnly)'
} else {
    if (Test-Path -LiteralPath $BtProvision) {
        Write-Warning "$BtProvision exists: it takes priority over NVM tag 2. Not touched."
    }
    $files = @(Get-ChildItem -LiteralPath $StoreRoot -Directory -Filter 'qcbtfmuart7180.inf_*' -ErrorAction SilentlyContinue |
        ForEach-Object { foreach ($n in $BtNames) { Join-Path $_.FullName $n } } |
        Where-Object { Test-Path -LiteralPath $_ -PathType Leaf })
    if ($files.Count -eq 0) { throw 'no qcbtfmuart7180 crnv32*.bin in DriverStore (BT package not installed?)' }

    $val = if ($btBytes) { [byte[]]($btBytes[5..0]) } else { $BtPlaceholder }
    $btMsg = if ($btBytes) { "set $(Get-Masked $btBytes)" } else { 'generic (placeholder)' }

    foreach ($f in $files) {
        $cur = [IO.File]::ReadAllBytes($f)
        if ($cur.Length -ne $BtSize) { throw "${f}: size $($cur.Length), expected $BtSize" }
        $orig = "$f.garnet-orig"
        if (-not (Test-Path -LiteralPath $orig) -and $PSCmdlet.ShouldProcess($orig, 'backup')) {
            Copy-Item -LiteralPath $f -Destination $orig
        }
        $ref = if (Test-Path -LiteralPath $orig) { [IO.File]::ReadAllBytes($orig) } else { $cur }
        if ($ref.Length -ne $BtSize) { throw "${orig}: size mismatch" }
        for ($i = 0; $i -lt $cur.Length; $i++) {
            if (($i -lt $BtOffset -or $i -ge $BtOffset + 6) -and $cur[$i] -ne $ref[$i]) {
                throw "${f}: byte $i differs from backup, layout unexpected; not patched"
            }
        }
        $new = $cur.Clone()
        [Array]::Copy($val, 0, $new, $BtOffset, 6)
        if ($PSCmdlet.ShouldProcess($f, "BT tag 2 $btMsg")) {
            [IO.File]::WriteAllBytes($f, $new)
            $rb = [IO.File]::ReadAllBytes($f)
            if ([Convert]::ToBase64String($rb) -ne [Convert]::ToBase64String($new)) { throw "${f}: readback mismatch" }
            $changed = $true
        }
    }
    Write-Host "bt   : $btMsg ($($files.Count) NVM file(s))"
}

if ($changed) { Write-Host 'REBOOT REQUIRED.' }
elseif ($WhatIfPreference) { Write-Host 'WhatIf: no changes made.' }
