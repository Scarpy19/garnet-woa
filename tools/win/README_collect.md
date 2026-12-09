# garnet_collect.ps1 - read-only Windows diagnostics

1. On the phone's Windows 11 23H2 ARM64: open an **elevated** Windows PowerShell 5.1 (or PowerShell 7) window. If elevation is missing the script warns and continues read-only.
2. Paste (do not need to change ExecutionPolicy): `& "$env:USERPROFILE\path\to\garnet_collect.ps1"` or run `powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\garnet_collect.ps1` from this folder.
3. Let it finish (target under 3 minutes); do not close the window. Each section has its own try/catch and elapsed time in `_log.txt`.
4. Output: `%USERPROFILE%\Desktop\garnet_collect_<yyyyMMdd_HHmmss>\` with one `.txt` per section plus `smbios.bin` and `acpi_*.bin`, and a sibling `.zip`.
5. Copy the contents of `00_SUMMARY.txt` into the chat; send other files only when asked. The output is PRIVATE (MACs, serials, user names, firmware) - never upload it publicly.
6. The script only reads the system. It makes no config changes, installs, registry writes, bcdedit /set, powercfg /energy or winsat calls, and uses no network.
7. Expected runtime about 2-3 minutes; slowest steps are `systeminfo`, `driverquery /v` and the WMI driver inventory. Per-section timings are in `_log.txt`.
