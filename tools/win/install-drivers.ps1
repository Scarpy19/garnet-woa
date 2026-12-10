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
$packages = @('qcgpio7280','qcspmi8380','qcpmicgpio7280','qcgpi7280','qcspi8380','qcuart7180',
    'qcsubsys7280','qcpdsr','qcipcc','qcipcrouter7280','qcrpen','qcglink7280','qcpmicglink8280','qcbattminiclass8280',
    'qcpmic','amssstats','qcwlan7180','qcbtaddvscregistry7180','qcbt7180')
$services = @{ qcpmic='qcpmic'; qcipcc='qcipcc' }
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
    & pnputil.exe @Arguments
    # 259: nothing to update; 3010: reboot required
    if ($LASTEXITCODE -notin @(0,259,3010)) { throw "pnputil $($Arguments -join ' ') failed ($LASTEXITCODE)" }
}
# A Microsoft-signed qcglink8280 outranks the test-signed package, so force the binding.
function Set-GlinkBinding {
    param([string]$Inf)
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
    if (-not [GarnetNewDev]::UpdateDriverForPlugAndPlayDevicesW([IntPtr]::Zero, 'ACPI\QCOM0684', $Inf, 1, [ref]$reboot)) {
        throw "UpdateDriverForPlugAndPlayDevicesW failed: $([Runtime.InteropServices.Marshal]::GetLastWin32Error())"
    }
    if ($reboot) { Write-Warning 'GLINK binding requires a reboot.' }
}
$amssScript = Join-Path $PSScriptRoot 'Install-GarnetAmssStats.ps1'
$macScript = Join-Path $PSScriptRoot 'Install-GarnetWlanMac.ps1'
foreach ($helper in $amssScript, $macScript) {
    if (-not (Test-Path -LiteralPath $helper)) { throw "Copy $helper next to this script." }
}
function Set-DriverStoreFile {
    param([string]$From, [string]$To)
    & takeown.exe /f $To | Out-Null
    & icacls.exe $To /grant '*S-1-5-32-544:F' | Out-Null
    Copy-Item -LiteralPath $From -Destination $To -Force
    if ((Get-FileHash -LiteralPath $To).Hash -ne (Get-FileHash -LiteralPath $From).Hash) { throw "Copy verification failed: $To" }
    Write-VolumeCache C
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
                Set-GlinkBinding $old.FullName
            }
            continue
        }
        $state = Join-Path "$backupRoot\$name" 'ImagePath.json'
        if (Test-Path $state) {
            $saved = Get-Content -Raw $state | ConvertFrom-Json
            if ($PSCmdlet.ShouldProcess($saved.Path, "Restore $($saved.Name) ImagePath")) {
                $dest = Join-Path $env:SystemRoot ($saved.Value -replace '^\\SystemRoot\\','')
                if (-not [IO.Path]::IsPathRooted($dest)) { $dest = Join-Path $env:SystemRoot $dest }
                $orig = Join-Path $backupRoot "$name\orig.sys"
                if (-not (Test-Path -LiteralPath $orig)) { throw "Missing boot-driver backup: $orig" }
                Set-DriverStoreFile $orig $dest
                Set-ItemProperty -LiteralPath $saved.Path -Name ImagePath -Value $saved.Value
            }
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
    $password = Read-Host 'PFX password' -AsSecureString
    $cert = Get-PfxCertificate -FilePath $PfxPath -Password $password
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
    # qcpmic / qcipcc: no INF of their own; the patched SYS replaces the installed stock one.
    if ($services.ContainsKey($name)) {
        $reg = "HKLM:\SYSTEM\CurrentControlSet\Services\$($services[$name])"
        $prop = Get-ItemProperty -LiteralPath $reg -Name ImagePath -ErrorAction SilentlyContinue
        if (-not $prop) {
            Write-Warning "$name NOT PATCHED: service $($services[$name]) is not installed. Install its stock package first (docs/DRIVER_KIT.md), then rerun with -Package $name."
            continue
        }
        $dest = Join-Path $env:SystemRoot ($prop.ImagePath -replace '^\\SystemRoot\\','')
        if (-not [IO.Path]::IsPathRooted($dest)) { $dest = Join-Path $env:SystemRoot $dest }
        if ($PSCmdlet.ShouldProcess($dest, "Replace with patched $name SYS")) {
            $files = @(Get-ChildItem -LiteralPath $source -Filter '*.sys' -File)
            if ($files.Count -ne 1) { throw "$name output must hold exactly one SYS." }
            $state = Join-Path $backupRoot $name
            New-Item -ItemType Directory -Force -Path $state | Out-Null
            $signed = Join-Path $state $files[0].Name
            Copy-Item -LiteralPath $files[0].FullName -Destination $signed -Force
            $result = Set-AuthenticodeSignature -LiteralPath $signed -Certificate $cert -HashAlgorithm SHA256
            if ($result.Status -ne 'Valid') { throw "Signing failed for $($files[0].Name): $($result.Status)" }
            if ((Get-FileHash -LiteralPath $dest).Hash -eq (Get-FileHash -LiteralPath $signed).Hash) {
                Write-Host "$name already patched."
                continue
            }
            $statePath = Join-Path $state 'ImagePath.json'
            if (-not (Test-Path -LiteralPath $statePath)) {
                @{Name=$services[$name]; Path=$reg; Value=$prop.ImagePath} | ConvertTo-Json | Set-Content -LiteralPath $statePath
            }
            $orig = Join-Path $state 'orig.sys'
            if (-not (Test-Path -LiteralPath $orig)) { Copy-Item -LiteralPath $dest -Destination $orig }
            Set-DriverStoreFile $signed $dest
            Write-Host "$name patched; reboot to load."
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
        if (Get-Command New-FileCatalog -ErrorAction SilentlyContinue) {
            if (Test-Path $cat) { Remove-Item -LiteralPath $cat -Force }
            New-FileCatalog -Path $stage -CatalogFilePath $cat -CatalogVersion 2.0 | Out-Null
        } elseif (Get-Command Inf2Cat.exe -ErrorAction SilentlyContinue) {
            & (Get-Command Inf2Cat.exe).Source /driver:$stage /os:10_ARM64
            if ($LASTEXITCODE -ne 0) { throw "Inf2Cat failed for $name ($LASTEXITCODE)" }
        } else {
            throw 'New-FileCatalog and Inf2Cat.exe unavailable.'
        }
        foreach ($file in @((Get-ChildItem -LiteralPath $stage -Filter '*.sys' -File)) + @(Get-Item -LiteralPath $cat)) {
            $result = Set-AuthenticodeSignature -LiteralPath $file.FullName -Certificate $cert -HashAlgorithm SHA256
            if ($result.Status -ne 'Valid') { throw "Signing failed for $($file.Name): $($result.Status)" }
        }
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
                Set-GlinkBinding $inf.FullName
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
            & pnputil.exe /add-driver $inf.FullName /install
            if ($LASTEXITCODE -notin @(0,3010)) { throw "pnputil failed for $name ($LASTEXITCODE)" }
        }
        if ($name -eq 'qcwlan7180') {
            $mac = Join-Path $source 'macaddress.txt'
            if (Test-Path -LiteralPath $mac) { & $macScript -MacFile $mac }
        }
    }
}
