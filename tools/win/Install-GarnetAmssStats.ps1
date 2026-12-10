# Installs or replaces the GarnetAmssStats driver (\Device\AMSSStats, needed by qcwlan7180).
# Elevated; a replacement takes effect next boot. Called by install-drivers.ps1; usable alone.
#   .\Install-GarnetAmssStats.ps1 -Sys <kit>\amssstats\amssstats.sys -CertThumbprint <t> [-WhatIf]
#   .\Install-GarnetAmssStats.ps1 -Rollback [-WhatIf]
[CmdletBinding(SupportsShouldProcess=$true)]
param(
    [string]$Sys,
    [string]$CertThumbprint,
    [Security.Cryptography.X509Certificates.X509Certificate2]$Certificate,
    [switch]$Rollback
)
$ErrorActionPreference = 'Stop'
$service = 'GarnetAmssStats'
$dest = "$env:SystemRoot\System32\drivers\amssstats.sys"
$state = 'C:\drivers\garnet-driver-backup\amssstats'
$backup = "$state\amssstats.sys"
$created = "$state\service-created"
$exists = [bool](Get-Service -Name $service -ErrorAction SilentlyContinue)

# A loaded driver file cannot be overwritten, but it can be renamed.
function Set-DriverFile($from) {
    $aside = $null
    if (Test-Path -LiteralPath $dest) {
        $aside = "$dest.old-$(Get-Date -Format yyyyMMddHHmmss)"
        Move-Item -LiteralPath $dest -Destination $aside
    }
    try { Copy-Item -LiteralPath $from -Destination $dest }
    catch { if ($aside) { Move-Item -LiteralPath $aside -Destination $dest }; throw }
    if ((Get-FileHash -LiteralPath $dest).Hash -ne (Get-FileHash -LiteralPath $from).Hash) { throw 'Copy verification failed.' }
}

if ($Rollback) {
    if (Test-Path -LiteralPath $created) {
        if ($PSCmdlet.ShouldProcess($service, 'Delete service created by this script')) {
            & sc.exe delete $service
            if ($LASTEXITCODE -ne 0) { throw "sc delete failed ($LASTEXITCODE)" }
            Remove-Item -LiteralPath $created
            'Reboot to unload.'
        }
    } elseif (Test-Path -LiteralPath $backup) {
        if ($PSCmdlet.ShouldProcess($dest, 'Restore previous driver')) {
            Set-DriverFile $backup
            Write-VolumeCache C
            "Restored $((Get-FileHash -LiteralPath $dest).Hash). Reboot to apply."
        }
    } else { Write-Warning 'No AMSSStats backup; nothing restored.' }
    return
}

if (-not $Sys -or -not (Test-Path -LiteralPath $Sys -PathType Leaf)) { throw 'Specify -Sys <amssstats.sys>.' }
if (-not $Certificate) {
    if (-not $CertThumbprint) { throw 'Specify -CertThumbprint.' }
    $Certificate = Get-Item "Cert:\LocalMachine\My\$($CertThumbprint.Replace(' ',''))"
}
if ($PSCmdlet.ShouldProcess($dest, "Sign and install $Sys")) {
    New-Item -ItemType Directory -Force -Path $state | Out-Null
    $signed = "$state\amssstats.new.sys"
    Copy-Item -LiteralPath $Sys -Destination $signed -Force
    $r = Set-AuthenticodeSignature -LiteralPath $signed -Certificate $Certificate -HashAlgorithm SHA256
    if ($r.Status -ne 'Valid') { throw "Signing failed: $($r.Status)" }
    if ($exists -and -not (Test-Path -LiteralPath $backup) -and -not (Test-Path -LiteralPath $created)) {
        Copy-Item -LiteralPath $dest -Destination $backup
    }
    Set-DriverFile $signed
    if (-not $exists) {
        & sc.exe create $service type= kernel start= system group= Base binPath= System32\drivers\amssstats.sys
        if ($LASTEXITCODE -ne 0) { throw "sc create failed ($LASTEXITCODE)" }
        New-Item -ItemType File -Force -Path $created | Out-Null
        & sc.exe start $service
        if ($LASTEXITCODE -ne 0) { Write-Warning "Service start failed ($LASTEXITCODE); check after reboot." }
    }
    Write-VolumeCache C
    "Installed $((Get-FileHash -LiteralPath $dest).Hash). Reboot to apply."
}
