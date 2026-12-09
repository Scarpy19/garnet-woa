[CmdletBinding(SupportsShouldProcess=$true)]
param(
    [Parameter(Mandatory=$true)][string]$KitDir,
    [string]$CertThumbprint,
    [string]$PfxPath,
    [switch]$Rollback,
    [string[]]$Package
)
$ErrorActionPreference = 'Stop'
$packages = @('qcsubsys7280','qcpdsr','qcipcc','qcipcrouter7280','qcglink8280','qcpmic','qcwlan7180','qcbt7180')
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
if (-not $Rollback -and 'qcglink8280' -in $packages) {
    throw 'qcglink8280 installation is not implemented: active G7 replacement needs signed ImagePath swap, registry profile, rescue and rollback. See DRIVER_KIT.md.'
}
if ($Rollback) {
    foreach ($name in $packages) {
        $state = Join-Path "$backupRoot\$name" 'ImagePath.json'
        if (Test-Path $state) {
            $saved = Get-Content -Raw $state | ConvertFrom-Json
            if ($PSCmdlet.ShouldProcess($saved.Path, "Restore $($saved.Name) ImagePath")) {
                $dest = Join-Path $env:SystemRoot ($saved.Value -replace '^\\SystemRoot\\','')
                if (-not [IO.Path]::IsPathRooted($dest)) { $dest = Join-Path $env:SystemRoot $dest }
                if (Test-Path -LiteralPath "$dest.garnet.orig") {
                    Copy-Item -LiteralPath "$dest.garnet.orig" -Destination $dest -Force
                } else { throw "Missing boot-driver backup: $dest.garnet.orig" }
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
    $stage = "C:\drivers\$name"
    if ($PSCmdlet.ShouldProcess($stage, "Stage and install $name")) {
        New-Item -ItemType Directory -Force -Path $stage | Out-Null
        Copy-Item -Path (Join-Path $source '*') -Destination $stage -Recurse -Force
        $inf = Get-ChildItem -LiteralPath $stage -Filter '*.inf' -File | Select-Object -First 1
        if (-not $inf) { Write-Warning "$name has no INF; staged only, skipped pnputil."; continue }
        $cat = Join-Path $stage ([IO.Path]::ChangeExtension($inf.Name, '.cat'))
        if (Get-Command Inf2Cat.exe -ErrorAction SilentlyContinue) {
            & (Get-Command Inf2Cat.exe).Source /driver:$stage /os:10_ARM64
            if ($LASTEXITCODE -ne 0) { throw "Inf2Cat failed for $name ($LASTEXITCODE)" }
        } else {
            if (Test-Path $cat) { Remove-Item -LiteralPath $cat -Force }
            New-FileCatalog -Path $stage -CatalogFilePath $cat -CatalogVersion 2.0 | Out-Null
        }
        foreach ($file in @((Get-ChildItem -LiteralPath $stage -Filter '*.sys' -File)) + @(Get-Item -LiteralPath $cat)) {
            $result = Set-AuthenticodeSignature -LiteralPath $file.FullName -Certificate $cert -HashAlgorithm SHA256
            if ($result.Status -ne 'Valid') { throw "Signing failed for $($file.Name): $($result.Status)" }
        }
        & pnputil.exe /add-driver $inf.FullName /install
        if ($LASTEXITCODE -notin @(0,3010)) { throw "pnputil failed for $name ($LASTEXITCODE)" }
        if ($services.ContainsKey($name)) {
            $reg = "HKLM:\SYSTEM\CurrentControlSet\Services\$($services[$name])"
            $prop = Get-ItemProperty -LiteralPath $reg -Name ImagePath
            $sys = Get-ChildItem -LiteralPath $stage -Filter '*.sys' -File | Select-Object -First 1
            if (-not $sys) { throw "$name boot service has no SYS to swap." }
            $statePath = Join-Path $backupRoot "$name\ImagePath.json"
            New-Item -ItemType Directory -Force -Path (Split-Path $statePath) | Out-Null
            if (-not (Test-Path $statePath)) {
                @{Name=$services[$name]; Path=$reg; Value=$prop.ImagePath} | ConvertTo-Json | Set-Content -LiteralPath $statePath
            }
            $dest = Join-Path $env:SystemRoot ($prop.ImagePath -replace '^\\SystemRoot\\','')
            if (-not [IO.Path]::IsPathRooted($dest)) { $dest = Join-Path $env:SystemRoot $dest }
            Copy-Item -LiteralPath $dest -Destination "$dest.garnet.orig" -Force
            Copy-Item -LiteralPath $sys.FullName -Destination $dest -Force
        }
    }
}
