# Revert of garnet Windows settings applied 2026-11-28 (G43).
# NOT EXECUTED. Run manually on the phone only if rollback is needed.
# Scope: HKLM values + chkntfs exclusion + hibernate. No reboot, no driver changes,
# no BT/network adapter changes, no log clearing.

$ErrorActionPreference = "Stop"

# 1) BSOD stays on screen -> restore auto-reboot
New-ItemProperty -Path "HKLM:\SYSTEM\CurrentControlSet\Control\CrashControl" -Name AutoReboot -Value 1 -PropertyType DWord -Force | Out-Null

# 2) Autochk: restore default (check all drives)
chkntfs /d

# 3) Hibernate back on (hiberfil.sys was already absent; powercfg /a listed Hibernate available)
powercfg /h on

# 4) Windows Update policies
$wu = "HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate"
# These three were absent before; remove them.
Remove-ItemProperty -Path $wu -Name TargetReleaseVersion -ErrorAction SilentlyContinue
Remove-ItemProperty -Path $wu -Name ProductVersion -ErrorAction SilentlyContinue
Remove-ItemProperty -Path $wu -Name TargetReleaseVersionInfo -ErrorAction SilentlyContinue
# These two existed as 1 before; restore to 1 (do not remove).
New-ItemProperty -Path $wu -Name ExcludeWUDriversInQualityUpdate -Value 1 -PropertyType DWord -Force | Out-Null
New-ItemProperty -Path "$wu\AU" -Name NoAutoRebootWithLoggedOnUsers -Value 1 -PropertyType DWord -Force | Out-Null

# 5) Driver search / device metadata
New-ItemProperty -Path "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\DriverSearching" -Name SearchOrderConfig -Value 1 -PropertyType DWord -Force | Out-Null
New-ItemProperty -Path "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Device Metadata" -Name PreventDeviceMetadataFromNetwork -Value 0 -PropertyType DWord -Force | Out-Null

Write-Output "Revert done. Verify: AutoReboot=1, BootExecute=autocheck autochk *, SearchOrderConfig=1, PreventDeviceMetadataFromNetwork=0."
