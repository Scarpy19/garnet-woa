# Goal history — Windows 23H2 ARM64 reaching desktop on garnet (SM7435-AB)

Goal reached 2026-11-26 (user observation). Authoritative chronology:
`docs/informes/INFORME_HANDOFF_ID24.md` §§1–34 (§34 = desktop; archived, see `docs/archive/INDEX.md`). This file is a
compact index into the archive for a future agent; it does not replace that report.

## Boot chain (pre-Goal → Goal)

Android bootloader → `fastboot boot Mu-garnet*.img` (RAM only, UFS/USB untouched)
→ Mu-Silicium v4.1 UEFI (DXE incl. Qualcomm binaries XhciDxe/UsbConfigDxe/
XhciPciEmulationDxe) → ACPI tables installed → `bootmgfw.efi` (USB ESP)
→ `winload.efi` → `ntoskrnl.exe` → ACPI/USB enumeration of the boot USB disk
→ OOBE → desktop.

Early era (pre-2026-11-25) failed before `bootmgfw.efi` even parsed BCD (root
cause 0, missing ACPI). Middle era failed inside `bootmgfw.efi` before winload
(root cause 1, fake RAM region/MMU alias). Late era loaded winload+kernel but
hung or BSOD'd before/while mounting the boot USB disk (root causes 2–5).

## Root causes found and fixes (chronological)

0. **No ACPI at all → `BlInitializeLibrary failed 0xC0000225`** (2026-11-21,
   24H2 era). Windows ARM64 requires ACPI (RSDP/FADT/MADT/GTDT/DSDT) in the
   UEFI Configuration Table; garnet shipped none. Fix: enable
   `AcpiTableDxe`/`AcpiPlatformDxe`/`AcpiTables.inf`. Archive:
   `docs/historico/INFORME_BLINITIALIZELIBRARY_0xC0000225.md` (archived, see `docs/archive/INDEX.md`).

1. **Fake `WinBoot ImageBase` RAM region + VA→PA alias `0x10000000→0xF3C00000`**
   (root cause of the bootmgfw-internal MMU-routine hang at RVA `0x22FFBC`,
   and later of `TTBR0_EL1=0x102A4000` pointing into non-backed RAM).
   `MemoryMapLib.c` declared `0x10000000` as conventional RAM while
   `MemoryInitPeiLib` silently redirected its physical output to `0xF3C00000`;
   any consumer treating the virtual address as physical (e.g. a stale TTBR)
   walked a page table that was never there. Fix (image `edcdba18…`, "NOALIAS"):
   remove the fake HOB and the alias; `MemoryInitPei.c` now sets
   `VirtualBase = PhysicalBase`. Result: winload executes, `ExitBootServices`
   is reached, `ntoskrnl.exe` loads into RAM. Diagnostic trail (C1/PROTOLOG/
   BLOCKLOG breadcrumb rings) that found this is the closed "BREAD" era.
   Archive: `docs/historico/INFORME_C1_BREADCRUMBS.md`,
   `docs/historico/INFORME_AUDITORIA_ERRORES.md`,
   `docs/historico/VERIFY_NOALIAS_TTBR0.md`,
   `docs/historico/AUDIT_NOALIAS_IMAGE.md`,
   `docs/historico/INFORME_HANG_BOOTMGW_MMU.md` (archived, see `docs/archive/INDEX.md`).

2. **ACPI MADT/GTDT copied from an SM8250/Kona template**: GICD/GICR bases
   wrong (`0x17a00000`/`0x17a60000` vs garnet's real `0x17200000`/`0x17260000`,
   colliding with the RPMh RSC range), GTDT timer frame/IRQ mismatched DTS,
   stale MSI frame. Combined with re-enabling `KernelErrataPatcherLib` (KEP:
   ACTLR_EL1/AMU/GIC-IRM errata patches these A78/A55 cores need on this
   Windows build; winload PDB match = "Legacy" codebase, 22631.2715). Fix
   (image `fcb5f50e…`): correct GICD/GICR/GTDT, drop the bogus MSI frame, no
   IORT (never needed — root cause 4). Result: kernel runs to a roulette/BSOD
   `0x7B` — expected progress, not failure. Archive:
   `docs/historico/ACPI_FIX_GARNET.md`, `docs/historico/KEP_REENABLE.md`,
   `docs/historico/PLAN_POST_WINLOAD.md` (archived, see `docs/archive/INDEX.md`).

3. **No ACPI USB controller node at all** → Windows cannot see any disk.
   Fix (image `bbc5e737…`): standalone `Device(USB0)`, `_HID "PNP0D10"`
   (generic xHCI, matches inbox `usbxhci.inf`), MMIO `0x0A600000`/`0x100000`,
   IRQ GSIV 165. Immediate new failure: SoC watchdog bite (AOP
   `ABORT→SIGNALS→RSC_NEED→WATCHDOG→WDOGBITE` sequence) shortly after
   `usbxhci.sys` starts touching the controller.
   Archive: `docs/historico/DUMP_KEPACPIUSB_BBC5E737.md`,
   `docs/historico/AOP_ABORT_DECODE.md`, `docs/historico/HYP_TZ_FAULT_HUNT.md` (archived, see `docs/archive/INDEX.md`).

4. **`usbxhci.sys` 64-bit MMIO register accesses crash the SoC** (secure
   abort → watchdog bite). Root cause confirmed via Microsoft's USB `_DSM`
   spec: function 6, returning Integer `1`, tells Windows "use 32-bit register
   access only" for this controller. Fix (image `a8371317…`, "DSM32"): add
   `_DSM` to `USB0` (bitmap `0x41` for function 0, `1` for function 6). Result:
   SoC crash disappears; `usbxhci`/`ucx01000`/`ROOT_HUB30` start and take
   interrupts, Windows now reaches a clean BSOD `0x7B` instead. PDB-based
   kernel forensics confirmed `usbxhci` started with delivered interrupts and
   retained port-status-change events, but no SanDisk PDO/FDO — disk still
   not enumerating.
   Archive: `docs/informes/ACPI_USB4_DSM32.md` (archived, see `docs/archive/INDEX.md`),
   `docs/informes/WIN_KERNEL_FORENSICS_EBSUSB.md` (kept, not in this batch),
   `docs/historico/ACPI_USB3_URS_VARIANT.md`,
   `docs/historico/ACPI_USB_DSDT_VARIANT.md`,
   `docs/historico/EBS_USB_POWERDOWN.md`, `docs/historico/USBCONFIG_EBS_PATCH.md`,
   `docs/historico/DWC3_PREINIT_EXPERIMENT.md`, `docs/historico/USB0_HANG_FIX.md`,
   `docs/historico/POSTEBS_USB_PROBE.md` (also proved DWC3 clocks/host mode and
   APSS watchdog MMIO are unaffected by/inaccessible after EBS, ruling out two
   other hypotheses), `docs/historico/SMMU_USB_HALIOMMU.md`,
   `docs/historico/SURVEY_SMMU_IORT_USB.md` (surveyed other Qualcomm Windows
   ports; confirmed no IORT is required — SID 0x80 runs in SMMU bypass,
   `SCTLR.M=0`, verified directly in a dedicated probe boot).

5. **`_CCA=1` (DMA declared cache-coherent) on `USB0` prevented disk
   enumeration**, despite the DTS `dwc3` node saying `dma-coherent`. Fix
   (image `18509d81…`, "CCA0"): set `_CCA=0` so Windows programs the SMMU
   path instead of assuming coherent bypass. Result: "Getting ready" screen
   appears — Windows found and is installing to/from the USB disk. Final
   image `06320360…` (CCA0 + read-only USB/SMMU/PORTSC probes + two 15 s
   pauses, not required for the Goal) completed OOBE with on-screen
   mouse+keyboard and **reached the desktop** (Windows 11 23H2 build
   22631.2715, 8 cores, 8 GB RAM, 2 GB "hardware reserved", touch/PEP/battery
   absent, USB-C port is USB 2.0 only).
   Archive: `docs/historico/INFORME_DATOS_PLAN_GARNET.md` (DTS memory/USB/GIC
   data used throughout), `docs/historico/BOOT_USB_DRIVERS_CHECK.md` (12/12
   Windows USB/storage boot drivers present in RAM, pointed at ACPI as the
   remaining blocker), `docs/historico/USB_BOOT_PRECEDENTS.md`,
   `docs/historico/DESIGN_USB_POWER_NO_PEP.md`.

## Minimal functional recipe (5 variables, all required, in order)

1. No fake `WinBoot` region, no `0x10000000→0xF3C00000` alias.
2. KEP re-enabled; MADT GICD/GICR + GTDT corrected to garnet's real values; no IORT.
3. ACPI `USB0`, `_HID "PNP0D10"` (generic xHCI).
4. `USB0._DSM`: function 0 → bitmap `0x41`, function 6 → Integer `1` (32-bit MMIO).
5. `USB0._CCA = 0`.

Known-good hashes (reverified with `sha256sum` in this pass):
- `Mu-garnet-portsc.img` (deleted 2026-11-28; superseded by g8b) → `063203606e82a2b398e3b3a1e592dcee0cbc1c3501d18dc9eb497d15cffa3bd2` (the exact Goal image, includes diagnostic probes/pauses — not required)
- `Mu-garnet-cca0.img` (deleted 2026-11-28; superseded by g8b) → `18509d81f7311d91d43edaff73ef7461a84f627248c74c98daf3fe811504fc08` (same recipe, no probes/pauses — minimal clean recipe, reached "Getting ready")
- `Mu-garnet-clean.img` (deleted 2026-11-28; superseded by g8b) → `c339d42658bbe567771318474d5fbeadf112b1fd4eea446cc05e875c52b3cd2c` (recipe + new ACPI core topology 4+4/PPTT 2-cluster; compiled, never booted — verify before trusting)
- `Mu-garnet-g8b.img` → `51b1854c2d4007f8765e849346281b86bd16a09174904b93e245e1f9136fff23` (phase-2 minimal recipe image, per `ESTADO_FINAL_Y_CAMINOS.md`)

Full per-boot hash/log/dump/result table: `INDICE.md` § "Imágenes y arranques
de 2026-11-25/26". Each row is a separate boot — do not reuse addresses,
clocks, or conclusions across rows.

## Key lessons carried forward

- **Instrumentation**: a crashdump reads RAM, not live registers; a RAM
  sensor written while "hot" needs `dc civac` or it reads stale/zero.
  Trampoline patch order: `ldr x16,[pc,#8]; br x16; literal64`. Verify TTBR0
  from the *same* dump, never reuse one from another boot.
- **Evidence discipline**: a loaded/started PE/driver or present ACPI
  GUID/callback is not proof it ran; an absent log record does not prove a
  path didn't execute. Never mix evidence across boots; correlate only via
  `cntvct` within one boot. The UEFI Log Buffer (`0xA7600000–0xA7700000`) can
  hold stale Android logs — not evidence without clock/id correlation.
- **GTDT flag trap**: `0x02` already means level/active-low; the
  `MULTICORE_ACPI_REVIEW.md` proposal to change it to `0x03` is **wrong** —
  do not apply (see `ESTADO_FINAL_Y_CAMINOS.md` §2).
- **Hardware**: USB-C port is USB 2.0 only (no USB3/DP Alt Mode); the
  attached hub/dock needs its own external power, or it never enumerates.
- **NOUFS**: UFS driver excluded from `DXE.inc`/`APRIORI.inc` so internal
  storage is never touched; firmware boots entirely from the external USB
  disk via `fastboot boot` (non-persistent).

## Pointers to the archive

- Chronology (authoritative): `docs/informes/INFORME_HANDOFF_ID24.md`.
- Current state / recipe / limits: `ESTADO_FINAL_Y_CAMINOS.md`.
- Milestone criteria H0–H11: `docs/PLAN_WINDOWS_23H2.md`.
- Per-file verdicts (source for most summaries above):
  `docs/historico/INVENTARIO_DOCUMENTACION.md`, `docs/_curation/C.md`.
- Replication guide (rebuilding from scratch): `docs/REPLICATION_GUIDE.md`.
