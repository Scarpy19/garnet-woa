# Log and dump collection — current procedure

Current procedure. Agreed 2026-11-24; used for all captures G13–G29. Safety rules: `AGENTS.md`, Captures; dumps live in `dumps/` (0700, moved from repo root 2026-11-29); state in `docs/STATUS.md`.
History: 10 s DIAG pauses removed 2026-11-25; DEBUG level unchanged. Dumps `ramdump_txtring_20261124_004330` and `ramdump_wlfixed_8e85132f_20261124_014759` deleted; the latter belongs to image `76866062…`.

## Verified facts
| Fact | Evidence |
|---|---|
| `qdl ramdump` accepts a segment filter, **host side** | `sahara.c:900`: match → `skipped per filter` + `continue`, no `MEM_READ` sent |
| 6 of 8 GiB discardable **for UEFI/boot questions** | `load.cmm`: DDRCS1_0/DDRCS2_0/DDRCS2_1 @ 0x800000000/0x880000000/0x900000000 (2 GiB each) |
| `DDRCS0_0` = 0x80000000–0xFFFFFFFF | UEFI rings (C1/PROTOLOG/BLOCKLOG) and winload live here |
| DEBUG level `0x80000002` = ERROR\|WARN | `garnet.dsc:40` |
| `AdvLoggerPkg` present, not enabled | plan B if local ring fails |

## Which capture
- **Full** (default for Windows questions: kernel, drivers, pool data such as touch `FTBRCRMB`, WHEA): Windows uses high RAM. Command in the checklist below. ~350–400 s.
- **Filtered** (UEFI/boot-only questions, data known to be in `DDRCS0_0`):
```sh
umask 077; cd dumps; mkdir -m 700 ramdump_<tag>_<hash8>_<ts>; cd ramdump_<tag>_<hash8>_<ts>
../../sources/qdl/build/qdl ramdump -o . \
  'DDRCS0_0*,load.cmm,RST_STAT*,PMIC_PON*,PMON_HIS*,DBG_EN*,FSM_*,DDR_DATA*,sbl_pmic_dump*,SMEMINFO*,OCIMEM*,CODERAM*,DATARAM*,MSGRAM*' \
  > capture.log 2>&1
python3 ../../.opencode/skills/garnet-dump-extract/scripts/dump_scan.py validate --dir . --hash --out 20
```
**UNVERIFIED:** earlier filtered captures were reported as ~91–96 s with 30 dumped + 20
`skipped per filter` = 50 announced regions; their logs were not retained for this review.
A filtered dump proves nothing outside `DDRCS0_0`.
`RST_STAT` 0x03 = watchdog (check WDOGBITE in MSGRAM7), 0x42 = forced.

## Validate every dump
1. dumped + skipped == full announced table; `dumped successfully` = number of matching patterns, not fixed.
2. Sizes vs known list (DDRCS0_0 2147483648 B; OCIMEM 176128; CODERAM 98304; DATARAM 32768; MSGRAM0..15 1024 each).
3. `load.cmm` present, DDRCS0_0 at 0x80000000; rings valid by magic/nonce/canaries.
4. Compare the final Sahara error with earlier captures (trailing `ERR: SAHARA: failed to read request from device` is known; do not recapture for it).
5. Record last visible screen line and approx. time to black screen/crashdump.

## Reset reason (PON)
Question it answers: why did the phone reset (Windows reboot with no dump/KP41)?
- **Read-only method (preferred):** after the unexpected reset, let it boot Android (do this BEFORE `adb reboot bootloader`; INFERRED: the next reset overwrites the reason) and run `adb shell cat /proc/cmdline | tr ' ' '\n' | grep reason` → `bootinfo.pureason` / `bootinfo.pdreason`. Then reboot to bootloader.
- OBSERVED cmdline values: `pureason=0x80001`, `pdreason=0x80` (`collect/collect_android_20261127T011645Z/cmdline.txt`) with dmesg `PMIC PON log: Reset Trigger: PS_HOLD`, `Reset Type: WARM_RESET`; `pureason=0x20011` (`collect/android_full_20261127T200050Z/dmesg_now.txt`). High bits `0x80000`/`0x20000` UNKNOWN (XBL extension).
- PMK8350 = SID0; DT `pon_hlos@1300`: PON_HLOS SID0 `0x1300` (kpdpwr/resin IRQs), PON_PBS SID0 `0x0800` (reason regs, read by XBL). Compat `qcom,pm8998-pon`, gen3 subtypes `0x09` (HLOS)/`0x08` (PBS); Linux gen3 skips reason regs; `pmic-pon-log` reads SDAM@`7400` (data from `0x7440`, format UNKNOWN).

| SPMI SID0 | reg | confidence |
|---|---|---|
| `0x08C0` | PON_REASON1: b0 HARD_RESET, b1 SMPL, b2 RTC, b3 DC_CHG, b4 USB_CHG, b5 PON1, b6 CBL, b7 KPDPWR | HIGH (pureason low byte `0x01`, `0x11`) |
| `0x08C2` | WARM_RESET_REASON1: b7 PS_HOLD, b6 PMIC_WD, b5 SW (ARM WDT), b4 TFT, b3 KPDPWR+RESIN, b2 RESIN, b1 KPDPWR, b0 RTC | b7 CONFIRMED (`pdreason=0x80`); rest INFERRED |
| `0x08C7` OFF_REASON, `0x08C8`/`0x08C9` FAULT_REASON1/2, `0x08CA` S3_RESET_REASON | gen2 offsets (qpnp-pon) | INFERRED |

Classify `pdreason`/w1: `0x80` controlled AP reboot (PS_HOLD); `0x40` PMIC watchdog (AP hung); `0x20` ARM WDT/PSCI; `0x00` not a warm reset → check PON_REASON1. UEFI alternative (needs an image): `EFI_QCOM_PMIC_PON_PROTOCOL` (`EFIPmicPon.h`) `97044b58-fea4-4ad0-9d0b-e417d60f11a1` `GetPonReason`/`WarmResetStatus`, or `ReadLong(Bus 0, SID 0)` of the regs above. Superseded: "PON base SID2+0x900", `0x904`/`0x908`/`0x90A` (search guess, `_search_touch_idle.md`).

## Cross-cutting rules
- One variable per image; keep hash + banner + `load.cmm` per capture; never mix boots (nonce + cntvct).
- Screen is the backup: note the last visible line of every test.
- UEFI text ring does not see Windows (Windows does not write DEBUG via UEFI `SerialPortLib`). Proof for a peripheral milestone = retained driver-specific evidence (e.g. `FTBRCRMB`), not "driver loaded".
- Trim to metadata after analysis (done: G13, G14, G17b, G17c, G23, G29×3).

## Capture checklist + instrumentation lessons (moved from AGENTS.md 2026-12-07)
- **Before running:** `sha256sum sources/qdl/build/qdl` must be `e0474abc2537f86347d7cd6369a57372368ae670a04b1c897bef39e3c39d24fe`; mismatch → abort and tell the user. Only full crashdumps or specific partitions, read-only; new `0700` directory under `dumps/` or `collect/` per capture (any name).
- Record date, VID:PID `05c6:900e`, USB serial `<GARNET_USB_SERIAL>` (QUSB_BULK_SN; adb serial `<GARNET_ADB_SERIAL>` is different), qdl sha256, command, dir. `fastboot devices`/`adb devices` empty, no other capture tool, ≥8.1 GB free.
- `umask 077; cd dumps; mkdir -m 700 ramdump_<tag>_<hash8>_<ts>; cd …; ../../sources/qdl/build/qdl ramdump -o . > capture.log 2>&1` (never a reset flag). Trailing `ERR: SAHARA: failed to read request` is known.
- Validate: `python3 -I ../../.opencode/skills/garnet-dump-extract/scripts/dump_scan.py validate --dir . --hash --out 20` (50/50, no `.partial`); device still `05c6:900e` same serial. Analyze before any new build; bound scans (`--start/--end/--out`); trim after analysis (keep slices around cited PAs).
- Windows bugcheck in dump: KiBugCheckData (e.g. PA 0x800cfdc60 on 22631 with nt at PA 0x800000000); method `WHEA_DUMP_METHOD.md`.
- Crashdump reads RAM: writers of hot sensors need `dc civac`. RAM breadcrumbs: magic + stage + cntvct (e.g. `FTBRCRMB`, 64-B aligned). Trampoline order `ldr x16,[pc,#8]; br x16; literal64`. Verify page-table root from the same dump.
- UEFI Log Buffer `0xA7600000–0xA7700000` may hold residual Android logs; correlate by clock/boot id.
- After repeated BSODs Windows boots WinRE (build 22621, 1 CPU): verify 22631 before concluding (`recoveryenabled` No).
- Protected/unclocked MMIO read from a Windows driver → `WHEA_UNCORRECTABLE_ERROR`; Windows writes no minidumps to USB.
