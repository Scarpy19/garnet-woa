# Windows cleanup inventory (2026-12-08; applied 2026-12-09)

**Local maintenance, not a reproduction requirement.** Defender/WU/SysMain changes are local operational decisions; user decides scope. Defender/WU/SysMain tweaks, UI lag and rollback: `collect/offtopic/README.md` (off-topic, user 2026-12-09).

Historical pre-apply inventory below (superseded by "Applied 2026-12-09"). Read-only live G79 capture via `ssh garnet-wifi`: `pnputil /enum-drivers`, connected/disconnected `/drivers`, and Services `ImagePath` scan. Version conflict resolved in favor of this capture: qcwlan .4406=oem40 and .4405=oem38, consistent with the recipe log.

## Applied 2026-12-09 (OBSERVED; owner of cleanup facts)

- Scripts: `tools/win/cleanup_20261208.ps1` + `tools/win/cleanup_20261209_final.ps1`. Every package exported first to `C:\garnet\cleanup-backup\drivers\`; rollback `pnputil /add-driver C:\garnet\cleanup-backup\drivers\oemNN\*.inf /install`.
- Deleted 19 unbound packages: oem0, 6, 7, 9, 12, 17, 21, 22, 24, 26–32, 35, 37 (.4404), 38 (.4405). Then oem36 qctftp + oem39 qcpil, with services `QcTftpKmdf` / `qcPILC` deleted. 184 phantom devices removed. 21 packages remain.
- Deleted all ETL/CSV/XML in `C:\garnet` and `C:\drivers` (copies retained in `collect/`). Deleted obsolete `C:\drivers` items: diag/stage dirs, old scripts, smem/smp2p dumps, old `qcwlan7180-garnet` source. Kept `espbridge` (task `GarnetEspSshBridge`), `qcglink7280` (task `GarnetGlink7280Rescue`), `garnet-wpss` (`PDDumpPath`), active package sources + install scripts.
- Deleted `C:\Windows\System32\drivers\macaddress.txt`; driver reads `ServiceState\qcwlan\Data`. Next boot confirms MAC source (owner `MAC_AUTOSOURCE.md`).
- Autologgers `GarnetGapTest` / `GarnetShutdown` removed. `SoftwareDistribution\Download` deletion launched detached; user accepts if unfinished.
- Post-check (OBSERVED, no reboot): Wi-Fi connected, touch OK, no problem devices; `qcwlan`, `qcsubsys`, `GarnetAmssStats` Running.
- Supersedes ASK below: oem37/oem38, oem36/oem39 with service cleanup, `C:\drivers` evidence. `ACPI\QCOM0A0B\1` outcome UNKNOWN.

## KEEP

- oem33 qcsubsys .4408 selected/Started on `ACPI\QCOM0AE2\0`; service `qcsubsys` Running, ImagePath `FileRepository\qcsubsys7280-garnet.inf_arm64_6f5aa7ce984b6559\qcsubsys7280.sys`.
- oem40 qcwlan .4406 selected/Started on `WPSS\VEN_QCOM&DEV_0A28\3&34e9ae7d&0&0`; service `qcwlan` Running, ImagePath `FileRepository\qcwlan7180-garnet.inf_arm64_0bc3f23a43f08781\qcwlan7180.sys`.
- oem34 qcpdsr selected/Started on `ACPI\QCOM06DF\0`; `GarnetAmssStats` and the qcGLINK, qcipcc, qcrpen, PMIC/battery and BT stack are retained.
- oem37 qcwlan .4404: ASK, immediate rollback for .4406; keep until user explicitly releases it.
- `GarnetShutdown` Start=1. Preserve `C:\garnet\wu_backup.json`, `shutdown_trace_backup.json`, `macaddress.servicestate.generic.bak`; keep `C:\drivers\garnet-wpss`, `C:\drivers\gap-boot*.etl` and trace CSV/XML. `C:\Windows\System32\drivers\macaddress.txt` remains ASK until reboot-confirmed.

## DELETE (script only)

- Driver store: oem26–oem31 qcsubsys .4402–.4407 (all Outranked on the sole connected QCOM0AE2 device; none selected; no service ImagePath to their package directories; superseded by oem33 .4408).
- oem32 qcwlan .4403 and oem38 qcwlan .4405 (both Outranked on the connected WLAN device; neither selected; service points to oem40's .4406 directory; superseded).
- oem35 stock qcpil 1.0.1030.0 (Outranked on disconnected PIL node by oem39; no service ImagePath to stock `qcpil.inf`; superseded). oem39 is not deleted because its package directory is referenced by `qcPILC`.
- Phantom-only removals: `ACPI\QCOM04DF\2&daba3ff&0` (PIL, disconnected; oem39) and `ACPI\QCOM06DC\2&daba3ff&0` (TFTP, disconnected; oem36). Keep their packages pending service cleanup: `qcPILC` references qcpil-garnet oem39; stopped `QcTftpKmdf` still references qctftp oem36. `ACPI\QCOM0A0B\1` is Unknown/disconnected with no matching driver; ASK (identity unclear).
- Stale file: move `C:\drivers\start_wpss_deferred_g73.ps1` to `C:\garnet\cleanup-backup\files\` (G78 deferred-START route discarded; observed in C:\drivers). Keep ETL/log evidence and other files until individually reviewed.
- Disabled `GarnetGapTest` (Start=0) autologger. Preserve ETL evidence.
- Run elevated: `tools/win/cleanup_20261208.ps1 -Apply`; without `-Apply` only previews. Before each package deletion, exports to `C:\garnet\cleanup-backup\oemNN\`, then runs `pnputil /delete-driver oemNN.inf`. Rollback: `pnputil /add-driver C:\garnet\cleanup-backup\oemNN\*.inf /install`. File rollback: `Move-Item C:\garnet\cleanup-backup\files\start_wpss_deferred_g73.ps1 C:\drivers\`. Logger rollback: `reg.exe import C:\garnet\cleanup-backup\GarnetGapTest.reg`. Phantom rollback: `pnputil /scan-devices` (or reboot); reinstall the owning exported INF if needed. Script preflights live package presence, connected selections, service paths and task references. No invocation made.

## ASK

- oem37 .4404: immediate qcwlan rollback.
- oem39 qcpil-garnet and oem36 qctftp-garnet: phantom-only devices, but service ImagePaths still reference their packages (`qcPILC`/`QcTftpKmdf`); stopped service is not proof safe to delete.
- `ACPI\QCOM0A0B\1`: unknown identity, no driver match.
- `C:\Windows\System32\drivers\macaddress.txt`: earlier test inconclusive; needs reboot confirmation.
- Other `C:\drivers` content, temp/WER and `SoftwareDistribution\Download` (pending KB5032190): no safe candidate/reference classification; do not remove. `C:\garnet\macs.txt` contains MAC data; preserve pending explicit scrub approval.
- Registry scan found disconnected-class keys including `WPSS` and `json\wpssr`; the exact `Device Parameters\WPSS\ImagePath` and `Mappings\TFTP\Default` values were not verified in this pass.
