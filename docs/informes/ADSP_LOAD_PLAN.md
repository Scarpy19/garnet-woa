# ADSP load plan — owner (UEFI PIL working on G56f–G59, 2026-11-29; G57/G58 images deleted)

Firmware/BattMngr wire facts: [ADSP research](../archive/informes/ADSP_WINDOWS_RESEARCH.md).
Working battery: [WIN_BATTERY.md](WIN_BATTERY.md). UFS rules:
[NOUFS_WRITE_RISK.md](NOUFS_WRITE_RISK.md) and `AGENTS.md`. Per-boot ground
truth: `the per-boot image history`. Routes below are boot-separated.

## 1. Verdict

**OBSERVED:** ADSP starts in UEFI via `PILDxe.ProcessPilImage(L"FULL_ADSP")`
on G56f `c89c4087b8cfbb8d8f0ad24d047568345f0739ea81541fec780268b955479aa4`:
`KEP: ad2 l=00 r=00 p=00` (protocol OK, partition record installed, PIL
success), `KEP: ad4 h=00 5=00 6=00 7=00 s=0` (IPCC IRQs masked before PIL;
post-PIL line still masked), no `pil-full_adsp` errors, no GIC spurious loop.
G57 (battery nodes) and G58 (TZ probe) repeated `l=00 r=00 p=00`.
**INFERRED:** the working recipe needs all three of: stock-like UFS,
`gEfiPartitionRecordGuid` on `modem_a`, and IPCC GSIV `0x105–0x107` masked
before PIL. A successful PIL call does **not** prove GLINK or battery function;
that needs `WIN_BATTERY.md`.

## 2. Working UEFI route (one action in `PlatformBootManagerAfterConsole`)

- Restore SdccDxe + UFSDxe exactly as the removed upstream entries; keep
  `UFSDxe.inf` → `UFSDxe.patched.efi` sha256 `2d80f0c6…` (garnet platform
  selection; 8-byte delta from `d327c904…` is unrelated to WriteBlocks/UNMAP/
  RPMB/GPT). Keep `PcdEmuVariableNvModeEnable=TRUE`, RuntimeDxe only, **no**
  Qualcomm VariableDxe. Stock LOGFS ULog/Env flush and the UFS EBS device-mode
  callback remain allowed; baseline/post LOGFS read done once
  (`collect/2026-11-29-logfs-{pre-ufs,post-g56}`), no Android write seen.
- `Binaries/garnet/RawFiles/uefipil.cfg` `[FULL_ADSP]` active block:
  `Type=elf_split`, **`PartiLabel=modem_a`**, `#PartiGuid` commented
  (Basic-Data `EBD0A0A2-B9E5-4433-87C0-68B6B72699C7` matches many UFS LUs;
  selector requires exactly one match), `ImagePath=\image\adsp`, `SubsysID=1`,
  `ResvMemoryStart=0x9F500000`, `ResvMemorySize=0x3100000`,
  `ImageLoadInfo=Yes`, `OverrideElfAddr=Yes`,
  `ProxyGuid=36FE27E1-33E9-45AD-98DA-C88438CA8816`. No invented keys.
- `EfiBootManagerConnectAll()` first; scan BlockIo GPT handles for the unique
  `modem_a` label (`b=85 g=7F u=00 f=01` on G56b). If
  `HandleProtocol(ModemHandle, gEfiPartitionRecordGuid)` says absent,
  `AllocatePool` a 128-B `EFI_PARTITION_ENTRY`, `CopyMem` from the matched
  GPT entry and `InstallMultipleProtocolInterfaces` — no UFS write.
  GUID `FE2555BE-D716-4686-B9D0-79DB5921B70D` (QcomPkg.dec:71).
- Before PIL, `LocateProtocol(gHardwareInterruptProtocolGuid)` → v1
  `EFI_HARDWARE_INTERRUPT_PROTOCOL`; `DisableInterruptSource` on `0x105`,
  `0x106`, `0x107` (SPI 229/230/231 +32). Without this, G56e looped forever on
  `Spurious GIC interrupt: 0x105` (ADSP asserts IPCC, UEFI GIC has no handler).
- Call slot 0 `ProcessPilImage(L"FULL_ADSP")` once. On success skip the G51/G52
  EBS FV write `CHGR+0x58 = 0x2658 = 0x4B` (`mKepAdspStarted`) so ADSP
  battmgr is not raced. `QcomChargerDxe` is **not** forced: its low-voltage
  charger-FW route loads via `ProcessPilImageExt`, connects PMIC GLINK and can
  enter/reboot charger mode.
- No RamDiskDxe, no USB/FS scan, no extra UFS mount/writer, no persistent vars.

## 3. Boot evidence (per-boot log; hashes verified on disk)

| Image | sha256 (prefix) | OBSERVED result |
|---|---|---|
| G56 | `a4ac4f99` | `ad1 r=1 u=0 f=0`, `ad2 l=EE p=EE`: no UFS GPT partitions enumerated without ConnectAll |
| G56b | `13e8fd74` | `b=85 g=7F u=00 f=01`, `l=00 p=01`: modem_a found; `Failed to get MDT size` (`EFI_LOAD_ERROR`) |
| G56c | `65e72125` | `ad3 n=06 s=00 v=00 o=00 z=1BFC k=1000`: `\image\adsp.mdt` 7164 B readable on modem_a; PILDxe still fails |
| G56d | `e81dd570` | trace triplets `H964Ex00 H0957x00 HFE25x03`: `gEfiPartitionRecordGuid` unsupported in Mu → PILDxe cannot match label |
| G56e | `ffb5501c` | infinite `Spurious GIC interrupt: 0x105` before menu; user force-rebooted |
| **G56f** | **`c89c4087`** | **`ad2 l=00 r=00 p=00`, `ad4 … s=0` → ADSP STARTED**; Windows connected |
| G57 | `9de825a2` | G56f + five DSDT battery nodes → Windows battery works with drivers (`WIN_BATTERY.md`) |
| G58 | `478ab646` | G56f + read-only TCSR probe: `KEP: tz=0000000080AFF320` → TZ_WONCE confirmed |

All images: `fastboot boot Mu-garnet-gNN.img` from `sources/Mu-Silicium-v4.1/`.
G56 first build `40ecf42b…` (G58) was superseded by `478ab646…` (stale AML
mtime); do not reuse. G53/G55 (OTG) and G49–G56e are superseded test builds (images deleted 2026-11-29 except G55).

## 4. PIL ABI (static; `PILDxe.efi` sha256 `eff625be865ccfe84c9cbd8de2dc715ccd1421c936d77b5f5129af33ac59d3ee`)

Protocol `1f4f1da3-4d8d-4894-ba2a-13d3207f9739`, rev `0x10003`, data
`0x18198`; slots at `0x181a0…0x181c8`; no `This` (x0 = first real arg).

| Slot | Function (names INFERRED) |
|---|---|
| 0 | `ProcessPilImage(CHAR16 *Name)` → lock `PIL_Lock`, name lookup, load; internal 0/9 → EFI_SUCCESS else `0x80000001` |
| 1 | `ProcessPilImageEx(config*)` |
| 2 | fw buffer/bare ELF; forces SubsysID 20 |
| 3 | `Shutdown(UINT32 SubsysID)` |
| 4/5 | `GetConfigById` / `GetConfigByName` (copies 0x118-B cfg) |

`0x3a8c` compares UTF-16 names at cfg+0xc case-folded; 32 runtime configs at
`0x187d0` stride `0x118`. Auth `0x329c`: PIL-proxy events 1/2, SCM
`0x02000205` (also `0x02000201` init, `0x02000202` mem-setup) via QCOM SCM protocol
`0x180d8` +0x38; wrapper ORs `0x40000000`. No DSP-ready poll and no EBS
handler: never call unverified slots. Success `p=00` only means the PIL call
returned.

**`uefipil.cfg` keys parsed** (strings `0x139d7..0x13ac1`, parser
`0x3d00..0x4498`): `Type` (`elf_fv`=1/`elf_single`=2/`elf_split`=3),
`FwName` (cfg+0xc, ≤31 CHAR16), `SubsysID` (+0xec decimal), `PartiLabel`
(+0x4c, used only if `PartiGuid` zero, case-folded), `PartiRootGuid` (+0x8c),
`PartiGuid` (+0x9c, wins over label), `ImagePath` (+0xac; `%s.mdt` appended),
`ResvMemoryStart/Size` (+0xf0/+0xf8 hex), `ImageLoadInfo`/`Unlock`/
`OverrideElfAddr` (bool; absent→1), `ProxyGuid` (+0x104), `[RETAIL]`/`[AUTO]`.
Not parsed here: `CfgVersion`, `PartitionLabel`, `PreImage`, `QfpromSkuAddr`,
`BackupParti*`, `ResvRegion*`, `UseFat`, `MountPoint`, `LoadAddr`.

`0x6f04` `GetMdtSize` (OBSERVED pseudo-C): `%s.mdt` is formed from cfg
`ImagePath`; `0x75a8` re-selects the partition (BlockIo enumerate, reject
removable, GPT HD DP, one match), SimpleFS `964e5b22-6459-11d2-8e39-00a0c969723b`,
`OpenVolume`, `Root->Open(read)`, `GetInfo(gEfiFileInfoGuid)` with 0x150-B
buffer (retry on `EFI_BUFFER_TOO_SMALL`), size from `Info+8`, then Close.
No `Read`/`SetPosition`/`FileInfo` prefix; `Failed to get MDT size` means
Open/GetInfo error or zero size; `Failed to load metadata` only propagates.
G56c proved the same file is readable outside PIL, so FAT/DXE/cfg-path errors
were ruled out; the missing partition-record protocol was the real blocker.

**Screen legends:** `KEP: ad1 r=<0|1> b=<all BlockIo> g=<GPT> u=<UFS DP> f=<modem_a>`;
`ad2 l=<LocateProtocol> r=<partition-record> p=<PIL status>` (00 ok, 0E Not
Found, EE not reached); `ad3 n=<SimpleFS> s=<HandleProtocol> v=<OpenVolume>
o=<Open> z=<MDT size> k=<BlockSize>`; `ad4 h=<interrupt protocol> 5/6/7=<disable>
s=<post-PIL state>`; `t0..t3` = last 12 traced calls in 4 lines
`KEP: tN KGGGGIS …`: `H` HandleProtocol, `P` OpenProtocol, `L` LocateHandleBuffer,
`Q` LocateProtocol, `V` OpenVolume, `O` File Open, `G` GetInfo, `R` Read,
`D/W/S/F` denied Delete/Write/SetInfo/Flush (all return `EFI_WRITE_PROTECTED`);
`GGGG` = GUID Data1>>16, `I` = modem BlockIo index or `x`, `S` = status low byte.

## 5. Public research (condensed, static)

OBSERVED: `pil-squasher <out.mbn> <in.mdt>` joins split firmware but does not
re-sign; Linux `mdt_loader.c` substitutes `b%02d`; success logs are
`LocateProtocol:gEfiPilProtocolGuid Success!` /
`PILProtocol->ProcessPilImage: Success!`; failure logs (`Failed to get MDT
size`, `Failed to validate metadata`, target panic, `0x42000201`) accompany
botched flashes/tampering, no posted fix. PILDxe cfg is a freeform FV file
(GUID `21E9BDD9-6C3F-4F10-84A5BBEC322741F1`); NVRAM `{Section}.{Setting}`
override (Binarly CVE-2022-40517). `qebspil` (SC7180/SC8280XP/X1E80100) uses
ESP `/firmware/`, PAS_INIT/MEM_SETUP/AUTH_RESET, late EBS plus Linux takeover
patches; UniXNU nuwa suppresses an ABL panic by emptying `[AUTO]`; HDK855:
removing PIL from DXE breaks WOA drivers. UNKNOWN/no public source tied those
errors to partition mount, FAT 4K sectors, `ImagePath` case or UFS LUN layout.

## 6. History / parked routes

- **RAM disk (G54–G54c, superseded; images + collect/…-adsp-ramdisk deleted 2026-11-29):** 32-MiB GPT/FAT image from USB ESP
  (`b31368ec…`), RamDiskDxe, 10-s bounded retry. G54b `ad1 r=1 f=00/EE`,
  G54c `t=29` still zero SimpleFS handles in AfterConsole; PIL never reached.
  G56 removed the disk, USB scan and RamDiskDxe; ESP copy deleted from running
  Windows. Historical detail in the pre-organize#7 snapshot.
- **Windows PIL (parked):** production `qcsubsys8280.sys`/`qcpil.sys` (`QCOM06E0`/
  PIL-TZ `E2EB84C1-4068-4994-A48F-F3AC0D38DC29`)/`qcscm.sys`; ADSP ext INF
  loads `qcadsp8280.mbn`, `battmgr.jsn`, alignment `0x100000`, reservation
  `0x2000000`, `SubsysUefiLoadedImageAction=2`, TZ proc ID `0x1F`. Binding
  would restart the UEFI ADSP → omitted (no `QCOM061B`/`QCOM06E0`). X1E A14
  report: `qcsp.sys` needs absent `QCOM0C87`; PIL-TZ GUID registered but not
  activated (`0xC000003B`). Donor HW IDs skipped: `QCOM0609/0617/061F/0620/
  0629/065C/0682/0696/06C1/06DF`, 8380 `QCOM0C1B/0C09/0C0D/0C84/0CA4`;
  UCSI `qcusbcucsi8280.inf`/`qcppx8280.sys` need PEP perf states — skip.
- Donor inventory (untrusted `downloads/adsp_acpi_reqs_20261129/`): tree
  `ad6e4728…`, `SHA256SUMS.txt` `dc0c3d75…`, DSDT tree `2e58842f…`,
  x13s `e83edbb4…`, devkit `27c73098…`, SP12 `64613c7f…`. Donor ACPI nodes
  SCM0 `QCOM04DD`, UCS0 `QCOM06A4`, IPCC `_CID=QCOMFFE2`; PILDxe selector uses
  BlockIo GUID `964e5b21-6459-11d2-8e39-00a0c969723b` with fallback
  `6848de61-eb61-4def-9a8e-3817cbeb8f1c`. 8380 ADSP
  `0x3a00000+0x11000`, TZ ID `0x29`; SLM1 `0x03AC0000+0x2C000`. No donor
  `_DSD` or `firmware-name`; our minipep is touch-only.

## 7. ADSP memory vs Windows RAM (static + read-only Windows registry, 2026-11-29)

Sources: Android DT `reserved-memory` (`collect/collect_android_20261127T011645Z/dt_base.tar`),
`MemoryMapLib.c`, `uefipil.cfg`, Windows `HKLM\HARDWARE\RESOURCEMAP\System Resources`
(read-only; image tag of that boot NOT recorded).
- OBSERVED: UEFI PIL loads ADSP at the Android address `0x9F500000/0x3100000`
  (end `0xA2600000`). Windows Loader Reserved `0x84B00000-0xA3F00000` = UEFI
  "PIL Reserved" `0x84B00000/0x1C900000` + "Display Demura" `0xA1400000/0x2B00000`;
  Windows Physical Memory has no byte of it. CDSP/MPSS/WPSS/camera/video/IPA,
  WLAN FW, AOP, SMEM, CPUCP, HYP, VM PIL, TZ/QTEE, global_sync, splash: 0 overlap.
  UEFI CDSP window `0x89B00000/0xF00000` ≠ Android `0x89400000/0xA00000` (both reserved).
- OBSERVED Windows-owned overlaps: `xbl_ramdump` `0xA6B80000/0x280000`, `xbl_sc`
  `0xA6E00000/0x40000` (inside UEFI "DBI Dump"), Android `ramoops` `0xA7000000/0x400000`.
- INFERRED: Windows cannot overwrite ADSP memory (fits ADSP alive after EBS, G57).
  Overlaps above are XBL crash path / Android pstore only → low risk.
  Firmware-internal: ADSP top 18 MiB `0xA1400000-0xA2600000` overlaps Display
  Demura; stock uefiplat PIL Reserved `0x1DB00000` overlaps it the same way.
- UNKNOWN: demura use on garnet; any firmware use of `0xA3F00000-0xA6000000`
  (not in MemoryMapLib; Windows RAM; no Android carveout).

**Decision:** use the working UEFI route for this phase; fix the qcGLINK
boot-order race and bake a clean recipe image before any publication
(both done 2026-11-29: startup task; recipe G59 `27f02bc5…`, screen `KEP: adsp=<hex>`). No
persistent UFS write, no flashing, no qfprom read.
