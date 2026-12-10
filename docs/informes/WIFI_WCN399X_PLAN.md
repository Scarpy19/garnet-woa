# Wi-Fi WCN399x (WCN3990, chip 0x320) — owner of status and recipe

## Status (2026-12-09, owner of this fact)
- **Daily/recipe image G80 `bcd746f6fef8c2fd52873d12bcb408fb2c4625c0c9bcc5d078e483579c8b99b9`** (2026-12-09, clean: G79 minus GarnetWpssDeferDxe/embedded WPSS/4 MiB FD; booted OK, Wi-Fi/BT/battery/touch). Previous: **G79 `a145c1c2ac5ec4b360e41f2d8fb96b449abb7f716c3bf792d0ac4b3f3f312624`** = UEFI WPSS PIL (screen `KEP: adsp=0 wpss=0`). OBSERVED: no script, START or child restart; interface `WiFi` (`Qualcomm(R) Wi-Fi B/G/N/AC (2x2) Svc`) appears by itself. **Gap SOLVED** (OBSERVED G79 boot 20:55, .4406/oem40): cause = `qcwlan7180 cnss_open_ac_target` hardcoded 120000 ms `NdisWaitEvent` waiting Tree Pass Through/SK interfaces `{ae865c08…}`/`{b726cd96…}` that never exist here; literal patched to 2000 ms (`tools/pc/patch_qcwlan7180_trwait.py`; package `drivers/qcwlan7180-garnet-4406`; INF .4406 oem40, `waitWlfwSvcTimeout`=60; install: [driver kit](../DRIVER_KIT.md)). fw ready +32.5 s vs +175 s; BT PAN +11.7 s; Wi-Fi up before desktop; 10 SSIDs. Detail `WIFI_BRINGUP_HISTORY.md`; ETL `collect/2026-12-08-g79-4406`. .4405 (oem38) superseded. BT/PnP coupling was the gap (now gone).
- Earlier G79 "failing" boots (log 139–142) were checked too early; not failures (log 143).
- G78 deferred base `adf8c0eeb624ea20239e6bed65747eed9646ffb5e2f5f1f2b3a572480571c0bc` and shim START v2: **DISCARDED** (user 2026-12-08); image deleted, sources in recipe log.
- OBSERVED: mobile hotspot works (user, brief test 2026-12-09).
- Last boot: G79 + .4406 (OBSERVED 2026-12-09 00:49:51, post-cleanup).
- Status (2026-12-09 boot 00:49:51): cleanup DONE (`WIN_CLEANUP.md`); **MAC source CONFIRMED** — real MAC, sole source `ServiceState\qcwlan\Data\macaddress.txt` (System32 copy deleted at boot, owner `MAC_AUTOSOURCE.md`); IP <WIN_WIFI_IP>; BDF read / no install; connect tested; auto-reconnect after restart OK (user). 2026-12-10 user: startup time and long-run stability confirmed OK; watch item closed (was: one boot at +207 s, single sample, cause UNKNOWN). Prior shutdown 6006→13 17 s (1074→6006 21 s; Diag-Perf 200 = 81 s): contaminated (clock +37 s at boot + background rd of SoftwareDistribution\Download) ⇒ INFERRED, not clean. Remaining: BDF board/path/scan evidence at next independently needed reboot. UI lag / sshd stalls / slow shutdown likely Defender (`collect/offtopic/UI_LAG.md`); tracing disarmed unless symptom returns. Scrub BDADDR before publish.
- Connect: **TESTED 2026-12-08** (G79 .4406, user AP, no reboot): associated 802.11ac 5 GHz ch44 WPA2-Personal/CCMP, 866.7/866.7 Mbps, signal 68%; DHCP <WIN_WIFI_IP>, gw <GATEWAY_IP>, DNS <DNS_IP>; ping gw 20/20 avg 2 ms, 1.1.1.1 20/20 avg 10 ms; DNS resolves; 25 MB download 1.61 s ≈ 124 Mbps (curl.exe). Host reaches <WIN_WIFI_IP> (ping + ssh; `garnet-wifi` in `~/.ssh/config`). MAC: real (masked) per `MAC_AUTOSOURCE.md`.
- Evidence/history: `the per-boot image history` 2026-12-08 entries (G73→G79; G73–G78 images deleted, sources kept in `the private UEFI source history`).

## Working recipe (G79 daily; all items required)
1. **SMP2P for WPSS**: qcGLINK `Parameters\SMP2P_interrupts\1` = Host 13, Processor 24, irq 2; `NumSmp2pInterrupts=2`. Without it WLFW `0x45` never publishes. Detail: `WIFI_SMP2P_PROBE.md`.
2. **WPSS parent** qcsubsys7280 `.4408` (oem33): GLINK-only Interfaces, detection 1, Mappings fix. **No firmware-path leftovers**: no `Device Parameters\WPSS\ImagePath`, no `Mappings\TFTP\Default` entries, no WLAN interface key `Local`. Observed G73 trigger was `Local`; other path triggers remain unproven. Detail: `WIFI_BRINGUP_HISTORY.md`, `WIFI_SMP2P_PROBE.md`.
3. **Driver**: WCN3990 → `qcwlan7180` .4406 (oem40, 1.0.4056.4406; 120000→2000 ms literal patch, `tools/pc/patch_qcwlan7180_trwait.py`; INF `waitWlfwSvcTimeout`=60, `qcwlan7180-garnet.inf:82`). Earlier rollback .4404 (oem37) was removed during cleanup; exported package backup: `WIN_CLEANUP.md`. qcwlan7280 (package deleted 2026-12-08) not used (QMI `device_info` err 94 = NOT_SUPPORTED). `GarnetAmssStats` shim (`\Device\AMSSStats`, `drivers/garnet-amssstats/`) stays on the phone (qcwlan7180 uses it); START development discarded.
4. **DSDT QWLN `_CRS`** (garnet DT): CE membase `0x22800000/0x800000` first, filler `0x17210040/0x10`, MSA `0x82A00000/0x300000` third, 12 CE IRQs Level. Source: `.g77` = `.g73` + this only (images deleted 2026-12-08; DSDT sources kept).
5. **UEFI SMMU map** for WLAN SIDs `0x4c0`, `0x4c1` (`mKepMapSids`; screen SMMU count 2→4). Without it the first CE DMA gets AXI_ERROR → WPSS assert → TZ watchdog (OBSERVED dump `dumps/ramdump_g77-qcwlan-attemptd_47e6da0a_20261208_172005/ANALYSIS.md`; G78 no crash).
6. **WPSS start**: UEFI FULL_WPSS PIL (`uefipil.g79.cfg` = the G73 UEFI configuration; `GarnetWpssDeferDxe` inert). Detail: `WIFI_BRINGUP_HISTORY.md`.
7. **qcwlan registry** (adapter; rollback = delete value): `enableSMMU=0`, `ClaimACForMSA0=0`, `enableFwVerValidation=0`. Workarounds, not fixes; necessity UNTESTED (see open items).

## Dead ends (do not retry)
- qcwlan7280 (package deleted 2026-12-08; QMI err 94); firmware-path leftovers in parent (Code 43); G77 without SIDs 0x4c0/0x4c1 (G77 image deleted 2026-12-08; AXI fault, first CE DMA).
- Plan A (parent chain needing PIL_TZ/QcTrEE): blocked; `WIFI_BRINGUP_HISTORY.md`.

## Discarded routes
- Route G (stock stack with QcTrEE): **DISCARDED permanently** by user 2026-12-08, not a fallback.
- Plan A providers (TFTP and PIL_TZ RE): historical investigation in `WIFI_BRINGUP_HISTORY.md`.

## Open items (ordered)
1. **Auto-start gap: SOLVED** (OBSERVED G79 .4406 boot 20:55): hardcoded 120000 ms `NdisWaitEvent` in `cnss_open_ac_target` → 2000 ms; fw ready +32.5 s (vs +175 s), Wi-Fi before desktop. Residual: Tree interfaces still absent (bypass, not fix); association/connect tested separately (item 5). Detail `WIFI_BRINGUP_HISTORY.md`.
2. **MAC: DONE/CONFIRMED** (owner `MAC_AUTOSOURCE.md`): real address active via sole source `ServiceState\qcwlan\Data\macaddress.txt`; CONFIRMED at boot 00:49:51 after 2026-12-09 cleanup deleted legacy `System32\drivers\macaddress.txt`. Scripts (`tools/win/Set-GarnetMacs.ps1`, `tools/pc/provision_macs.py`) and test history stay in owner doc.
3. **BDF:** OBSERVED packaged garnet `bdwlan.bin` read from DriverStore on G79; no install or overwrite needed. At next independently needed boot confirm board/path, scan and available regulatory evidence; RF calibration remains UNKNOWN; long-run stability confirmed OK (user 2026-12-10). Evidence and hashes: `WIFI_BRINGUP_HISTORY.md`.
4. **Sleep/restart stability:** auto-reconnect after restart observed; prior shutdown 6006→13 17 s (1074→6006 21 s; Diag-Perf 200 = 81 s) contaminated (clock +37 s at boot + background rd of SoftwareDistribution\Download) ⇒ INFERRED, not clean. Long-run stability confirmed OK (user 2026-12-10). Shutdown and sleep evidence: `WIFI_BRINGUP_HISTORY.md`; UI lag: `collect/offtopic/UI_LAG.md` (off-topic).
5. **Connect test: DONE 2026-12-08** (G79 .4406): association, DHCP, DNS, ping, 124 Mbps verified; no WLAN-AutoConfig/qcwlan errors since boot. Still open: sleep/restart. Long-run stability confirmed OK (user 2026-12-10). Gotcha: PowerShell `Invoke-WebRequest`/`WebClient` silently kill the remote session (HTTPS via `curl.exe` OK; cause UNKNOWN).
6. **Registry test values**: `enableFwVerValidation=0` bypasses the fatal gate only. Event 5006 "version incorrect" (FW BuildNum 32767 vs driver 775); not attributed. Re-check each value's necessity.
7. **WPSS node 13 after scan**: present at G79 boot; state after scan UNKNOWN. (G78: node 13 absent after qcwlan init, log 130; UNKNOWN why.)
8. **Cleanup: DONE 2026-12-09** (owner `WIN_CLEANUP.md`): 21 packages remain; 184 phantoms removed; ETL/CSV/XML and obsolete C:\drivers items deleted (evidence copies in `collect/`); autologgers gone. `System32\drivers\macaddress.txt` deleted → MAC source CONFIRMED sole at boot 00:49:51 (owner `MAC_AUTOSOURCE.md`). Earlier plan (oem35/36/38/39, qcsubsys leftovers, `start_wpss_deferred_g73.ps1`, obsolete driver dirs) superseded.
9. **Pre-publish**: scrub BDADDR `<GARNET_BT_MAC>` and all MAC values from public files (`PUBLISH_PLAN.md`); see STATUS pre-publish checklist.

## Map
Topic docs: `WIFI_SMP2P_PROBE.md`, `WIFI_BRINGUP_HISTORY.md`, `WIFI_ANDROID_SEQUENCE.md`. Images: `STATUS.md`.
