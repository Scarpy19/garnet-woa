# Boot WPP autologger for qcsubsys7280 (WPP_GLOBAL_Control GUID = WppRecorder {8601dcb7-ca1a-48b7-91b4-e113b7d2a655}, verified 2026-12-07).
param([guid]$ProviderGuid='8601dcb7-ca1a-48b7-91b4-e113b7d2a655', [switch]$Remove)
$ErrorActionPreference = 'Stop'
$name = 'GarnetQcsubsys7280'
$base = "HKLM:\SYSTEM\CurrentControlSet\Control\WMI\Autologger\$name"
if ($Remove) {
    if (Test-Path $base) { Remove-Item $base -Recurse }
    return
}
New-Item $base -Force | Out-Null
New-ItemProperty $base -Name Start -PropertyType DWord -Value 1 -Force | Out-Null
New-ItemProperty $base -Name Guid -PropertyType String -Value '{6202d9d4-b38c-4a56-a9eb-641f1db06aad}' -Force | Out-Null
New-ItemProperty $base -Name FileName -PropertyType String -Value 'C:\drivers\qcsubsys-boot.etl' -Force | Out-Null
$provider = Join-Path $base "{$ProviderGuid}"
New-Item $provider -Force | Out-Null
New-ItemProperty $provider -Name Enabled -PropertyType DWord -Value 1 -Force | Out-Null
New-ItemProperty $provider -Name EnableLevel -PropertyType DWord -Value 0xff -Force | Out-Null
New-ItemProperty $provider -Name EnableFlags -PropertyType DWord -Value 0xffffffff -Force | Out-Null
New-ItemProperty $provider -Name MatchAnyKeyword -PropertyType QWord -Value ([long]::MaxValue) -Force | Out-Null
