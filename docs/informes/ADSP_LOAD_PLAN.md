# ADSP load from UEFI — owner (working since G56f, 2026-11-29)

Battery on top of it: [WIN_BATTERY.md](WIN_BATTERY.md). UFS rules: [NOUFS_WRITE_RISK.md](NOUFS_WRITE_RISK.md) and `AGENTS.md`. Per-boot evidence: `the per-boot image history`.

## 1. Verdict

**OBSERVED:** the ADSP starts in UEFI via `PILDxe.ProcessPilImage(L"FULL_ADSP")` on G56f `c89c4087b8cfbb8d8f0ad24d047568345f0739ea81541fec780268b955479aa4`: `KEP: ad2 l=00 r=00 p=00`, `KEP: ad4 h=00 5=00 6=00 7=00 s=0`, no GIC loop. Repeated on G57 and G58; every recipe since G59 `27f02bc5…` carries it (screen `KEP: adsp=<hex>`).
**INFERRED:** it needs all three of: stock-like UFS, `gEfiPartitionRecordGuid` on `modem_a`, and IPCC GSIV `0x105–0x107` masked before PIL. A successful PIL call does not prove GLINK or battery.

## 2. Working route (one action in `PlatformBootManagerAfterConsole`)

- SdccDxe + UFSDxe as in the removed upstream entries; `UFSDxe.inf` → `UFSDxe.patched.efi` `2d80f0c6…` (garnet platform selection, 8-byte delta from `d327c904…`). Keep `PcdEmuVariableNvModeEnable=TRUE`, RuntimeDxe only, **no** Qualcomm VariableDxe. Stock LOGFS flush and the UFS EBS callback stay allowed; LOGFS compared once (`collect/2026-11-29-logfs-pre-ufs`, `collect/2026-11-29-logfs-post-g56`), no Android write seen.
- `Binaries/garnet/RawFiles/uefipil.cfg` `[FULL_ADSP]`: `Type=elf_split`, **`PartiLabel=modem_a`**, `#PartiGuid` commented (Basic-Data `EBD0A0A2-B9E5-4433-87C0-68B6B72699C7` matches many LUs; exactly one match is required), `ImagePath=\image\adsp`, `SubsysID=1`, `ResvMemoryStart=0x9F500000`, `ResvMemorySize=0x3100000`, `ImageLoadInfo=Yes`, `OverrideElfAddr=Yes`, `ProxyGuid=36FE27E1-33E9-45AD-98DA-C88438CA8816`.
- `EfiBootManagerConnectAll()` first, then find the unique `modem_a`. If it lacks `gEfiPartitionRecordGuid` (`FE2555BE-D716-4686-B9D0-79DB5921B70D`), install a 128-B copy of its GPT entry in memory. No UFS write.
- Before PIL, `DisableInterruptSource` on `0x105`, `0x106`, `0x107` (SPI 229/230/231 +32) through `gHardwareInterruptProtocolGuid`.
- Call slot 0 `ProcessPilImage(L"FULL_ADSP")` once. On success skip the G51/G52 charger write `CHGR+0x58 = 0x2658 = 0x4B` (`mKepAdspStarted`), so the ADSP battery manager is not raced.
- **Hazards:** without the IRQ mask UEFI loops forever on `Spurious GIC interrupt: 0x105` (G56e). Do not force `QcomChargerDxe`: its low-voltage route can enter or reboot into charger mode.

## 3. What each step solved

| Image | Result |
|---|---|
| G56 `a4ac4f99` | no UFS partitions without ConnectAll |
| G56b `13e8fd74` | `modem_a` found (`b=85 g=7F u=00 f=01`); `Failed to get MDT size` |
| G56c `65e72125` | `\image\adsp.mdt` (7164 B) readable outside PIL, so not a FAT or path problem |
| G56d `e81dd570` | `gEfiPartitionRecordGuid` unsupported in Mu → PILDxe cannot match the label |
| G56e `ffb5501c` | infinite spurious GIC interrupt |
| **G56f `c89c4087`** | **ADSP started** |
| G58 `478ab646` | read-only TCSR probe `KEP: tz=0000000080AFF320` |

## 4. PIL ABI (static; `PILDxe.efi` `eff625be865ccfe84c9cbd8de2dc715ccd1421c936d77b5f5129af33ac59d3ee`)

Protocol `1f4f1da3-4d8d-4894-ba2a-13d3207f9739`, rev `0x10003`, data `0x18198`, slots `0x181a0…0x181c8`; no `This` (x0 = first real argument).

| Slot | Function (names INFERRED) |
|---|---|
| 0 | `ProcessPilImage(CHAR16 *Name)`; internal 0/9 → EFI_SUCCESS else `0x80000001` |
| 1 | `ProcessPilImageEx(config*)` |
| 2 | fw buffer/bare ELF; forces SubsysID 20 |
| 3 | `Shutdown(UINT32 SubsysID)` |
| 4/5 | `GetConfigById` / `GetConfigByName` (0x118-B cfg) |

32 runtime configs at `0x187d0`, stride `0x118`. Auth `0x329c`: SCM `0x02000201` init, `0x02000202` mem-setup, `0x02000205` auth. There is no DSP-ready poll and no EBS handler: never call unverified slots.

**Keys parsed** (`0x3d00..0x4498`): `Type` (`elf_fv`=1/`elf_single`=2/`elf_split`=3), `FwName` (≤31 CHAR16), `SubsysID` (decimal), `PartiLabel` (only if `PartiGuid` is zero), `PartiRootGuid`, `PartiGuid` (wins over label), `ImagePath` (`%s.mdt` appended), `ResvMemoryStart/Size` (hex), `ImageLoadInfo`/`Unlock`/`OverrideElfAddr` (absent→1), `ProxyGuid`, `[RETAIL]`/`[AUTO]`. Not parsed: `CfgVersion`, `PartitionLabel`, `PreImage`, `QfpromSkuAddr`, `BackupParti*`, `ResvRegion*`, `UseFat`, `MountPoint`, `LoadAddr`.

`Failed to get MDT size` (`0x6f04`) = Open/GetInfo error or zero size, including a partition the label could not match.

**Screen legends:** `KEP: ad1 r=<0|1> b=<all BlockIo> g=<GPT> u=<UFS DP> f=<modem_a>`; `ad2 l=<LocateProtocol> r=<partition-record> p=<PIL status>` (00 ok, 0E Not Found, EE not reached); `ad3 n=<SimpleFS> s=<HandleProtocol> v=<OpenVolume> o=<Open> z=<MDT size> k=<BlockSize>`; `ad4 h=<interrupt protocol> 5/6/7=<disable> s=<post-PIL state>`.

## 5. Not chosen

- Not chosen: RAM disk with the firmware on the USB ESP (G54–G54c) — no SimpleFS handle appeared, PIL never reached.
- Not chosen: loading from Windows (`qcsubsys8280.sys`/`qcpil.sys`/`qcscm.sys`) — it would restart the UEFI-loaded ADSP; PIL-TZ `E2EB84C1-4068-4994-A48F-F3AC0D38DC29` has no provider here.
- Not chosen: flashing or a persistent UFS write — forbidden.

## 7. ADSP memory vs Windows RAM (static + read-only Windows registry, 2026-11-29)

Sources: Android DT `reserved-memory` (`collect/collect_android_20261127T011645Z/dt_base.tar`), `MemoryMapLib.c`, `uefipil.cfg`, Windows `HKLM\HARDWARE\RESOURCEMAP\System Resources` (image of that boot not recorded; before `HYP Reserved` was returned in G100).

- OBSERVED: UEFI loads the ADSP at the Android address `0x9F500000/0x3100000`. Windows Loader Reserved `0x84B00000-0xA3F00000` covers it (UEFI "PIL Reserved" `0x84B00000/0x1C900000` + "Display Demura" `0xA1400000/0x2B00000`). No other firmware carveout overlaps Windows RAM. UEFI CDSP window `0x89B00000/0xF00000` ≠ Android `0x89400000/0xA00000`, both reserved.
- OBSERVED Windows-owned overlaps: `xbl_ramdump` `0xA6B80000/0x280000`, `xbl_sc` `0xA6E00000/0x40000`, Android `ramoops` `0xA7000000/0x400000`. INFERRED low risk: XBL crash path and Android pstore only.
- INFERRED: Windows cannot overwrite ADSP memory. The ADSP top 18 MiB `0xA1400000-0xA2600000` overlaps Display Demura, as in the stock map (`0x1DB00000`).
- UNKNOWN: demura use on garnet; firmware use of `0xA3F00000-0xA6000000`.
