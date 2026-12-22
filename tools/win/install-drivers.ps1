[CmdletBinding(SupportsShouldProcess=$true)]
param(
    [Parameter(Mandatory=$true)][string]$KitDir,
    [string]$CertThumbprint,
    [string]$PfxPath,
    [switch]$Rollback,
    [string[]]$Package
)
$ErrorActionPreference = 'Stop'
# Unmodified Microsoft-signed packages: installed as published, never re-signed.
$stock = @('qcgpio7280','qcspmi8380','qcpmicgpio7280','qcgpi7280','qcspi8380','qcuart7180','qcrpen','qcpmicglink8280','qcbattminiclass8280','qcbtaddvscregistry7180')
# minipep before qcspi8380: the SPI device must find its power plugin registered.
$packages = @('qcgpio7280','qcspmi8380','qcgpi7280','minipep','qcspi8380','ft3683touch','qcuart7180',
    'qcpmic','qcpmicgpio7280','qcipcc','qcrpen','qcglink7280','qcpmicglink8280','qcbattminiclass8280','qcipcrouter7280','qcsubsys7280','qcpdsr',
    'amssstats','qcwlan7180','qcbtaddvscregistry7180','qcbt7180')
$backupRoot = 'C:\drivers\garnet-driver-backup'

if (-not [Environment]::Is64BitOperatingSystem -or
    -not ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    throw 'Run in elevated 64-bit PowerShell on the running Windows installation.'
}
if (-not (Test-Path -LiteralPath $KitDir -PathType Container)) { throw "Kit directory not found: $KitDir" }
$KitDir = (Resolve-Path -LiteralPath $KitDir).Path
if ($Package) {
    $unknown = @($Package | Where-Object { $_ -notin $packages })
    if ($unknown) { throw "Unknown package(s): $($unknown -join ', ')" }
    $packages = @($packages | Where-Object { $_ -in $Package })
}
$glinkId = 'ACPI\QCOM0684\0'
function Get-GlinkInf {
    (Get-PnpDeviceProperty -InstanceId $glinkId -KeyName 'DEVPKEY_Device_DriverInfPath' -ErrorAction SilentlyContinue).Data
}
function Invoke-PnpUtil {
    param([string[]]$Arguments)
    & pnputil.exe @Arguments | Out-Host
    # 259: nothing to update; 3010: reboot required
    if ($LASTEXITCODE -notin @(0,259,3010)) { throw "pnputil $($Arguments -join ' ') failed ($LASTEXITCODE)" }
}
# For packages that a Microsoft-signed driver could outrank (qcglink8280, inbox genpass on IPCC).
function Set-ForcedBinding {
    param([string]$HardwareId, [string]$Inf)
    if (-not ('GarnetNewDev' -as [type])) {
        Add-Type @'
using System;
using System.Runtime.InteropServices;
public static class GarnetNewDev {
    [DllImport("newdev.dll", CharSet=CharSet.Unicode, SetLastError=true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    public static extern bool UpdateDriverForPlugAndPlayDevicesW(
        IntPtr hwndParent, string hardwareId, string fullInfPath, uint flags,
        [MarshalAs(UnmanagedType.Bool)] out bool rebootRequired);
}
'@
    }
    $reboot = $false
    if (-not [GarnetNewDev]::UpdateDriverForPlugAndPlayDevicesW([IntPtr]::Zero, $HardwareId, $Inf, 1, [ref]$reboot)) {
        throw "UpdateDriverForPlugAndPlayDevicesW failed: $([Runtime.InteropServices.Marshal]::GetLastWin32Error())"
    }
    if ($reboot) { Write-Warning "$HardwareId binding requires a reboot." }
}
$amssScript = Join-Path $PSScriptRoot 'Install-GarnetAmssStats.ps1'
$macScript = Join-Path $PSScriptRoot 'Install-GarnetWlanMac.ps1'
foreach ($helper in $amssScript, $macScript) {
    if (-not (Test-Path -LiteralPath $helper)) { throw "Copy $helper next to this script." }
}
if ($Rollback) {
    foreach ($name in $packages) {
        if ($name -eq 'amssstats') { & $amssScript -Rollback; continue }
        if ($name -eq 'qcwlan7180') { & $macScript -Rollback; continue }
        if ($name -eq 'qcglink7280') {
            $old = Get-ChildItem -Path "$backupRoot\$name\previous\*.inf" -ErrorAction SilentlyContinue | Select-Object -First 1
            if (-not $old) { Write-Warning 'No previous GLINK package saved; nothing restored.'; continue }
            if ($PSCmdlet.ShouldProcess($glinkId, "Restore previous GLINK package $($old.Name)")) {
                Invoke-PnpUtil @('/add-driver', $old.FullName)
                Set-ForcedBinding 'ACPI\QCOM0684' $old.FullName
            }
            continue
        }
    }
    return
}
if ([bool]$CertThumbprint -eq [bool]$PfxPath) { throw 'Specify exactly one of -CertThumbprint or -PfxPath.' }
$cert = $null
if ($CertThumbprint) {
    $cert = Get-Item "Cert:\LocalMachine\My\$($CertThumbprint.Replace(' ',''))" -ErrorAction Stop
    if (-not $cert.HasPrivateKey) { throw 'Selected LocalMachine\My certificate has no private key.' }
} else {
    if (-not (Test-Path -LiteralPath $PfxPath -PathType Leaf)) { throw "PFX not found: $PfxPath" }
    $cert = Get-PfxCertificate -FilePath $PfxPath  # asks for the password; Windows PowerShell 5.1 has no -Password
    if (-not $cert.HasPrivateKey) { throw 'PFX certificate has no private key.' }
}

foreach ($name in $packages) {
    $source = Join-Path $KitDir $name
    if (-not (Test-Path -LiteralPath $source -PathType Container)) { throw "Missing package output: $source" }
    if ($name -eq 'amssstats') {
        if ($PSCmdlet.ShouldProcess('GarnetAmssStats', 'Install driver')) {
            & $amssScript -Sys (Join-Path $source 'amssstats.sys') -Certificate $cert
        }
        continue
    }
    if ($name -in $stock) {
        $inf = @(Get-ChildItem -LiteralPath $source -Filter *.inf)
        if ($inf.Count -ne 1) { throw "Expected one INF in $source" }
        if ($PSCmdlet.ShouldProcess($name, 'Install unmodified package')) {
            Invoke-PnpUtil @('/add-driver', $inf[0].FullName, '/install')
        }
        continue
    }
    $glink = $name -eq 'qcglink7280'
    $stage = if ($glink) { "C:\drivers\garnet-kit\$name" } else { "C:\drivers\$name" }
    if ($PSCmdlet.ShouldProcess($stage, "Stage and install $name")) {
        if ($glink -and (Test-Path -LiteralPath $stage)) { Remove-Item -LiteralPath $stage -Recurse -Force }
        New-Item -ItemType Directory -Force -Path $stage | Out-Null
        if ($glink) {
            # Only INF and SYS belong in the catalog (not rollback-8280\).
            Copy-Item -LiteralPath "$source\qcglink7280.inf","$source\qcglink7280.sys" -Destination $stage
        } else {
            Copy-Item -Path (Join-Path $source '*') -Destination $stage -Exclude 'macaddress.txt' -Recurse -Force
        }
        $inf = Get-ChildItem -LiteralPath $stage -Filter '*.inf' -File | Select-Object -First 1
        if (-not $inf) { Write-Warning "$name has no INF; staged only, skipped pnputil."; continue }
        $cat = Join-Path $stage ([IO.Path]::ChangeExtension($inf.Name, '.cat'))
        function Set-Signature([string]$Path) {
            $result = Set-AuthenticodeSignature -LiteralPath $Path -Certificate $cert -HashAlgorithm SHA256
            if ($result.Status -ne 'Valid') { throw "Signing failed for ${Path}: $($result.Status)" }
        }
        # Sign the SYS first: the catalog must describe the final files, and not itself.
        if (Test-Path -LiteralPath $cat) { Remove-Item -LiteralPath $cat -Force }
        Get-ChildItem -LiteralPath $stage -Filter '*.sys' -File | ForEach-Object { Set-Signature $_.FullName }
        if (Get-Command New-FileCatalog -ErrorAction SilentlyContinue) {
            $newCat = Join-Path (Split-Path $stage) "$name.cat"
            New-FileCatalog -Path $stage -CatalogFilePath $newCat -CatalogVersion 2.0 | Out-Null
            Move-Item -LiteralPath $newCat -Destination $cat -Force
        } elseif (Get-Command Inf2Cat.exe -ErrorAction SilentlyContinue) {
            & (Get-Command Inf2Cat.exe).Source /driver:$stage /os:10_ARM64
            if ($LASTEXITCODE -ne 0) { throw "Inf2Cat failed for $name ($LASTEXITCODE)" }
        } else {
            throw 'New-FileCatalog and Inf2Cat.exe unavailable.'
        }
        Set-Signature $cat
        if ($glink) {
            if (Get-PnpDevice -InstanceId $glinkId -PresentOnly -ErrorAction SilentlyContinue) {
                $newHash = (Get-FileHash -LiteralPath $inf.FullName -Algorithm SHA256).Hash
                $old = Get-GlinkInf
                if ($old -notmatch '^oem\d+\.inf$' -or
                    (Get-FileHash -LiteralPath "$env:SystemRoot\INF\$old" -Algorithm SHA256).Hash -eq $newHash) { $old = $null }
                $previous = "$backupRoot\$name\previous"
                if ($old -and -not (Test-Path -LiteralPath $previous)) {
                    New-Item -ItemType Directory -Force -Path $previous | Out-Null
                    Invoke-PnpUtil @('/export-driver', $old, $previous)
                }
                Invoke-PnpUtil @('/add-driver', $inf.FullName)
                Set-ForcedBinding 'ACPI\QCOM0684' $inf.FullName
                $bound = Get-GlinkInf
                if (-not $bound -or (Get-FileHash -LiteralPath "$env:SystemRoot\INF\$bound" -Algorithm SHA256).Hash -ne $newHash) {
                    throw "GLINK binding not confirmed (bound: $bound); old package retained."
                }
                Write-Host "GLINK bound: $bound"
                if ($old) { Invoke-PnpUtil @('/delete-driver', $old) }
            } else {
                Write-Warning 'QCOM0684 absent (image without GLINK): package staged only. Rerun on an image with ADSP.'
                Invoke-PnpUtil @('/add-driver', $inf.FullName, '/install')
            }
            # Earlier manual setups: the rescue task would restore the old SYS.
            Unregister-ScheduledTask -TaskName GarnetGlink7280Rescue -Confirm:$false -ErrorAction SilentlyContinue
            Disable-ScheduledTask -TaskName GarnetGlinkBootFix -ErrorAction SilentlyContinue | Out-Null
        } else {
            Invoke-PnpUtil @('/add-driver', $inf.FullName, '/install')
            if ($name -eq 'qcipcc') {
                $bound = (Get-PnpDeviceProperty -InstanceId 'ACPI\QCOM06C2\0' -KeyName 'DEVPKEY_Device_DriverInfPath' -ErrorAction SilentlyContinue).Data
                Write-Host "IPCC bound: $bound"
                if ($bound -and $bound -notlike 'oem*') { Set-ForcedBinding 'ACPI\QCOM06C2' $inf.FullName }
            }
        }
        if ($name -eq 'qcwlan7180') {
            $mac = Join-Path $source 'macaddress.txt'
            if (Test-Path -LiteralPath $mac) { & $macScript -MacFile $mac }
        }
    }
}
