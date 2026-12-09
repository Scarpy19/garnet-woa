# FT3683G touch IC and driver — garnet

State: `docs/STATUS.md`; log: `the per-boot image history`. Bus `TOUCH_SPI_BUS.md`; rails `TOUCH_POWER.md`; install `drivers/ft3683touch/INSTALL.md`.

## IC, protocol, telemetry (OBSERVED)
- MIT donor `downloads/ft3658touch_2026-11-27/FT3658-Touch` (qaz6750 `b02d5da0`, chain in `NOTICE.md`; GPL `focaltech_ft3683g.c` facts only). Binds `ACPI\FTTS3683` + `UpperFilters=mshidkmdf`; needs `SERIAL_SPI` + reset-only `GPIO_IO`. ID `0x5672` (regs `0xA3`/`0x9F`; ROM `0x56B2`; donor FT3658U `0x5652`); HID VID/PID/ver `0x6674/0x3578/"5x06"` form the HID child HWID (keep), FW `0xA6`=`0x37`, `0xA5` power mode (`0x03` deep sleep); host FW = Android FW 37 → no download (`ftfwupdate.c/.h` excluded). KMDF 1.15, ARM64, cert `CN=GARNET TEST SIGNING 2020`.
- SPI frame: R/W `0xA0`/`0x00`, BE len, 3 dummy, CRC-16/KERMIT `0x8408`/`0xFFFF`, 3 retries, 150-µs CS-high; 1-B read = 10 B, data @7; mode 0, DT max 12 MHz `0x00b71b00`. Report: 4-B header (`point[2]=(proto<<4)|count`, proto nibble `0x02`) + 8-B records, 1220×2712 display pixels, HID max X=1219/Y=2711 (`src/chip/ftinternal.c:230-242`). Refs `downloads/focaltech_spi_2026-11-28/` (`focaltech_ft3683g_mainline.c`, `SOURCES.txt`).
- Telemetry `Device Parameters`: release = `FtChipId`, `FtFwVersion`, `FtDriverVersion` (once per PrepareHardware) + runtime gate `FtDisableSpi`. DIAG (`FT_DIAG=1`) adds `FtStage*`, `FtStatus`, `FtIrqCount`, `FtReports`, `FtSpi*`, RAM `FTBRCRMB` (60 B, 64-B aligned, `dc civac`; magic+0 stage+8 ord+12 status+16 CNTVCT+20 name+28 RX+44) and heartbeat `FTHEARTB`.

## Bring-up 1.0.0.0 → 1.0.10.1 (OBSERVED; per-boot detail in log)
- 1.0.0.0/1.0.1.0 V2 descriptor `SpbInit 0xC0000001` (G28; fix V1 G29); 1.0.2.0 breadcrumbs/100-ms timeout; 1.0.3.0 IRQ gate; 1.0.5.0 async `WdfRequestSend` (superseded; `rx=ff` = prefill `spb.c:242`) → 1.0.6.0 sync; 1.0.7.0 `8b32ede5…` `0xA5` prefill. Dumps G29–G33 (`dumps/ramdump_g29*`/`g30*`/`g33*`): freeze = SMMU (G34b), silent chip = AVDD 2.96 V (G42e, `TOUCH_POWER.md`). Reset GPIO96 active-low (vendor dmesg `collect/collect_android_20261127T011645Z/dmesg_filtered.txt:332,334,346,764`).
- 1.0.9.0 `ad98ac51…` stall: storm guard (50/s) called `WdfInterruptDisable` in passive ISR → self-deadlock (`dumps/ramdump_ft109stall_ad98ac51_20261128_183416`, `StormWindowCount=51`; bulk trimmed 2026-11-29). 1.0.10.0 `982b9eeb…f514` fixed: storm 1000/s + deferred work; HID Y max `0xA97F` = −22145 → 2711; `0xFF`/lift frames → finger-up; idempotent teardown. User G42e: "touch working flawlessly". 1.0.10.1 `f1743233…c2d95` first clean live swap; G43 user test OK (4 corners+centre, drag, 2/5 fingers).

## Polish P1–P6 (2026-11-28; static GO reviews; installed by live swap on G43)
| ver | change | release sha256 | DIAG sha256 | review / install |
|---|---|---|---|---|
| 1.0.11.0 | `FT_DIAG` switch (`ftversion.h`, `trace.h`, `breadcrumbs.h`): release `/O2`, Trace/breadcrumb/heartbeat compiled out, 27 imports | `94b33637fa760a9f…` | `8159369b97c027f4…` | GPT GO; Started, oem10 |
| 1.0.12.0 | donor cleanup (`src/chip/`, `Ft3683*`; `registry.c`, shims, stubs, `DiagnosticMode` deleted, −3039 lines); touch path byte-identical (`build/eq-1.0.12.0/`) | `885226d209bf016f…` | `163128015b5fd58b…` | GPT GO; Started |
| 1.0.13.0 (P3.1) | per-device state (no mutable globals); recovery: 5 bad frames → all-up + reset 10/200 ms + reprobe, ≤3/min; storm work disables IRQ 2 s then re-arms, ≤3/min; `TeardownStopping` + `StormCooldownAbort` + `OnD0ExitPreInterruptsDisabled` flush | `d80284f28977a0e3…` | `b21b60637ed05b00…` | Claude: BLOCKER (finger loop removed) fixed → GO; Started |
| 1.0.14.0 | display-off: `DisplayIrqMasked` + `WdfInterruptDisable` (outside `ControllerLock`) + all-up + `0xA5=0x03` + rail-off; on: reset/probe, then enable; `DisplayPowerLock`; D0Exit all-up; no S0-idle/wake | `42e4ccd1d125f762…` | `ada22f74deb94f6d…` | GPT GO (Off/On race fixed); Started; then idle reboot (below) |
| 1.0.15.0 | NX `ExAllocatePoolWithTag(NonPagedPoolNx)`, `NTDDI_VERSION=0x0A000004` (Win10 1709+), `llvm-rc` VERSIONINFO, INF cleanup; 738 warnings | `78ed0c06…` (not kept) | `2a3a5491…` | GPT GO; not installed |
| 1.0.15.1 | deferred SPI gate: service work item drained after display gate, exits on stop/mask, no enqueue while gated (`device.c:67-83,269-290`, `hid.c:282-292`) | `aca2f913ab21d60c8669c90317bf4c00b593f2c85d848c96d863572b7b4976fd` | `1f1271a812ea20b0…` | GPT GO; Started, oem10 |
| **1.0.16.0** | 7 `WdfMemoryCreate` → `NonPagedPoolNx` (`spb.c`, `touch_power.c`); imports 27/38 | `1791471dc8e9ed4279b0ec1ce10f951ef6b52110a8ec73d5e21a29fc1a76d26f` | `7ead35e5bcfad781f7b82731c4245b12cd88cce41a3509bcdd66916b6039694d` | GPT GO; **installed** oem11, Started |
| 1.0.16.1-diag | DIAG-only frame ring `FtFrameRing` (64×96 B REG_BINARY) + `FtFrameRingIdx`; reader `tools/win/ft_frames.ps1` | rebuilt `ea5dd95b…` (code = 1791471d) | `a6e39d728db2d7ed1fb61bec348644ac1882f67c306946a010cf5f0325173541` | captured G48 2026-11-29; uninstalled |
| **1.0.16.2** | VERSIONINFO resource name `VS_VERSION_INFO` → numeric `1`; no code change (`.text`/`INIT`/`PAGE` identical to 1.0.16.0) | `147a378395c183984275b2d1a94e991ed4ae1ff205f7451d798f61610f5935f2` (unsigned `a986bbc5…`) | — | installed G48 2026-11-29, oem11; Status OK, HID COL01/COL02 OK, VERSIONINFO OK |
| **P7 release** | DIAG corpus: no pressure/area; chip palm rejection. 30-min touch + screen-off/on soak; 5/5 reboots | — | `a6e39d72…` corpus build | G48 `d54d3751…`, 2026-11-29: no driver errors; verifier skipped by user decision after platform-level pre-spinner hang (`P7_VERIFIER_HANG.md`). Local unsigned release package built: src tar `2c2df74e48934d83ce15b079574d203e6aed6c300a84daa1a7d9dc71325fd842`, zip `3307cc840f2c867a2af5b3c40ff86d863a64b3e015a33908b01f0d23cd8a039d`; publishing pending user. |

Files: `drivers/ft3683touch/build/Ft3683Touch-<ver>.sys`, `build/diag/…-diag.sys`, sources `build/src-<ver>.tar.xz` (1.0.16.0 `ee9639fd…`); full hashes `sha256sum drivers/ft3683touch/build/{,diag/}*.sys`. Not reproducible (PE timestamp/PDB GUID); equivalence via `llvm-objdump -d`.
P7 evidence (G48, 2026-11-29): DIAG corpus found no pressure/area and chip-side palm rejection; 30-min touch plus screen-off/on soak and 5/5 reboots passed without driver errors. Kernel Driver Verifier is excluded by user decision after it hung before spinner even on G8b without the touch node; KMDF verifier-alone safety remains UNKNOWN (`P7_VERIFIER_HANG.md`).

## Live swap procedure (OBSERVED P1–P6)
1. Back up bound `.sys`; stage fresh `C:\drivers\ft3683touch-<ver>\` (INF+SYS), verify remote hash.
2. `New-FileCatalog -CatalogVersion 2.0` over the dir — **catalog must include INF** (SYS-only → `EXIT=-536870325` "hash … not present", 1.0.15.1); `Set-AuthenticodeSignature` Valid; `Write-VolumeCache C`.
3. ASCII/CRLF `swap.cmd`: `pnputil /add-driver <inf> /install >>install.log` then `>>install.log echo EXIT=%ERRORLEVEL%` (`echo …%ERRORLEVEL%>>` parses as `0>>`, loses line; P1/P2).
4. SYSTEM task (S-1-5-18, Highest) runs it (`Start-Process` dies with SSH session); poll `EXIT=0`, `DEVPKEY_Device_DriverVersion`, HID children.
5. Delete Outranked old `oemNN.inf` (`pnputil /delete-driver`, no `/uninstall`), remove staging, unregister task, `Write-VolumeCache C`. Fallback for a crashing stack: boot g8b, `/delete-driver oemNN /uninstall`.

## Contact record bytes (OBSERVED, G48 2026-11-29)
- Corpus: `collect/touch_corpus_20261129/g1_light.txt`, `g2_hard.txt`, `g3_flat.txt`, `g4_palm.txt`, `g5_two.txt`, captured with 1.0.16.1-diag. The ring is cumulative: each later file also contains earlier frames.
- Frame period is 15.6 ms (~64 Hz). Header byte 1 is `0x20|pointCount` (protocol 2). Each record is 8 B: `b0=(evt<<6)|X[11:8]`, `b1=X[7:0]`, `b2=(id<<4)|Y[11:8]`, `b3=Y[7:0]`.
- `b4` is constant within a touch but arbitrary between touches (light `0B..FE`, hard `19/99`, flat `91`): not pressure. `b5..b7` are always `0B 16 21`: filler, not area. A held finger has byte-identical X/Y/b4 for >60 frames: chip stationary filter.
- Palm produces three contacts over three frames; all lift after ~47 ms (four frames) while the palm remains down. This is chip-side palm rejection with no palm flag. Windows receives a brief three-contact touch (possible spurious tap); a future optional filter could drop a >=3-contact group that lifts in <100 ms. Not implemented.
- Two fingers have both IDs `e0` in the same frame and remain stable. Final all-lift frames are absent because header `0xFF` exits before `FtFrameRingAppend` (`chip/ftinternal.c` ~266); expected, not a ring bug.
- Decision (P6): no pressure/area HID usages; P6 closed.

## Power facts (P4, OBSERVED 2026-11-28)
- Sleep = S0 Low Power Idle (Network Connected) + Hibernate (now off); no S1–S3. `PD_Capabilities=0x99` (D0/D3, wake from D0/D3), S0→D0, S4/S5→D3, DeepestSystemWake S0; `wake_armed` NONE. ⇒ no S0-idle D3 policy, no wake-on-touch, no gesture mode.

## Idle reboot incident (1.0.14.0, G43, 2026-11-28)
- OBSERVED: unattended idle → reboot; no Kernel-Power 41/6008 for that boot end (only Kernel-Boot 20 "last shutdown false"); all 14 earlier KP41 BugcheckCode 0; no WHEA; volmgr 46 "Crash dump initialization failed"; tail = ~40 rapid Power-Button Modern Standby cycles, then User32 1074 `RuntimeBroker.exe initiated restart` (Unplanned) → Kernel-Power 109 reboot "Kernel API" (`collect/sleepstudy_20261128.html`, `collect/systempowerreport_20261128.html`). No dump.
- INFERRED: late HID-read deferred service work could SPI through display-off/rail-off (fixed 1.0.15.1); level-low IRQ reconnected at D0Entry while masked (MEDIUM-HIGH, unproven); `PowerToggle` no-provider success (MEDIUM). Cause UNKNOWN.
- Correction: `RST_STAT=0x03` watchdog belongs to G13/G14/G29–G33 dumps, not this incident. Search claim "SEA → watchdog, `0x9F_3_SpbCx`" is X-Elite community lore, unverified here.
- Next evidence: `AutoReboot=0` (applied 2026-11-28), DIAG ≥45 min DC idle with Off→S0ix→On; on reset read PON reason (`INFORME_RECOLECCION_LOGS.md`).

## Open items
- VERSIONINFO fix (OBSERVED): 1.0.16.0 RT_VERSION/16 used string name `VS_VERSION_INFO`; Windows APIs require numeric name `1`. 1.0.16.2 uses numeric `1` and live `VersionInfo` returns FileVersion/ProductVersion `1.0.16.2`, CompanyName `garnet-woa`, and FileDescription.
- 1.0.15.1 fix untested in standby; P7 release pending.

Sources merged (2026-11-29): `_ft_polish.md`, `_ft_polish_inventory.md`, `_search_touch_idle.md`; earlier merges: `docs/archive/INDEX.md`.
