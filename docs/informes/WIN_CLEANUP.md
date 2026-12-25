# Windows cleanup inventory of the 23H2 stick (2026-12-10; cleanup applied 2026-12-09)

**Covers only the 23H2 USB stick, now the rollback.** The main install is 25H2 on the SSD; its driver set is in [driver kit](../DRIVER_KIT.md#verification-status).

**Local maintenance, not a reproduction requirement.** Defender/WU/SysMain changes are local operational decisions; user decides scope. Defender/WU/SysMain tweaks, UI lag and rollback: `collect/offtopic/README.md` (off-topic, user 2026-12-09).

Historical pre-apply inventory below (superseded by "Applied 2026-12-09"). Read-only live G79 capture via `ssh garnet-wifi`: `pnputil /enum-drivers`, connected/disconnected `/drivers`, and Services `ImagePath` scan. Version conflict resolved in favor of this capture: qcwlan .4406=oem40 and .4405=oem38, consistent with the recipe log.

## Using the stick
- Fallback only (user). Never connect it together with the 25H2 SSD. Modify it only from its own running Windows; on the PC mount it read-only.
- SSH aliases: `garnet-23h2` (Bluetooth), `garnet-esp` (ESP32, `ESP32C3_SSH_TUNNEL.md`). `ssh garnet` is the 25H2 SSD.
- Bluetooth link from the PC: `source tools/local.env`, then `sudo python3 -I tools/pc/bt_nap.py --dial "$GARNET_BT_MAC" --dial-minutes 0`. Setup: [guide, section 6](../REPLICATION_GUIDE.md#6-pc--windows-link).

## Applied 2026-12-09 (OBSERVED; owner of cleanup facts)

- Scripts: one-off 2026-12-08 cleanup (removed) + one-off 2026-12-09 final cleanup script (removed 2026-12-10). Every package exported first to `C:\garnet\cleanup-backup\drivers\`; rollback `pnputil /add-driver C:\garnet\cleanup-backup\drivers\oemNN\*.inf /install`.
- Deleted 19 unbound packages: oem0, 6, 7, 9, 12, 17, 21, 22, 24, 26–32, 35, 37 (.4404), 38 (.4405). Then oem36 qctftp + oem39 qcpil, with services `QcTftpKmdf` / `qcPILC` deleted. 184 phantom devices removed. 21 packages remain.
- Deleted all ETL/CSV/XML in `C:\garnet` and `C:\drivers` (copies retained in `collect/`). Deleted obsolete `C:\drivers` items: diag/stage dirs, old scripts, smem/smp2p dumps, old `qcwlan7180-garnet` source. Kept `espbridge` (task `GarnetEspSshBridge`), `qcglink7280` (task `GarnetGlink7280Rescue`), `garnet-wpss` (`PDDumpPath`), active package sources + install scripts.
- Deleted `C:\Windows\System32\drivers\macaddress.txt`; driver reads `ServiceState\qcwlan\Data`. MAC source confirmed 2026-12-09 (owner `MAC_AUTOSOURCE.md`).
- Autologgers `GarnetGapTest` / `GarnetShutdown` removed. `SoftwareDistribution\Download` deletion launched detached; user accepts if unfinished.
- Post-check (OBSERVED, no reboot): Wi-Fi connected, touch OK, no problem devices; `qcwlan`, `qcsubsys`, `GarnetAmssStats` Running.
- Supersedes ASK below: oem37/oem38, oem36/oem39 with service cleanup, `C:\drivers` evidence. `ACPI\QCOM0A0B\1` outcome UNKNOWN.

## Driver set of the 23H2 stick (OBSERVED G82, per-boot log 202–206; not re-inventoried since)

This later inventory supersedes the December 9 rescue task state.

- GLINK: kit `qcglink7280`, oem6, DriverVer 1.0.4195.6501, patched G7 SYS SHA-256 `42D59DC4…`. Old oem14 package deleted. `GarnetGlinkBootFix` and `GarnetGlink7280Rescue` tasks deleted.
- WLAN: kit qcwlan .4407, oem7; INF carries `enableSMMU=0`, `ClaimACForMSA0=0`, `enableFwVerValidation=0`. Old .4406/oem40 (OBSERVED 2026-12-10): still staged and unbound (WLAN device bound to oem7), exported to `collect/2026-12-10-qcwlan-oem40/` (export removed 2026-12-10, superseded) then deleted; only oem7 qcwlan package remains, Wi-Fi connected, device Started.
- No per-boot log entry for the 2026-12-10 oem40 removal: driver-store-only change, no boot image or binding change; evidence above (export removed 2026-12-10).
- `GarnetAmssStats`: own minimal stub, SYS SHA-256 `F6D76DCA…`, Running.
- qcipcc and qcpmic are still the swapped-SYS installs here. On 25H2 they are normal kit packages (OBSERVED 2026-12-22).
- Unmodified Qualcomm packages in this set and their sources: [provenance](QC_DRIVER_PROVENANCE.md#unmodified-packages-stock-in-sourcesjson).

The current one-run installer was never used on this stick ([driver kit](../DRIVER_KIT.md#verification-status)).

## Superseded cleanup plan (historical)

The former KEEP/DELETE/ASK inventory was a pre-apply plan and is superseded by the applied result above and current G82 driver set. Historical capture/package details are in `collect/windows/2026-12-10-active-infs/`; do not use that pre-change capture as current-state evidence.
