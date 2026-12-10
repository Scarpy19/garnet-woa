# Writes the kit's macaddress.txt (17 ASCII bytes, XX:XX:XX:XX:XX:XX) where qcwlan7180 reads it.
# Elevated; takes effect next boot. Called by install-drivers.ps1; usable alone.
#   .\Install-GarnetWlanMac.ps1 -MacFile <kit>\qcwlan7180\macaddress.txt [-WhatIf]
#   .\Install-GarnetWlanMac.ps1 -Rollback [-WhatIf]
[CmdletBinding(SupportsShouldProcess=$true)]
param([string]$MacFile, [switch]$Rollback)
$ErrorActionPreference = 'Stop'
$target = 'C:\Windows\ServiceState\qcwlan\Data\macaddress.txt'
$backup = 'C:\drivers\garnet-driver-backup\wlanmac\macaddress.txt'

if ($Rollback) {
    if (-not (Test-Path -LiteralPath $backup)) { Write-Warning "No MAC backup ($backup); nothing restored."; return }
    $source = $backup
} else {
    if (-not $MacFile) { throw 'Specify -MacFile.' }
    $source = $MacFile
}
$bytes = [IO.File]::ReadAllBytes((Resolve-Path -LiteralPath $source).ProviderPath)
if ([Text.Encoding]::ASCII.GetString($bytes) -notmatch '\A([0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}\z') { throw "$source is not a 17-byte MAC file." }

if (-not $PSCmdlet.ShouldProcess($target, "Write MAC from $source")) { return }
$exists = Test-Path -LiteralPath $target
if ($exists -and -not $Rollback -and -not (Test-Path -LiteralPath $backup)) {
    New-Item -ItemType Directory -Force -Path (Split-Path $backup) | Out-Null
    Copy-Item -LiteralPath $target -Destination $backup
}
# The file is owned by Administrators but only grants them read: grant Modify, then restore the SDDL.
$sddl = $null
if ($exists) {
    $sddl = (Get-Acl -LiteralPath $target).Sddl
    & icacls.exe $target /grant '*S-1-5-32-544:(M)' | Out-Null
}
try {
    if (-not $exists) { New-Item -ItemType Directory -Force -Path (Split-Path $target) | Out-Null }
    [IO.File]::WriteAllBytes($target, $bytes)
} catch {
    if ($exists) { throw }
    # Fresh install: the driver creates directory and file on first start.
    Write-Warning "Cannot create $target yet. Reboot once, then run this script again."
    return
} finally {
    if ($sddl) {
        $acl = New-Object System.Security.AccessControl.FileSecurity
        $acl.SetSecurityDescriptorSddlForm($sddl)
        Set-Acl -LiteralPath $target -AclObject $acl
    }
}
if ([Convert]::ToBase64String([IO.File]::ReadAllBytes($target)) -ne [Convert]::ToBase64String($bytes)) { throw 'Read-back mismatch.' }
Write-VolumeCache C
'Wi-Fi MAC file written and verified. Reboot to apply.'
