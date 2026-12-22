# Wi-Fi WCN399x (WCN3990, chip 0x320) — owner of status and recipe

## Status (2026-12-10, owner of this fact)
- **OBSERVED G82:** kit qcwlan .4407/oem7 is active; Wi-Fi connected. Its INF carries `enableSMMU=0`, `ClaimACForMSA0=0`, `enableFwVerValidation=0`. The kit-installer MAC file and current MAC match. See per-boot log entries 204–205. Current cleanup inventory (including UNKNOWN status of staged oem40): [`WIN_CLEANUP.md`](WIN_CLEANUP.md).
- **Recipe base G80** `bcd746f6fef8c2fd52873d12bcb408fb2c4625c0c9bcc5d078e483579c8b99b9`; G82 is its published-series rebuild; Wi-Fi also OK on G89 (2026-12-11); current image in `STATUS.md`. Earlier G79/.4406 bring-up and timing are historical; current package is .4407/oem7. Historical gap fix: `qcwlan7180` wait reduced 120000→2000 ms in .4406/oem40; patch and evidence: `WIFI_BRINGUP_HISTORY.md`, `collect/2026-12-08-g79-4406`. oem40 deleted 2026-12-10; current inventory is `WIN_CLEANUP.md`.
- Earlier G79 "failing" boots (log 139–142) were checked too early; not failures (log 143).
- G78 deferred base `adf8c0eeb624ea20239e6bed65747eed9646ffb5e2f5f1f2b3a572480571c0bc` and shim START v2: **DISCARDED** (user 2026-12-08); image deleted, sources in recipe log.
- OBSERVED: mobile hotspot works (user, brief test 2026-12-09).
- Last verified boot: G82 with kit updates (OBSERVED 2026-12-10; per-boot log 202–206).
- Status (2026-12-09 boot 00:49:51): cleanup DONE (`WIN_CLEANUP.md`); **MAC source CONFIRMED** — real MAC, sole source `ServiceState\qcwlan\Data\macaddress.txt` (System32 copy deleted at boot, owner `MAC_AUTOSOURCE.md`); IP <WIN_WIFI_IP>; BDF read / no install; connect tested; auto-reconnect after restart OK (user). 2026-12-10 user: startup time and long-run stability confirmed OK; watch item closed (was: one boot at +207 s, single sample, cause UNKNOWN). Prior shutdown 6006→13 17 s (1074→6006 21 s; Diag-Perf 200 = 81 s): contaminated (clock +37 s at boot + background rd of SoftwareDistribution\Download) ⇒ INFERRED, not clean. Remaining: BDF board/path/scan evidence at next independently needed reboot. UI lag / sshd stalls / slow shutdown likely Defender (`collect/offtopic/UI_LAG.md`); tracing disarmed unless symptom returns. Scrub BDADDR before publish.
- Connect: **TESTED 2026-12-08** (G79 .4406, user AP, no reboot): associated 802.11ac 5 GHz ch44 WPA2-Personal/CCMP, 866.7/866.7 Mbps, signal 68%; DHCP <WIN_WIFI_IP>, gw <GATEWAY_IP>, DNS <DNS_IP>; ping gw 20/20 avg 2 ms, 1.1.1.1 20/20 avg 10 ms; DNS resolves; 25 MB download 1.61 s ≈ 124 Mbps (curl.exe). Host reaches <WIN_WIFI_IP> (ping + ssh; `garnet-wifi` in `~/.ssh/config`). MAC: real (masked) per `MAC_AUTOSOURCE.md`.
- Evidence/history: `the per-boot image history` 2026-12-08 entries (G73→G79; G73–G78 images deleted, sources kept in `the private UEFI source history`).

## Working recipe (G82; recipe details carried from G80)
1. **SMP2P for WPSS**: qcGLINK `Parameters\SMP2P_interrupts\1` = Host 13, Processor 24, irq 2; `NumSmp2pInterrupts=2`. Without it WLFW `0x45` never publishes. Detail: `WIFI_SMP2P_PROBE.md`.
2. **WPSS parent** qcsubsys7280 `.4408` (oem33): GLINK-only Interfaces, detection 1, Mappings fix. **No firmware-path leftovers**: no `Device Parameters\WPSS\ImagePath`, no `Mappings\TFTP\Default` entries, no WLAN interface key `Local`. Observed G73 trigger was `Local`; other path triggers remain unproven. Detail: `WIFI_BRINGUP_HISTORY.md`, `WIFI_SMP2P_PROBE.md`.
3. **Driver:** active G82 package is qcwlan .4407/oem7 (see status above and per-boot log entry 204). Earlier .4406/oem40 wait patch history is in `WIFI_BRINGUP_HISTORY.md`; whether oem40 remains staged is UNKNOWN (owner [`WIN_CLEANUP.md`](WIN_CLEANUP.md)). qcwlan7280 is not used (QMI `device_info` err 94 = NOT_SUPPORTED). `GarnetAmssStats` stub remains required (`\Device\AMSSStats`); START development discarded.
4. **DSDT QWLN `_CRS`** (garnet DT): CE membase `0x22800000/0x800000` first, filler `0x17210040/0x10`, MSA `0x82A00000/0x300000` third, 12 CE IRQs Level. Source: `.g77` = `.g73` + this only (images deleted 2026-12-08; DSDT sources kept).
5. **UEFI SMMU map** for WLAN SIDs `0x4c0`, `0x4c1` (`mKepMapSids`; screen SMMU count 2→4). Without it the first CE DMA gets AXI_ERROR → WPSS assert → TZ watchdog (OBSERVED dump `dumps/ramdump_g77-qcwlan-attemptd_47e6da0a_20261208_172005/ANALYSIS.md` (removed 2026-12-10; private removal log); G78 no crash).
6. **WPSS start**: UEFI FULL_WPSS PIL (`uefipil.g79.cfg` = the G73 UEFI configuration; `GarnetWpssDeferDxe` inert). Detail: `WIFI_BRINGUP_HISTORY.md`.
7. **qcwlan registry** (adapter; rollback = delete value): `enableSMMU=0`, `ClaimACForMSA0=0`, `enableFwVerValidation=0`. Workarounds, not fixes; keep all three (see open item 6).

## Dead ends (do not retry)
- qcwlan7280 (package deleted 2026-12-08; QMI err 94); firmware-path leftovers in parent (Code 43); G77 without SIDs 0x4c0/0x4c1 (G77 image deleted 2026-12-08; AXI fault, first CE DMA).
- Plan A (parent chain needing PIL_TZ/QcTrEE): blocked; `WIFI_BRINGUP_HISTORY.md`.

## Discarded routes
- Route G (stock stack with QcTrEE): **DISCARDED permanently** by user 2026-12-08, not a fallback.
- Plan A providers (TFTP and PIL_TZ RE): historical investigation in `WIFI_BRINGUP_HISTORY.md`.

## Open items (ordered)
1. **Auto-start gap: SOLVED** (OBSERVED G79 .4406 boot 20:55): hardcoded 120000 ms `NdisWaitEvent` in `cnss_open_ac_target` → 2000 ms; fw ready +32.5 s (vs +175 s), Wi-Fi before desktop. Residual: Tree interfaces still absent (bypass, not fix); association/connect tested separately (item 5). Detail `WIFI_BRINGUP_HISTORY.md`.
2. **MAC: DONE/CONFIRMED** (owner `MAC_AUTOSOURCE.md`): real address active via sole source `ServiceState\qcwlan\Data\macaddress.txt`; CONFIRMED at boot 00:49:51 after 2026-12-09 cleanup deleted legacy `System32\drivers\macaddress.txt`. Provisioning and test history: owner doc.
3. **BDF:** OBSERVED packaged garnet `bdwlan.bin` read from DriverStore on G79; no install or overwrite needed. At next independently needed boot confirm board/path, scan and available regulatory evidence; RF calibration remains UNKNOWN; long-run stability confirmed OK (user 2026-12-10). Evidence and hashes: `WIFI_BRINGUP_HISTORY.md`.
4. **Sleep/restart stability:** auto-reconnect after restart observed; prior shutdown 6006→13 17 s (1074→6006 21 s; Diag-Perf 200 = 81 s) contaminated (clock +37 s at boot + background rd of SoftwareDistribution\Download) ⇒ INFERRED, not clean. Long-run stability confirmed OK (user 2026-12-10). Shutdown and sleep evidence: `WIFI_BRINGUP_HISTORY.md`; UI lag: `collect/offtopic/UI_LAG.md` (off-topic).
5. **Connect test: DONE 2026-12-08** (G79 .4406): association, DHCP, DNS, ping, 124 Mbps verified; no WLAN-AutoConfig/qcwlan errors since boot. Still open: sleep/restart. Long-run stability confirmed OK (user 2026-12-10). Gotcha: PowerShell `Invoke-WebRequest`/`WebClient` silently kill the remote session (HTTPS via `curl.exe` OK; cause UNKNOWN).
6. **Registry test values**: `enableFwVerValidation=0` bypasses the fatal gate only. Event 5006 "version incorrect" (FW BuildNum 32767 vs driver 775); not attributed. **Keep all three zeros** (static RE 2026-12-22, `.4406`/`.4407` SYS `b140d138…`; driver default is 1 for each; `collect/2026-12-22-offline-research/wifi-flags/REPORT.md`). INFERRED: removing any one stops Wi-Fi; not tested one by one on the phone.
   - `enableSMMU`: nonzero registers an SMMU interface Windows does not provide (OBSERVED G77 `0xc0000001`). Zero does not disable the physical SMMU; the UEFI SID map is still required.
   - `ClaimACForMSA0`: nonzero claims MSA memory through the absent Tree driver (OBSERVED G77 `Failed to claim msa mm`).
   - `enableFwVerValidation`: nonzero needs exact BuildNum equality; no exception for 32767 in the compare. Least invasive if ever retested (one value per boot).
7. **WPSS node 13 after scan**: present at G79 boot; state after scan UNKNOWN. (G78: node 13 absent after qcwlan init, log 130; UNKNOWN why.)
8. **Cleanup: DONE 2026-12-09** (owner `WIN_CLEANUP.md`): 21 packages remain; 184 phantoms removed; ETL/CSV/XML and obsolete C:\drivers items deleted (evidence copies in `collect/`); autologgers gone. `System32\drivers\macaddress.txt` deleted → MAC source CONFIRMED sole at boot 00:49:51 (owner `MAC_AUTOSOURCE.md`). Earlier plan (oem35/36/38/39, qcsubsys leftovers, `start_wpss_deferred_g73.ps1`, obsolete driver dirs) superseded.
9. **Pre-publish**: scrub BDADDR `<GARNET_BT_MAC>` and all MAC values from public files (`PUBLISH_PLAN.md`); see STATUS pre-publish checklist.

SSH stalls were traced to the Windows USB system disk, not Wi-Fi; details and next test: [`WIN_DISK_STALLS.md`](WIN_DISK_STALLS.md).
- Separate: on battery Wi-Fi Power Saving Mode = 2 (AC 0); idle PC-to-phone ping avg 67 ms. Candidate: DC 0, rollback DC 2.
- Separate: standby and display timeout 20 min; Modern Standby 15:01:36-15:03:34 disconnected Wi-Fi.

## Map
Topic docs: `WIFI_SMP2P_PROBE.md`, `WIFI_BRINGUP_HISTORY.md`, `WIFI_ANDROID_SEQUENCE.md`. Images: `STATUS.md`.
