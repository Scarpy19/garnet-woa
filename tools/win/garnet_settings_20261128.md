# garnet Windows settings — 2026-11-28 (G43)

Applied over `ssh garnet` (PowerShell admin), RAM-loaded Windows 23H2. Read → set → read-back for each item.
No reboot, no BT/network adapter changes, no driver changes, no log clearing. `Write-VolumeCache C` executed.

## Rollback record

| Setting | Previous | New | Revert command |
|---|---|---|---|
| `HKLM:\SYSTEM\CurrentControlSet\Control\CrashControl\AutoReboot` (DWORD) | 1 | 0 | `New-ItemProperty -Path "HKLM:\SYSTEM\CurrentControlSet\Control\CrashControl" -Name AutoReboot -Value 1 -PropertyType DWord -Force` |
| `...\CrashControl\CrashDumpEnabled` (report only, unchanged) | 3 | 3 | none |
| Autochk exclusion: `HKLM\SYSTEM\CurrentControlSet\Control\Session Manager\BootExecute` | `autocheck autochk *` | `autocheck autochk /k:C *` | `chkntfs /d` (restores default `autocheck autochk *`) |
| `chkntfs C:` (report) | `The type of the file system is NTFS.` / `C: is not dirty.` | same | none |
| `fsutil dirty query C:` (report) | `Volume - C: is NOT Dirty` | same | none |
| Hibernate (`powercfg /h off`) | hiberfil.sys absent; `powercfg /a`: Hibernate available | hiberfil.sys absent; `powercfg /a`: `Hibernation has not been enabled.` | `powercfg /h on` |
| `...\Policies\Microsoft\Windows\WindowsUpdate\TargetReleaseVersion` (DWORD) | absent | 1 | `Remove-ItemProperty -Path $wu -Name TargetReleaseVersion` |
| `...\WindowsUpdate\ProductVersion` (String) | absent | `Windows 11` | `Remove-ItemProperty -Path $wu -Name ProductVersion` |
| `...\WindowsUpdate\TargetReleaseVersionInfo` (String) | absent | `23H2` | `Remove-ItemProperty -Path $wu -Name TargetReleaseVersionInfo` |
| `...\WindowsUpdate\ExcludeWUDriversInQualityUpdate` (DWORD) | 1 | 1 (already correct; re-asserted) | keep 1 |
| `...\WindowsUpdate\AU\NoAutoRebootWithLoggedOnUsers` (DWORD) | 1 | 1 (already correct; re-asserted) | keep 1 |
| `HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\DriverSearching\SearchOrderConfig` (DWORD) | 1 | 0 | `New-ItemProperty ... -Name SearchOrderConfig -Value 1 -PropertyType DWord -Force` |
| `HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Device Metadata\PreventDeviceMetadataFromNetwork` (DWORD) | 0 | 1 | `New-ItemProperty ... -Name PreventDeviceMetadataFromNetwork -Value 0 -PropertyType DWord -Force` |
| Power plan USB selective suspend (`SUB_USB 2a737441… / 48e6b7a6…`, set 2026-11-30) | AC=1 DC=1 | AC=0 DC=0 (survives SUTOUG PD-charger unplug; docs/archive/informes/VBUS_OTG.md) | `powercfg /setacvalueindex SCHEME_CURRENT 2a737441-1930-4402-8d77-b2bebba308a3 48e6b7a6-50f5-4782-a5d4-53bb8f07e226 1; powercfg /setdcvalueindex SCHEME_CURRENT 2a737441-1930-4402-8d77-b2bebba308a3 48e6b7a6-50f5-4782-a5d4-53bb8f07e226 1; powercfg /setactive SCHEME_CURRENT` |

`$wu` = `HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate`. Full revert: `tools/win/revert_garnet_settings.ps1` (not run).

## Report-only (unchanged)

- Active scheme: `381b4222-f694-41f0-9685-ff5bb260df2e` (Balanced).
- Display off (`SUB_VIDEO\VIDEOIDLE`): AC `0x4b0` (1200 s / 20 min), DC `0xb4` (180 s / 3 min).
- Sleep (`SUB_SLEEP\STANDBYIDLE`): AC `0x4b0` (20 min), DC `0xb4` (3 min).
- PBUTTONACTION (`5ca83367-...`): not present in current scheme. `SUB_BUTTONS` exposes only `UIBUTTON_ACTION` (Start menu power button): AC/DC `0x0` = Sleep.
- `w32tm /query /source`: error `0x80070426` — Windows Time service not started.
- `wuauserv`: Running.

## Notes

- `chkntfs /x C:` rewrites BootExecute to `/k:C` (autochk exclusion for C only).
- hiberfil.sys was already absent before `powercfg /h off`; the meaningful verification is `powercfg /a` no longer listing Hibernate as available.
- `powercfg /h off` also disables Fast Startup (fine: firmware is RAM-loaded; resume from hibernation is not wanted).
