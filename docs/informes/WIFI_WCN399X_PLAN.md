# Wi-Fi WCN399x (WCN3990, chip 0x320) — owner of status and recipe

## Status

- **DONE. Works automatically.** OBSERVED on 25H2 `26200.6584` + G107 (2026-12-22, kit packages, 866.7 Mbps link, SSH over it) and on 23H2 since G79.
- Package: kit qcwlan .4407. Its INF carries `enableSMMU=0`, `ClaimACForMSA0=0`, `enableFwVerValidation=0`.
- Connection test (G79, 2026-12-08): 802.11ac 5 GHz, WPA2/CCMP, about 124 Mbps download, gateway ping 2 ms. Mobile hotspot works (user, brief test 2026-12-09). Startup time, long-run stability and reconnect after restart OK (user 2026-12-10).
- First image: G80 `bcd746f6fef8c2fd52873d12bcb408fb2c4625c0c9bcc5d078e483579c8b99b9`; current images `STATUS.md`. History: `WIFI_BRINGUP_HISTORY.md`.

## Working recipe

1. **SMP2P for WPSS**: qcGLINK `Parameters\SMP2P_interrupts\1` = Host 13, Processor 24, irq 2; `NumSmp2pInterrupts=2`. Without it WLFW `0x45` never publishes. Detail: `WIFI_SMP2P_PROBE.md`.
2. **WPSS parent** qcsubsys7280 `.4408`: GLINK-only Interfaces, detection 1, Mappings fix. **No firmware-path leftovers**: no `Device Parameters\WPSS\ImagePath`, no `Mappings\TFTP\Default` entries, no WLAN interface key `Local` (OBSERVED G73 trigger of Code 43; the others are unproven).
3. **Driver** qcwlan .4407 with the startup wait patched ([gap](WIFI_QCWLAN_GAP.md)), plus the `GarnetAmssStats` stub (`\Device\AMSSStats`).
4. **DSDT QWLN `_CRS`** (garnet DT): CE membase `0x22800000/0x800000` first, filler `0x17210040/0x10`, MSA `0x82A00000/0x300000` third, 12 CE IRQs Level.
5. **UEFI SMMU map** for WLAN SIDs `0x4c0`, `0x4c1` (`mKepMapSids`; screen SMMU count 2→4). Without it the first CE DMA gets AXI_ERROR → WPSS assert → TZ watchdog (OBSERVED G77; G78 no crash).
6. **WPSS start**: UEFI FULL_WPSS PIL (`uefipil.g79.cfg`).
7. **MAC file**: `MAC_AUTOSOURCE.md`. **Board data**: packaged `bdwlan.bin`, read from the DriverStore, nothing to install by hand.

## Keep the three registry zeros

Static RE 2026-12-22 (`.4406`/`.4407` SYS `b140d138…`; driver default is 1 for each; `collect/windows/2026-12-22-offline-research/wifi-flags/REPORT.md`). INFERRED: removing any one stops Wi-Fi; not tested one by one.

- `enableSMMU`: nonzero registers an SMMU interface Windows does not provide (OBSERVED G77 `0xc0000001`). Zero does not disable the physical SMMU; the UEFI SID map is still required.
- `ClaimACForMSA0`: nonzero claims MSA memory through the absent Tree driver (OBSERVED G77 `Failed to claim msa mm`).
- `enableFwVerValidation`: nonzero needs exact BuildNum equality (FW 32767 vs driver 775, event 5006). Least invasive if ever retested, one value per boot.

## Not chosen

- Not chosen: ath10k — rejected by the user (2026-12-07); Qualcomm driver + UEFI WPSS PIL instead.
- Not chosen: qcwlan7280 — QMI `device_info` err 94 (NOT_SUPPORTED).
- Not chosen: parent chain with PIL_TZ/QcTrEE (route G, plan A) — providers missing; discarded permanently by the user 2026-12-08.
- Not chosen: deferred START / shim START v2 — shim failed on G78; UEFI PIL works (user 2026-12-08).

## Open

- UNKNOWN: RF calibration and regulatory data in use; WPSS node 13 state after a scan.
- On battery Wi-Fi Power Saving Mode = 2 (AC 0); idle PC-to-phone ping avg 67 ms. Candidate: DC 0, rollback DC 2.
- Modern Standby disconnects Wi-Fi (OBSERVED 2026-12-22, 23H2, 20 min timeouts). 25H2: UNKNOWN; keep automatic sleep off.
- PowerShell `Invoke-WebRequest`/`WebClient` silently kill the remote session (`curl.exe` is OK); cause UNKNOWN.
- SSH stalls were the 23H2 USB stick, not Wi-Fi: [`WIN_DISK_STALLS.md`](WIN_DISK_STALLS.md). Explorer hang 1002: not Wi-Fi (user).

Topic docs: `WIFI_SMP2P_PROBE.md`, `WIFI_BRINGUP_HISTORY.md`, `WIFI_ANDROID_SEQUENCE.md`.
