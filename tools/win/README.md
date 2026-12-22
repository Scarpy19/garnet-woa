# Windows-side scripts

BT PAN auto-connect is now PC-side only: `tools/pc/bt_nap.py --dial` (dials the phone PANU, reattaches orphan bnep to br-bt).
The former Windows task scripts (`btpan_autoconnect.ps1`, `install_btpan_task.ps1`) are obsolete (deleted 2026-12-07; native BT PAN via `tools/pc/bt_nap.py`); task `GarnetBtPanAutoConnect` and `C:\tools\btpan` removed 2026-11-28.

## GPU bring-up runners (diagnostic; results `docs/informes/GPU.md` §10/§12)

- `gpucc_probe.ps1`, `gpucc_baseline.ps1`, `cmddb_dump.ps1` — read-only probes (`drivers/garnet-gpuccprobe`, `drivers/garnet-cmddbprobe`) and WHEA/error baseline.
- `smmuvote_test.ps1`, `smmuw4.ps1` — GPU SMMU vote and CB/GR writes (`drivers/garnet-smmuvote`, private `garnet-smmuw4`); user approval per write.
- `gmuboot.ps1`, `scm.ps1`, `gmu_rscdump.ps1` — private DIAG GMU/CP bring-up, SCM zap PAS 13 runner and GMU RSC peek dump (needs `garnet-gmuboot`); user approval per GPU write.
- `resmap.ps1` — read-only dump of `HKLM\HARDWARE\RESOURCEMAP\System Resources`.

## Disk

- `disk_stall_test.ps1` — per-disk write latency, watch and stall events (`docs/informes/WIN_DISK_STALLS.md`); `Write` creates and deletes one test file, never formats.
