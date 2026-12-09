# Archive index

`2026-12-10-stale-doc-audit-snapshot.tar.xz` — pre-audit documentation snapshot; xz verified; SHA256 `f54c50f49de44d7b4371b2036b10d54f6eb5d5ea06990259739697dbcd2528e9`.

`2026-12-10-cleanup-manifest-round2-snapshot.tar.xz` — pre-round-2 documentation snapshot; xz verified; SHA256 `10e74258bbcac6fd39b7e516114e5ef13b27ad091524504c4203346d3e5717eb`.

`2026-12-10-cleanup-manifest-snapshot.tar.xz` — pre-manifest documentation snapshot; xz verified; SHA256 `10e74258bbcac6fd39b7e516114e5ef13b27ad091524504c4203346d3e5717eb`.

`REMOVED.md` — proposed removals and pending driver cleanup.

`2026-12-10-replication-guide-snapshot.tar.xz` — before Windows USB replication-guide update; xz verified; SHA256 `0f72e1e90f5005bde2639c2a928a9baf304db99ccbdac5e0975bd55ee42a98f2`.

`2026-12-09-docs-snapshot-public-prep.tar.xz` — before public-prep edits; xz verified; SHA256 `3cb49d05d4ff94369de3c652272b8ad362ee2f6a92e0b601009606eb8dfe7380`.

`2026-12-09-docs-snapshot-agent-entry.tar.xz` — before public agent entry rewrite; xz verified; SHA256 `4239a67ca986e3f3049663af44930ed7ad50608e2722a71cd93c715eee29b6e0`. Private snapshot; do not publish.

`2026-12-09-docs-snapshot-gpu-review.tar.xz` — before review corrections; xz verified; SHA256 `e17403598a7aadf15c5845b4a133e80ee30316fd58618182aa348a31dc207286`.

**2026-12-09 consolidation:** the 26 snapshot tarballs `2026-12-07-snapshot-pre-agents-slim` + `2026-12-08-docs-snapshot-*` (28 MB; each listed below by its old `<name>.tar.xz`, SHA-256s are of those old files) are now directories `docs-history/<name>/` in `docs/archive/docs-history-20261208.tar.xz` (sha256 `eba868d19dae652dab1e3b6e9431d08e9e2cdd8803df9bb7011e86afb6cb7743`, 1.25 MB, xz -9e; diff -r identical, 723 files). Extract one: `tar xJf docs/archive/docs-history-20261208.tar.xz docs-history/<name>/`.

`2026-12-09-docs-snapshot-offtopic.tar.xz` — before moving UI_LAG.md + Defender/WU/lag scripts to `collect/offtopic/`; xz verified; SHA256 `95005ea11510b506e917e027c86276ba52942f7c4d71a879d643415499a1a7cd`.

`2026-12-09-docs-snapshot-organize2.tar.xz` — pre-organize-2 snapshot; xz verified; SHA256 `63a0ff5286a015dab87a0ee7cbd202b6f424e546da01016a6772f9d58fb0a0e6`.

`2026-12-09-docs-snapshot-curation.tar.xz` — pre-curation snapshot; xz verified; SHA256 `2977be72961fa0e5a3ea2fb34d3eda0f0b13022c760c4e5f264d82e194759019`.

`2026-12-09-docs-snapshot-cleanup-applied.tar.xz` — pre-edit snapshot for cleanup/Defender/Wi-Fi results; xz verified; SHA256 `28f3b3896c46e35b012ef27526d88baef775e204a6258b5b5336215a11f33db2`.

`2026-12-08-docs-snapshot-win-cleanup.tar.xz` — pre-cleanup-plan snapshot; xz verified; SHA256 `6ccc8859054c31ad6116d3cd510f9d969795910283a6705247e000af34320f0b`.

`2026-12-08-docs-snapshot-bdf-audit.tar.xz` — pre-BDF audit edit, xz verified; SHA256 `7a60f1d1d6e8f302f62a6801011ff0ba5fd22d51dc028bd581a26411824c4c1f`.

`2026-12-08-docs-snapshot-wifi-consolidation.tar.xz` — pre-edit snapshot, xz verified; SHA256 `cfe71b4fca9bd59a2df0c88be78809bc24d03f0899a2521065ef1b2c9f7d1c23`.
`2026-12-08-wifi-bringup-originals.tar.xz` — three originals, xz verified; SHA256 `989f09783f7737034efec2ef5f543ab09ccc583ec5b0133ac427a4a79b1d0dc9`. Plain copies in `informes/`: `WIFI_QRTR_SERVICES.md` (QRTR/miniport RE), `WIFI_WPSS_PARENT.md` (parent/TrEE RE), `WIFI_WPSS_DEFERRED_START.md` (runtime loader design). Merged conclusions: `docs/informes/WIFI_BRINGUP_HISTORY.md`; originals in live directory pending deletion.
Classification: KEEP plan, SMP2P probe, Android sequence, MAC; MERGE three originals above. Boot-claim check: recipe log 42–146; stale G72–G73 proposals and ImagePath attribution superseded by later entries. `informes/WIFI_BRINGUP_IDENT_DISPOSITIONS.md` records 58 identifiers intentionally retained only as historical dispositions; `docs_ident_diff.py` with ledger and boot log: lost=0.

`2026-12-08-docs-snapshot-after-late-start.tar.xz` — before late-START analysis append; xz verified; SHA256 `e8e20c4d78b135b9adfb144afac0291b71561c45ebf81d54ff2303096c403bf8`.

`2026-12-08-docs-snapshot-wifi-g73-post.tar.xz` — pre-edit snapshot for G73-result STATUS/plan/INDEX/WPSS_PARENT curation; xz verified; SHA256 `62f5a7b9b18362875c83c5e159821367a3f85dfc43a2f382cc17a3d6db7921bb`.

`WIFI_WPSS_PARENT_G68-G70.md` (in `docs/archive/informes/`) — G67 signature/storage detail + G68–G70 parent-chain traces moved out of `docs/informes/WIFI_WPSS_PARENT.md` on 2026-12-08 (pointer kept in owner).

`2026-12-08-docs-snapshot-g73-fixes.tar.xz` — before G72-result/G73-fix docs; xz verified; SHA256 `d3d7919484c58eaa8f099c2843e8f69f364f6b97ca6bd4ab0edd8ae413fdced7`.

`2026-12-08-docs-snapshot-g72-runtime.tar.xz` — before G72 status/log edits; xz verified; SHA256 `c5bb2789cf58c19c3169b5571e0ecb21df6cb8cbbe7d998a86e7b0a7426bf4bf`.

**2026-12-07 consolidation:** all former `docs/archive/<name>.tar.xz` (64 files, 57 MB) are now directory `docs-history/<name>/` inside `docs/archive/docs-history-20261207.tar.xz` (sha256 `e2587b84d7d18333cdbacbb512120d93f72d5d733bd1244d820b53f742371c32`, 5.1 MB; member lists verified 64/64). Extract one: `tar xJf docs/archive/docs-history-20261207.tar.xz docs-history/<name>/`. Closed topic docs moved as plain md to `docs/archive/informes/` (+ `GOAL_HISTORY.md`).
Pre-edit snapshots (dir `<date>-docs-snapshot-<tag>`, listed as `<date>:<tag>`, 51): 2026-11-28:postcuration, 2026-11-28:pre-organize2, 2026-11-28:pre-organize3, 2026-11-28:pre-touch-driver-merge, 2026-11-28:touch-merge, 2026-11-29:adsp-followup, 2026-11-29:adsp-offline, 2026-11-29:adsp-research, 2026-11-29:adsp-round4, 2026-11-29:adsp-round5, 2026-11-29:adsp-round6, 2026-11-29:ft3683-diag-install, 2026-11-29:ft3683-release, 2026-11-29:ft3683-versioninfo, 2026-11-29:g56, 2026-11-29:g57-glink-correction, 2026-11-29:p7-verifier, 2026-11-29:pre-g59, 2026-11-29:pre-organize10, 2026-11-29:pre-organize4, 2026-11-29:pre-organize5, 2026-11-29:pre-organize6, 2026-11-29:pre-organize7, 2026-11-29:pre-organize8, 2026-11-29:pre-organize9, 2026-11-29:pre-vbus-ok, 2026-11-29:vbus-reopen, 2026-11-30:pre-audio, 2026-11-30:pre-audio-infs, 2026-11-30:pre-cleanup13, 2026-11-30:pre-gpu, 2026-11-30:pre-gpu-infs, 2026-11-30:pre-organize11, 2026-11-30:pre-organize12, 2026-11-30:pre-pdswap, 2026-11-30:pre-wifibt, 2026-11-30:pre-wifibt-infs, 2026-12-07:bt, 2026-12-07:bt-3mbaud, 2026-12-07:bt-throughput, 2026-12-07:bt7180-re, 2026-12-07:g61-results, 2026-12-07:g62-retry, 2026-12-07:g63-bt-function, 2026-12-07:g63-pan-clock, 2026-12-07:g63-wpp, 2026-12-07:organize8, 2026-12-07:pep024-results, 2026-12-07:pep025-wpp, 2026-12-07:pre-bt-identity, 2026-12-07:pre-slim.


- `2026-11-29-vbus-study-pre-consolidate.tar.xz`: original 21-KB VBUS study before evidence-led consolidation; preserves appended agent research.
- `2026-11-29-vbus-otg-pre-g55.tar.xz`: pre-G55 `VBUS_OTG.md` snapshot; xz verified.

Tarballs in this dir:
- `2026-11-28-docs-curation.tar.xz`: originals archived during 2026-11-28 curation (list below).
- `2026-11-28-topic-merge.tar.xz`: 32 reports merged into topic docs + `docs/_verify/` (fact-check findings, identifier dispositions).

- `2026-11-28-touch-power-merge.tar.xz`: 31 scratch reports (SMMU, IOVDD/SPMI, AVDD/RPMh/cmd-db, EBS callbacks, FocalTech SPI) merged into TOUCH_SPI_BUS, TOUCH_POWER, TOUCH_FT3683, PMIC_SPMI_BUTTONS, PEP_MINIPEP + `_merge3_dispositions.md`.
- `2026-11-28-touch-driver-merge.tar.xz`: 5 scratch reports merged 2026-11-28 into `TOUCH_FT3683.md` and `REPLICATION_GUIDE.md` (details below).
- `2026-11-29-driver-polish-merge.tar.xz`: `_ft_polish.md` (P1–P6 logs, reviews, installs, P4 incident), `_ft_polish_inventory.md`, `_search_touch_idle.md`, `_pon_reason.md`, `_merge4_dispositions.md` (identifier ledger) — merged into TOUCH_FT3683.md, INFORME_RECOLECCION_LOGS.md, drivers/ft3683touch/INSTALL.md.
- `2026-11-29-battery-qcpmic-merge.tar.xz`: 7 scratch reports (qcpmic patch review, vol+ searches, battery/ADSP/charger research, identifier ledger) merged into QCPMIC_PATCH.md, BATTERY_POWER.md and owner docs.
- `2026-11-29-adsp-vbus-merge.tar.xz`: 14 scratch reports (ADSP PIL/RAM-disk/ACPI/BattMngr tables/Android live facts, PM8350B Type-C/OTG map, VBUS hook, G53/G54 designs, merge #6 ledger) merged into VBUS_OTG.md, ADSP_LOAD_PLAN.md, ADSP_WINDOWS_RESEARCH.md.
- `2026-11-29-win-battery-merge.tar.xz`: WIN_BATTERY_STAGE1, G57_DPC_WATCHDOG, Windows battery plan/staging, qcipcc/qcglink RE, X13s GLINK ASL, PILDxe 0x6f04/cfg/web research, merge #7 ledger → merged into WIN_BATTERY.md and ADSP_LOAD_PLAN.md.
- `2026-11-29-adsp-memory.tar.xz`: `_adsp_memory.md` full Windows RAM ranges + carveout table → summarized in ADSP_LOAD_PLAN.md §7.

## Merged into topic docs (2026-11-28; originals in `2026-11-28-topic-merge.tar.xz`)
- → `TOUCH_FT3683.md`: FT3658TOUCH_REVIEW, FT3683TOUCH_PORT, G29_CRASH_FORENSICS, G29B_HANG_FORENSICS.
- → `TOUCH_SPI_BUS.md`: OWN_SPI_TOUCH_PATH, QCSPI8380_CONFIG, QCSPI8380_TARGET_CONNECT, QCSPI8380_UNSUCCESSFUL, SPI_NODE_COMPARE, TOUCH_CLOCKS_UEFI, TOUCH_NEXT_STEPS, TOUCH_SE_INDEX.
- → `PEP_MINIPEP.md`: MINIPEP_DESIGN, PEP_DONOR_DSDT, PEP_LISA_DEVICES, PEP_RAILS_MAP, PEP_VARIANTS_DIFF, QCFAKEPEP_REVIEW, QCPEP_BSRC_CALLBACK_RE, QCSMMU7280_RE, BSRC_PROVIDER_PROTOCOL.
- → `PMIC_SPMI_BUTTONS.md`: PM01_AVAILABILITY_RE, PM01_PIN_NUMBERING, PM6450_GPIO_BANK, PMIC_BUTTONS_PREP, QCSPMI8380_CONF, QCSPMI_V7_SEARCH, SPMI_UEFI_CONFIG.
- → `ANDROID_FACTS.md`: ANDROID_FULL_FACTS, ANDROID_LIVE_FACTS. → `PERIPHERALS_DRIVERS.md`: PERIPHERALS_FEASIBILITY, QCOM_DRIVER_PACK_CANDIDATES.
Merge verified with `tools/docs_ident_diff.py` (touch: 10 context-free literals dropped, dispositions recorded; PEP/PMIC: lost=0). Fact-check fixes applied (e.g. TCH0 needs SpiSerialBus V1, BSRC SPI1–SPI9+SP10–SP24, five KEP clock votes, vol+ deployed pin 0xC0, controller DT 50 MHz).

## Merged into `TOUCH_FT3683.md` / `REPLICATION_GUIDE.md` (2026-11-28; originals in `2026-11-28-touch-driver-merge.tar.xz`)
- `_irq_stall.md` — G42e IRQ-stall static review + `ramdump_ft109stall_ad98ac51` round 3: `StormWindowCount=51`, stage 30 missing, heartbeat alive → `WdfInterruptDisable` self-deadlock; earlier GPIO-wake/registry-write leads superseded. Driver section of `TOUCH_FT3683.md`.
- `_touch_coords.md` — coordinate decode: live wire values are display pixels; HID Y max `0x7FA9` = −22145 (signed) → taps at top; ×16 + FF/lift rejection analysis. Driver section.
- `_ft109.md` — 1.0.9.0/1.0.10.0/1.0.10.1 builds, live-swap attempts, BSOD/USB write-loss lessons, clean 1.0.10.1 swap. Driver section + `REPLICATION_GUIDE.md` §3.1 + recipe log.
- `_pnp_bsod.md` — `0xCA` PnP/BSOD teardown audit: double SPB delete, unbounded heartbeat wait, timer lifetime, deferred-disable TOCTOU. Driver section (cause INFERRED; bugcheck arguments never persisted).
- `_btpan.md` — Windows auto-connect shell-verb failures (`0x80070057`), PC-initiated BNEP dial + orphan-iface reattach fix. `REPLICATION_GUIDE.md` §5 + `AGENTS.md` Link line.

## Archived during curation (`2026-11-28-docs-curation.tar.xz`)
- `ESTADO_FINAL_Y_CAMINOS.md` — Current-state doc: Goal-reached banner, H0–H11 evidence table, the 5-step functional recipe, known limits (touch/PEP/battery absent, USB2-only port, 2GB reserved unexplained), ruled-out hypotheses list. Primary source for GOAL_HISTORY.md's recipe and lessons sections.
- `GARNET_WINDOWS_ARM64_RESEARCH.md` — Original 2026-11-21 master research doc (pre-NOALIAS era): USB host-mode verification, bootmgfw hang at RVA 0x22FFBC, audit TOP-3 (DMA alias, hash traceability, stack). Historical narrative now fully superseded by ESTADO_FINAL_Y_CAMINOS.md/INFORME_HANDOFF_ID24.md; kept as corrected-history record only.
- `INDICE.md` — Master hub: structure, hash table of every 2026-11-25/26 boot image with log/dump/result, publication record (5 GitHub forks pushed). Richest single source for per-boot hashes; fully consumed into GOAL_HISTORY.md and this manifest.
- `USB_HOST_GARNET.md` — Confirmed 2026-11-20 recipe for the UsbConfigDxe "forcedhost" patch (root cause: garnet ships USB Host Mode=disabled, UFP-only); hard hardware requirement documented: attached hub/dock must have its own external power source, bus-powered hubs never enumerate. This hardware constraint is still true and carried into GOAL_HISTORY.md.
- `docs/PLAN_WINDOWS_23H2.md` — User-approved H0–H11 milestone plan; all milestones DONE, Goal reached 2026-11-26 (H10/H11). Superseded as the live plan by phase-2 docs, but kept as the authoritative milestone/evidence table. Not edited (root-file restriction).
- `docs/capture-metadata/ramdump_txtring_20261124_004330` — Metadata (capture.log/note/started/finished, filter.txt, load.cmm, SHA256SUMS.txt) for a deleted dump that validated the TXTRING text-ring sensor during the BREAD/NOALIAS-precursor era; .note records which image (old vs 131d92c6 control-block layout) was actually booted.
- `docs/capture-metadata/ramdump_wlfixed_8e85132f_20261124_014759` — Metadata for a deleted dump validating winload-detection audit fixes (MZ guard, 3-line cache flush, WL range, 15-field reader) prior to NOALIAS; .note records wlst=0x1 (patch not yet applied at capture time).
- `docs/historico/ACPI_FIX_GARNET.md` — Fixed MADT GICD/GICR to garnet's real addresses (0x17200000/0x17260000), corrected GTDT, dropped bogus MSI frame/IORT. One of the 5 recipe ingredients.
- `docs/historico/ACPI_USB3_URS_VARIANT.md` — URS0/USB0 (pipa-style) ACPI variant; avoided the SoC abort but produced BSOD 0x7B; superseded by usb4 (_DSM)/usb5.
- `docs/historico/ACPI_USB_DSDT_VARIANT.md` — Predecessor standalone USB0 DSDT variant (usb2), ancestor of usb3/4/5 that eventually fixed enumeration.
- `docs/historico/AOP_ABORT_DECODE.md` — Decoded AOP MSGRAM7 ABORT→SIGNALS→RSC_NEED→WATCHDOG→WDOGBITE sequence present only in self-reset boots; diagnostic lead toward the 64-bit MMIO crash (root cause 4).
- `docs/historico/AUDIT_NOALIAS_IMAGE.md` — Static audit confirming NOALIAS image direction correct (fake HOB/alias removed cleanly, one residual alias in XhciPciEmulationDxe cave is now unreachable).
- `docs/historico/BOOT_USB_DRIVERS_CHECK.md` — Confirmed all 12 Windows USB/storage boot drivers present as loaded PEs in RAM; pointed at missing ACPI USB device (not missing drivers) as the real 0x7B cause.
- `docs/historico/DESIGN_USB_POWER_NO_PEP.md` — Feasibility design for USB power management without a Qualcomm PEP; informed later _DSM/_CCA approach rather than inventing AML power resources.
- `docs/historico/DUMP_KEPACPIUSB_BBC5E737.md` — Single-boot dump (KEP+ACPI+generic USB0): white/blue screen then forced crashdump; AOP watchdog plausible but not conclusively attributed.
- `docs/historico/DUMP_NOALIAS_EDCDBA18.md` — Key milestone dump: confirms winload executes, ExitBootServices reached (MapKey=2780), ntoskrnl.exe loaded — direct evidence for root cause 1 fix.
- `docs/historico/DUMP_USBFIX_07149D50.md` — RAM-below-4GiB global cap caused regression (memory starvation); reverted, not part of final recipe.
- `docs/historico/DWC3_PREINIT_EXPERIMENT.md` — SUSPHY PHY pre-init experiment: bits already clear, no effect; PHY suspend hypothesis ruled out.
- `docs/historico/EBS_USB_POWERDOWN.md` — Static triage of ExitBootServices callbacks in USB drivers (partial); informed the POSTEBS read-only probe design that later ruled out power-down.
- `docs/historico/HYP_TZ_FAULT_HUNT.md` — Searched HYP/TZ/SMMU fault records across dumps; found the AOP watchdog lead (see AOP_ABORT_DECODE.md) but no definitive fault attribution.
- `docs/historico/INFORME_ALIAS_CONTEXTO_FB2095.md` — Pre-NOALIAS era: analyzed MMU alias/context at an earlier crash (fb2095f0); tables compatible with alias retained, inconclusive on its own.
- `docs/historico/INFORME_AUDITORIA_ERRORES.md` — Skeptical audit that first flagged the 0x10000000↔0xF3C00000 DMA/MMU alias as top candidate — direct precursor to the NOALIAS fix (root cause 1).
- `docs/historico/INFORME_BLINITIALIZELIBRARY_0xC0000225.md` — Root cause 0: missing ACPI entirely caused bootmgr's BlInitializeLibrary failed 0xC0000225 before BCD parsing; resolved by enabling ACPI tables.
- `docs/historico/INFORME_BULKOUT_UFS_FB2095.md` — Pre-NOALIAS bulk OUT/UFS stack trace analysis of an older crash; inconclusive, dump since deleted.
- `docs/historico/INFORME_C1_BREADCRUMBS.md` — Closed C1/PROTOLOG/BLOCKLOG chronology (§§1–4z): the BREAD-era instrumentation that discovered TTBR0=0x102A4000 fake-region, origin of the NOALIAS hypothesis.
- `docs/historico/INFORME_DATOS_PLAN_GARNET.md` — Consolidated DTS/platform data (memory map, GIC, USB dwc3 node, reserved regions) used throughout later ACPI/USB fixes.
- `docs/historico/INFORME_EDK2_XHCIDXE_UPSTREAM.md` — Detailed EDK2 XhciDxe upstream vs Qualcomm binary contrast (register offsets, URB layout); reference material, superseded by the actual _DSM fn6 32-bit-access fix.
- `docs/historico/INFORME_FASE_A_CONTADOR_Y_HOOK.md` — Ruled out the counter/internal-Stall hang hypothesis for the pre-NOALIAS bootmgfw hang (Fase A closed, moved to Fase C/breadcrumbs).
- `docs/historico/INFORME_FUENTE_XHCIDXE_QC.md` — Could not locate Qualcomm XhciDxe source; established EDK2 upstream as the only comparable open reference.
- `docs/historico/INFORME_HANG_BOOTMGW_MMU.md` — Localized the pre-winload hang at bootmgfw RVA 0x22FFBC (MMU-switch routine); ruled out cache/BCD/hypervisor/IORT; resolved later by NOALIAS.
- `docs/historico/INFORME_PARCHE_USBCONFIG.md` — Designed safe instrumentation options for UsbConfigDxe InitHost status logging; informational, not the eventual fix.
- `docs/historico/INFORME_WINLD2_REVISION_OFFLINE.md` — Offline analysis of an intermediate WINLD2 boot: ID24 trampoline reached, winload PE identified in RAM; superseded by INFORME_HANDOFF_ID24.md.
- `docs/historico/INFORME_XHCI_BULKIN_FB2095.md` — Pre-NOALIAS xHCI bulk-IN DMA translation analysis; weakened (did not confirm) the untranslated-alias-causes-DMA-failure hypothesis.
- `docs/historico/INFORME_XHCI_DUMP.md` — Early xHCI dump analysis: pending bulk-IN USB transfer with TRB buffer at the fake address 0x10100000 — early signal of the alias problem (root cause 1).
- `docs/historico/INFORME_XHCI_INIT_LOCAL.md` — Corrected a register misidentification: XhciDxe+0x67cc offsets are ERDP, not USBCMD/USBSTS; redirected later probes to the right registers.
- `docs/historico/INVENTARIO_DOCUMENTACION.md` — Post-Goal (2026-11-26) documentation inventory with per-file verdicts and a condensed root-cause/recipe summary; primary source used to build GOAL_HISTORY.md.
- `docs/historico/KEP_REENABLE.md` — Documents re-enabling KernelErrataPatcherLib; confirmed winload 22631.2715 matches the "Legacy" codebase signature. One of the 5 recipe ingredients.
- `docs/historico/LOG_TRIM.md` — Documents DEBUG-level log trimming decisions; explains which DIAG lines remain visible on screen today.
- `docs/historico/PLAN_POST_WINLOAD.md` — Investigation plan that directly diagnosed the ACPI MADT/GTDT template mismatch and the KEP re-enable rationale — source of recipe steps 2 and groundwork for 3.
- `docs/historico/POSTEBS_USB_PROBE.md` — Read-only probes proved DWC3/xHCI clocks and host mode survive ExitBootServices, and that APSS watchdog MMIO is protected (SEA from EL1) — ruled out two hypotheses.
- `docs/historico/SMMU_USB_HALIOMMU.md` — Static SMMU/HALIOMMU call-site analysis, inconclusive; later resolved directly by a dedicated probe boot (SID 0x80 in SMMU bypass, SCTLR.M=0).
- `docs/historico/SURVEY_SMMU_IORT_USB.md` — Surveyed IORT/SMMU/DSDT patterns across other Qualcomm Windows ports; confirmed IORT is not required for garnet (works via SMMU bypass, not Windows-side translation).
- `docs/historico/USB0_HANG_FIX.md` — Proposed low-memory DMA cap experiment; implemented and became the reverted RAM<4GiB regression (DUMP_USBFIX_07149D50.md).
- `docs/historico/USBCONFIG_EBS_PATCH.md` — EBS-nop patch to UsbConfigDxe tested in isolation; no effect on the SoC-crash symptom — ruled out as the cause, patch left carried but non-causal.
- `docs/historico/USB_BOOT_PRECEDENTS.md` — Researched other devices' USB-boot precedents (woa-pipa inbox usbxhci success, Moto Edge WinPE guide); informed confidence in the inbox-driver approach and the unused plan-B (DISM driver injection).
- `docs/historico/VERIFY_NOALIAS_TTBR0.md` — Static verification that TTBR0_EL1=0x102A4000 (inside the fake unbacked region) is a plausible crash root cause — directly motivated the NOALIAS fix (root cause 1).
- `docs/informes/ACPI_TOPOLOGY_FIX.md` — Verified byte-level MADT/PPTT patch (APIC efficiency class, PPTT cluster topology) for garnet's 8-core topology; result already summarized as "4+4 cores (APIC EfficiencyClass)" in STATUS.md Working section.
- `docs/informes/ACPI_USB4_DSM32.md` — `_DSM` fn6=1 (32-bit register access) ACPI patch that fixed the USB xHCI 64-bit-MMIO abort; already incorporated into the working recipe and explicitly called out as archived elsewhere (GOAL_HISTORY.md).
- `docs/informes/BSRC_CONSUMERS_RE.md` — Byte-scan ruling out qcppx7280/qcspi7180 as BSRC-GUID consumers; one GUID mislabel later corrected in MINIPEP_DESIGN.md §1, which is now the canonical reference.
- `docs/informes/CLEAN_IMAGE.md` — Diagnostics-stripped image build (not booted); image explicitly labeled "historical" in STATUS.md's image table (superseded by g8b minimal recipe).
- `docs/informes/CPPC_DVFS_STUDY.md` — Feasibility study + compiled-but-unbooted draft for CPPC (`_CPC`) direct-MMIO frequency control on the little cluster; not pursued, no boot evidence.
- `docs/informes/CPU_FREQ_FEASIBILITY.md` — Static study of EPSS/LMh frequency control feasibility (same topic as CPPC_DVFS_STUDY.md); concluded feasible-but-unsafe-as-permanent-max, not applied.
- `docs/informes/CPU_IDLE_LPI_STUDY.md` — Feasibility study + compiled-but-unbooted `_LPI`/C3 draft; the actual `_LPI` experiment was tried later and withdrawn after causing idle watchdog hangs (G13/G14, also archived).
- `docs/informes/CPU_VECTORS_REGION.md` — Static investigation of the `CPU Vectors` memory region; concluded "keep stock uefiplat.cfg entry, keep upstream MemoryMapLib removal" — decision already reflected in the shipped recipe.
- `docs/informes/DISPLAY_STUDY.md` — Brightness/rotation/DPI study for the already-working display (fixed brightness in current recipe); optional refinement, not blocking.
- `docs/informes/G13_CRASH_FORENSICS.md` — G13 (`_LPI`/C3 idle) crashdump forensics: watchdog-labeled MSGRAM record, retained idle-state 1 on little cluster; conclusion ("`_LPI` C3 withdrawn") already folded into STATUS.md Working section.
- `docs/informes/G13_G14_WDOG_COMPARISON.md` — Cross-boot comparison (G13 all-WFI+C3 vs G14 CPU0-only-WFI) of the idle-watchdog crash signature; led directly to withdrawing `_LPI` from the recipe (now in STATUS.md).
- `docs/informes/G17B_WHEA_RESULT.md` — WHEA 0x124 forced-dump forensics on an SPMI-era image (`qcspmi8380`); all-zero retained bugcheck data, SPMI since stabilized per STATUS.md.
- `docs/informes/G17C_HANG_ANALYSIS.md` — Hang analysis showing the dump was WinRE/22621 (one CPU), not the normal 23H2 OS; methodological finding, superseded boot era.
- `docs/informes/G23_WDOG_FORENSICS.md` — qcspi7180 reference-driver bugcheck (`MmUnmapIoSpace`, STATUS_ILLEGAL_INSTRUCTION) during early SPI/GPI bring-up; superseded by the current qcspi8380+minipep+GPI approach that now works.
- `docs/informes/GARNET_REPOS_AND_TOUCH.md` — Public-repo survey ranking touch implementation options; option (c) "build a narrow KMDF driver" was chosen and is now built (FT3683TOUCH_PORT.md), decision closed.
- `docs/informes/GARNET_USB_PORT_SPEC.md` — Established the phone's USB-C port is USB 2.0 only, no DP Alt Mode; USB already works end-to-end in the current recipe, fact is closed/incorporated.
- `docs/informes/GPIO_BUTTONS_PREP.md` — Pre-bring-up risk assessment for qcgpio7280/PMIC-GPIO buttons; power and vol− buttons now work and vol+ is parked per STATUS.md, superseding this prep.
- `docs/informes/INFORME_HANDOFF_ID24.md` — Authoritative §1-34 chronology of the ID24→blr→winload→kernel→desktop debugging that reached the Goal (§34); closed, superseded as "current state" source by STATUS.md/GOAL_HISTORY.md but kept as the historical record.
- `docs/informes/INFORME_USB_SOLO_LECTURA_20261125.md` — Read-only forensic inspection of the Windows USB disk (GPT, hashes, BCD, registry, MFT↔BLOCKLOG correlation) during USB bring-up; USB now works, inspection closed.
- `docs/informes/KODIAK_LEADS.md` — Online verification of QCM6490/Kodiak community driver leads; found no usable qcspi/touch driver or garnet-applicable ACPI, only newer reference-driver CAB versions.
- `docs/informes/MEMORY_MAP_AUDIT.md` — Full DDR memory-map audit with ranked RAM-reclaim recommendations (MTE/Kernel/OEM VM regions); analysis complete, recommendations not yet applied, not blocking current peripheral work.
- `docs/informes/MULTICORE_ACPI_REVIEW.md` — ACPI-vs-DTS multicore review (MADT/GTDT/PPTT); its one actionable fix (GICC efficiency class) is implemented in ACPI_TOPOLOGY_FIX.md, and it contains an important corrected-in-place warning not to apply the wrong GTDT `0x02→0x03` change.
- `docs/informes/PDF_LEADS_VERIFIED.md` — Verified several PDF-sourced community leads (edk2-msm-munch, qrd7325-pep gist, linux-surface spiextrom8380 issue); informed minipep/BSRC design, now superseded as minipep already works.
- `docs/informes/PDF_NOVEDADES.md` — Triage of a user-collected PDF of search-summary leads (mostly UNVERIFIED-CLAIM tags); informed PDF_LEADS_VERIFIED.md follow-up, no further action needed now that minipep/touch path is past that stage.
- `docs/informes/PEP_PRIOR_ART_WEB.md` — Public web research on PEP GUIDs/BSRC/qcpep; superseded by local RE (QCPEP_BSRC_CALLBACK_RE.md) giving definitive answers instead of web speculation.
- `docs/informes/QCPEP7280_RE.md` — Established 55BE GUID literal + SoC-global-plugin warning; superseded by QCPEP_BSRC_CALLBACK_RE.md's definitive registration RE.
- `docs/informes/QCPEP_ONLINE.md` — Search narrowing GUID-publisher candidate to qcpep.wd7280 (qppx ruled out); superseded by definitive RE in QCPEP_BSRC_CALLBACK_RE.md.
- `docs/informes/QCPEP_OPTIONS.md` — Inventory of which local binaries contain the 55BE GUID bytes (consumer vs producer undetermined); superseded by definitive RE answer.
- `docs/informes/QCSPI_DRIVER_CHOICE.md` — Recommended keeping qcspi7180/SPI9 naming over 8280/8380; naming (SPI9) wrong and recommendation overridden by the later successful move to qcspi8380/SP12.
- `docs/informes/QCSPI_PREP.md` — Recommended a UEFI clock-probe next step (G21); that step was executed and superseded by TOUCH_CLOCKS_UEFI.md/TOUCH_SE_INDEX.md.
- `docs/informes/QCSPMI_RE.md` — Proved qcspmi7280 (v5) is structurally incompatible with garnet's v7 SPMI layout — ruled out that driver, superseded by the move to qcspmi8380 (now working).
- `docs/informes/RESEARCH_SURVEY_20261127.md` — Broad public-web survey (no SM7435 driver pack found); general background, superseded by specific local RE findings in later reports.
- `docs/informes/UEFI_VBUS_STUDY.md` — restored to live **2026-11-29** for static, research-only VBUS-from-phone feasibility (unpowered hub target); prior paused study remains in `2026-11-28-docs-curation.tar.xz`.
- `docs/informes/USB3_SS_STUDY.md` — USB SuperSpeed root-cause study (DP-alt-mode lane contention); closed/historical, USB boot already works, not current peripheral focus.
- `docs/informes/WIN_KERNEL_FORENSICS_EBSUSB.md` — Large (624-line) USB-boot kernel forensics (usbxhci/_DSM fn6, BSOD 0x7B); closed/historical — established the now-"PROVEN" USB fix cited by chronology; file itself preserves conclusions for deleted dumps, left untouched.
- `docs/informes/efi_evidence` — Raw stock EFI memory-map + decompiled ACPI tables from old dumps; established real IORT SMMU base (0x15000000/0x100000) and stock 8-CPU-only DSDT, cited by historico inventories.
- `docs/informes/usb_evidence_20261125` — Raw USB-drive forensic evidence (BCD, registry driver DB, MFT, hashes) from the 2026-11-25 read-only USB investigation; closed/historical.
- `2026-11-29-glink-race-re.tar.xz`: `_glink_race_re.md` qcipcc/qcrpen/qcGLINK name-creation/open-path RE (all VAs) → summarized in WIN_BATTERY.md open items.
- `2026-11-30-docs-snapshot-pre-audio-infs.tar.xz`: pre-edit snapshot before the audio-INF static cross-check/consolidation (`docs/*.md`, `docs/informes`, `AGENTS.md`, `INDEX.md`); xz verified.

- `2026-12-07-organize8-merged.tar.xz` (4 files): BT_UEFI_DESIGN.md → BT_HW_FACTS.md "UEFI power-on design (realized G60a–G65)"; BT_WIN_PKG_WCN399X.md → BT_WIN_DESIGN.md "Package search/provenance"; ESP32C3_TUNNEL_RESEARCH.md → ESP32C3_SSH_TUNNEL.md "Research background"; BATTERY_DISPLAY_DESIGN.md (superseded stub) → WIN_BATTERY.md. Ident diff lost=0.
# 2026-12-08 QRTR research snapshot
`2026-12-08-docs-snapshot-qrtr.tar.xz` sha256 `06422c902b2aa78bf25daa9fbff6e706d0be6baffbe4d6d1815004b461427071` (xz verified).
`2026-12-08-docs-snapshot-qrtr-re.tar.xz` sha256 `af9eb34e401ca9f42456168565610630c7367cb822fa4056b54b6eaabfaeb5fb` (xz verified).
`2026-12-08-docs-snapshot-wlfw-trace.tar.xz` sha256 `cf64f1121b97fcdf793f000158c3a4d91b7b1999f1cef543fc6c85a188e79190` (xz verified).
`2026-12-08-docs-snapshot-parent-trace.tar.xz` sha256 `67929aa3d1320331e7b97fce462f1b5b061434a407c37773d380b4568d4abee2` (xz verified).
`2026-12-08-docs-snapshot-parent-storage.tar.xz` sha256 `30991e61d7f7804a95f679da0752200ac45f737bac827280270a5dc5c1b05e22` (xz verified).
`2026-12-08-docs-snapshot-parent-g67-disks.tar.xz` sha256 `c3b7f22b845c26d84a1dacbaacb97d60ee9bf844adc258656a2d671e6730e7f4` (xz verified).
`2026-12-08-docs-snapshot-g68-staging.tar.xz` sha256 `e75380454809e48166e9b546ad1fd68d1277334e2d95c6594882b152f071e447` (xz verified).
`2026-12-08-docs-snapshot-g68-addfail.tar.xz` sha256 `fd6742c60add982273bcb26bee7e10cf978d4d89d13b377ad951b6745f754c8d` (xz verified).
`2026-12-08-docs-snapshot-g68-add-gate.tar.xz` sha256 `1ece77a7376c427809846e602d85e7aa1dbbb15d4714f990e7dea8882f049242` (xz verified).
`2026-12-08-docs-snapshot-g67-status.tar.xz` sha256 `4b1a7b9c296150038be5acd06e236f15f3db56adf853e94f837c8bd3ae969206` (xz verified); pre-edit snapshot for STATUS/plan/MUTEX_PATCH G67 update.

# 2026-12-08 WPSS deferred-start review snapshot
`2026-12-08-docs-snapshot-wpss-defer-sol.tar.xz` — pre-review docs/rules/recipe logs/install notes; xz verified. SHA256 `98125ad134c52efc459ff342d8daf68ea4e2ff513b943b6d672feeee3392b647`.


# 2026-12-08 QcTrEE route G discard
`2026-12-08-docs-snapshot-qctree-discard.tar.xz` sha256 `0c130bc85eb8b2320734d39b78a726daef7be1e7ef4df2a0fc1cfc84bb4df3d7` (xz verified); pre-edit snapshot for route G discard record (plan/INDEX/recipe).


# 2026-12-08 Wi-Fi G78 milestone (docs curation)
`2026-12-08-docs-snapshot-wifi-g78.tar.xz` sha256 `f25a4715429d356f143dd540b502810e9d36de71d97531d26b259f22bbba2185` (xz verified, 35 entries; pre-edit docs, agent entry, and driver install guides). Pre-rewrite Wi-Fi plan copy: `informes/WIFI_WCN399X_PLAN.pre-g78-20261208.md` (G68–G73 narrative).

# 2026-12-08 STATUS trim + WPSS_PARENT G71–G77 archive
`2026-12-08-docs-snapshot-status-wpss-trim.tar.xz` sha256 `0a8590041b576db47f617fa557184a0d435ba5a2445c9be0a0beb97f577aa0cd` (xz verified, 35 entries); pre-edit snapshot before trimming `docs/STATUS.md` and moving WIFI_WPSS_PARENT G71–G77 sections to the archive.
`WIFI_WPSS_PARENT_G71-G77.md` (in `docs/archive/informes/`) — G71 plan A staging, G71 boot1 PIL_TZ gate, Test E prep/RE + bounded list trace, moved out of `docs/informes/WIFI_WPSS_PARENT.md` on 2026-12-08 (owner keeps verdict, `.4408` parent config, donor config, B hashes, current state, PIL_TZ RE anchor, TrEE audit; pointer in owner). Ident diff lost=0.
Stale identifier dropped from STATUS: snapshot tag `4692d633…` (BT-edit) was already absent from this INDEX after the 2026-12-07 consolidation; no live pointer remains.

`2026-12-08-docs-snapshot-garnet-g79-findings.tar.xz` — pre-edit snapshot (docs, agent entry, and driver readme/install guides) before G79 status curation and archive moves; xz verified, 41 entries; SHA256 `b999a947920b8d4b6d4105fe31a1cefa8a45d62ea6a039420631151bff715009`.
`informes/WIFI_QCTREE_AUDIT_SAFETY.md` — QcTrEE/SCM Android-safety audit (NO-GO); route G discarded by user 2026-12-08. Copy SHA256 `bea55b5c70625be8c1a9d257df8cd4a498e3e5ccc9c67fcea21e367268e59a69`. Original in docs/informes pending user deletion.
`informes/WIFI_QCTREE_AUDIT_REQS.md` — QcTrEE→WCN3990 requirements audit (NO-GO); route G discarded. Copy SHA256 `16b0c179bf65b3e34f79e09f871de386acf22b8652df75d4d85c72999cbe4b59`. Original pending deletion.
`informes/WIFI_WPSS_PROVIDERS.md` — TFTP and PIL_TZ provider RE for blocked Plan A (parent chain); route discarded (deferred/UEFI PIL path). Copy SHA256 `d7bfbe347e91d9b8df4d50db2da189825b4e36853489e4d50955c86f93a1eb7f`. Original pending deletion.
# Snapshot 2026-12-08 mac-bdf-static
`2026-12-08-docs-snapshot-mac-bdf-static.tar.xz` SHA-256 `480612186771ef51b5f4e28dfc2b3d1671c34a2393519b9e053733b641c924f3` (xz tested).

# 2026-12-08 G78 deferred-START + shim discard
`2026-12-08-docs-snapshot-g78-shim-discard.tar.xz` SHA-256 `2f6f14965973eec4d55d227133c4e297b7000be6bfafd8c0505cc63007817cb9` (xz verified, 34 entries); pre-edit snapshot (docs/ minus archive, AGENTS.md, INDEX.md, patches README, drivers INSTALL.md) before discarding the G78 deferred-START route and shim START v2.
`informes/WIFI_SHIM_START.md` (in `docs/archive/informes/`) — reduced to a short discarded-route note (cause leads, v2 design, G78 procedure) on 2026-12-08; full original in the snapshot above.
# 2026-12-08 MAC RE documentation snapshot
- `2026-12-08-docs-snapshot-mac-re.tar.xz`: SHA-256 `3d17364eb145dc7e1f364566caeab7718f44165dcbf22668a6adee09cf3e931b`.

# 2026-12-09 G80 clean recipe image
`2026-12-09-docs-snapshot-g80.tar.xz` SHA256 `a255e72c286e9c0dd07d7a853af37a055cc53a086b0905ba2f2c54fd5dbc77b0` (xz verified) — pre-edit snapshot of STATUS, INDEX, REPLICATION_GUIDE, WIFI_WCN399X_PLAN, AGENTS before G80 promotion and G79 deletion.

# 2026-12-09 GPU static study
`2026-12-09-docs-snapshot-gpu-study.tar.xz` SHA-256 `213a3a55030a7d5a3c6a46931994f4a540fc9cd5e724f6d3cbf55dbcad2e87e9` (xz verified) — before GPU owner/STATUS update.

# 2026-12-10 Wi-Fi startup/stability confirmed
`2026-12-10-wifi-startup-stability-confirmed.tar.xz` SHA-256 `ccce6224bf4c18932c61bec1745c6b7b8c698245f31974805da671519ee78538` (xz tested, 2 entries) — pre-edit snapshot of WIFI_WCN399X_PLAN, WIFI_BRINGUP_HISTORY before closing the startup-time watch item and long-run stability.
