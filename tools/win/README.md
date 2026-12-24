# Windows-side scripts

BT PAN auto-connect is now PC-side only: `tools/pc/bt_nap.py --dial` (dials the phone PANU, reattaches orphan bnep to br-bt).
The former Windows task scripts (`btpan_autoconnect.ps1`, `install_btpan_task.ps1`) are obsolete (deleted 2026-12-07; native BT PAN via `tools/pc/bt_nap.py`); task `GarnetBtPanAutoConnect` and `C:\tools\btpan` removed 2026-11-28.

## GPU bring-up runners (diagnostic; results `docs/informes/GPU_BRINGUP.md`)

- `gpucc_probe.ps1`, `gpucc_baseline.ps1`, `cmddb_dump.ps1` — read-only probes (`drivers/garnet-gpuccprobe`, `drivers/garnet-cmddbprobe`) and WHEA/error baseline.
- `smmuvote_test.ps1`, `smmuw4.ps1` — GPU SMMU vote and CB/GR writes (`drivers/garnet-smmuvote`, private `garnet-smmuw4`); user approval per write.
- `gmuboot.ps1`, `scm.ps1`, `gmu_rscdump.ps1` — private DIAG GMU/CP bring-up, SCM zap PAS 13 runner and GMU RSC peek dump (needs `garnet-gmuboot`); user approval per GPU write.
- `gpu_m1.ps1`, `gpu_m2.ps1`, `gpu_client.ps1` — runners of the private KMDF driver `garnet-gpu`: simulated GPU, real GPU start, further clients.
- `gpu_reset_trace.ps1` — read-only: prints the GPU reset trace that the private GPU drivers leave in the registry.
- `resmap.ps1` — read-only dump of `HKLM\HARDWARE\RESOURCEMAP\System Resources`.

## Windows settings

Steps: [optional Windows settings](../../docs/INSTALL.md#5-optional-windows-settings).

- `GARNET.cmd` — double-click launcher; starts `first_run.ps1` elevated.
- `first_run.ps1` — baseline, settings, and the check after the restart; logs in `results\`.
- `garnet_settings.ps1` — the settings (`-Defender`, `-Read`, `-Rollback`); works alone too.
- `wu_off.ps1` — standalone Windows Update block (`-Read`, `-Rollback`). A manual scan can restart the service. On 25H2 (2026-12-24), the scan and Defender signature update both failed with `0x80240438`. Rollback removes the script's WSUS policies; do not use on managed systems.
  - OBSERVED: `StartComponentCleanup` ran through shutdown (CBS log, 13:07:27–13:08:31, 52 packages). INFERRED: likely source of “Updates are underway”. The script disables automatic component cleanup; old components may accumulate.
- `defender_off.ps1` — standalone, turns Microsoft Defender fully off (`-Read`, `-Rollback`). **Leaves Windows without antivirus**; the firewall stays on. Turn Tamper Protection off by hand first; restart to finish.
- `*.test.ps1` — self-checks, run on Linux with `pwsh -NoProfile -File`.

## Drivers

Steps: [install the drivers](../../docs/INSTALL.md#6-install-the-drivers). Reference: [driver kit](../../docs/DRIVER_KIT.md).

- `DRIVERS.cmd` — double-click launcher; starts `drivers_step.ps1` elevated (`-ByGroup`).
- `REMOVE_DRIVERS.cmd` — double-click launcher; starts `remove_drivers.ps1` elevated.
- `drivers_step.ps1` — certificate, install, and the check after the restart; log in `results\`.

## Disk

- `disk_stall_test.ps1` — per-disk write latency, watch and stall events (`docs/informes/WIN_DISK_STALLS.md`); `Write` creates and deletes one test file, never formats.
