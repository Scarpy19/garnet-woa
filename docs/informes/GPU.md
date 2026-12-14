# GPU — owner (static study, 2026-12-09)
Review corrections 2026-12-09: build scope, power, display and G81 status.

Status: static only; no Windows GPU driver installed, built, or tested. Current display remains UEFI SimpleFbDxe / Microsoft Basic Display; no acceleration. Evidence and full RE live under `collect/2026-12-09-gpu-*` and `downloads/gpu_*_20261209`; pointers below.

## 1. Android baseline (OBSERVED)

- Cold boot collection: `collect/2026-12-09-gpu-android/SUMMARY.md`. Adreno710v1; Vulkan deviceID **0x07010000**, vendor 0x5143. 940 MHz max, 9 levels; KGSL active. This resolves software chip-ID question; not qcdx acceptance.
- Firmware: `a710_sqe.fw`, `gmu_gen70000.bin`, `a710_zap.*`; hashes and load behavior in summary.
- GPU MMIO/IRQ/DTS, GMU and SMMU SIDs: `collect/2026-11-30-gpu-dts-facts.md`, `collect/2026-12-09-gpu-android/09_dt_gpu_nodes.txt`. Android is read-only evidence.

## 2. Windows packages (OBSERVED)

Older CAB inventory: qcdx7280/8280 are gen6; 8380 is gen7, no proven Garnet/A710 INF match. New OEM catalog adds:
- qcdx8380 **31.0.178.0** cataloged only; RE below analyzed CRD 200.0.57.0 / 31.0.133.1, not 178.0.
- qcdx8480 **32.0.181.0**, `DEV_0F36` and `DEV_0FF5`; not evidence of A710 support.
Package IDs, hashes, INF and source provenance: `downloads/gpu_oem_20261209/CATALOG.md`. Neither update alone establishes Garnet compatibility.

## 3. qcdx8380 RE — corrected findings

Static RE (`collect/2026-12-09-gpu-static/KMD8380_RE.md`):
- `0x07030000` hits are Thumb/GMU embedded-code literal pools, **not** established host chip-acceptance records. RVA `0x2fa1b2` is an unaligned overlap/table misread, not a proven hardcoded GPU resource table.
- SoC identity is obtained via the DSDT SOSI pointer; `HardwareInformation.ChipType` is output, not the input gate.
- GPU0 alone is insufficient: KMD requires a named GPU0 node in IORT or AddDevice fails.
- CRD base+extension define 7+7 PoFx components; count is data-driven, but required IDs, perf states and callbacks matter.
- SQE/GMU firmware is embedded in the KMD `.sys`; `CpUcodeFile`/`GmuFwFile` permit overrides. This does not establish ZAP/PIL/TZ compatibility.
- **R1 verdict: NOT PLAUSIBLE** as a small binary-only acceptance patch (stronger than prior “patchable in theory”). Requires coherent ACPI/CRS+RESI+IORT, SoC identity, PoFx, firmware/security path, and A710 feature compatibility.

## 4. ACPI / platform requirements

No Garnet GPU node currently. GPU0 must describe resources/dependencies and classify GPU/display resources correctly; KMD requires IORT GPU0 association. Donor comparison and field inventory: `ACPI_SURVEY.md`, `ACPI_GPU0_TABLE.md`; power sequence: `GPU_POWERUP_SEQ.md`. Do not copy donor addresses/components blindly.

## 5. Power boundary (user decision, 2026-12-09)

Future GPU driver **may program GPU-local RSCC 0x3d50000 and PDC 0x0b270000**, analogous to KGSL. **APPS RPMh TCS remains forbidden.** This does not authorize APPS/shared RPMh writes or prove a safe complete power backend. Backend alternatives and ownership risks: `POWER_BACKEND_OPTIONS.md`.

Recommended staged backend: pre-EBS stock Clock/VCS/NPA/ICB bootstrap at or above existing shared floors; Windows owns GPU-local blocks and GMU HFI votes runtime GX/BW; no APPS-DRV GX vote. Fixed CX/MX floor limits sleep until a real PEP.

## 6. Panel / display

- Android active panel is **N16_36** (`mi,panel-id=0x4e313600360d00`), 1220×2712; supported 60/90/120 Hz. Android facts: `PANEL_FACTS.md`, collection summary.
- UEFI uses **SimpleFbDxe**; no panel XML is included in current FV. Older GPU table’s N16_42 reference is a different panel/node and is superseded.
- Retain GOP handoff unless a route proves safe; Android mode data is not a Windows cold-init recipe.
- INFERRED normal brightness 8–2047; 2048–4095 likely HBM, excluded pending proof.

## 7. Firmware/security and research

Android A710 ZAP and qcdx secure firmware are not interchangeable by filename/size. PIL/TZ route evidence and gaps: `ZAP_PIL_ROUTE.md`. Public research verification, including Mesa FD710 status: `downloads/gpu_research_20261209/{FINDINGS,VERIFY}.md`.
ZAP signatures differ between 11-27 and 12-09 captures; cause UNKNOWN. Recheck current files before PIL. GMU/SQE blob formats, HFI, load path, R4 must-provide list: `GPU_FIRMWARE.md`.

## 8. Active routes (ranked)

| Route | Status |
|---|---|
| **R4 — acceleration** | Use `SharkyWoA/Adreno740-KMD` (AGPL) as reference for a new A710 gen1 KMD, not a direct port. Audit hardware, display, firmware/security, SMMU and power. `SHARKY_A740_KMD.md`, `POWER_BACKEND_OPTIONS.md`. |
| **R2 — display only** | Active fallback: own KMDOD display-only driver; preserve GOP scanout, no 3D/GMU. Skeleton/requirements in `R2_DISPLAY_ONLY.md`; not a cold panel-init proof. |
| R1 — qcdx8380 adaptation | Parked; see §3. |

GOP Basic Display remains current fallback, not an implementation route.

## 9. Chip ID (RESOLVED)

**OBSERVED:** cold-boot Android Vulkan reports deviceID `0x07010000` (2026-12-09 collection). This is KGSL/Vulkan software identity; not the qcdx hardware-ID register value or evidence qcdx accepts A710. `A710_VS_A730.md`; collection `SUMMARY.md`.

## 10. DIAG boundary

G85 (`a1e81f74…`, `sources/g85-clean`, `*.g85.*` in `patches/recipe-20261126/`) supersedes G81 as GPU DIAG image: clean G82 (Qualcomm stock-binary XhciDxe `708007cf…`; Mu XhciDxe only from G89) + G81 DIAG, 5 clock-window identity MMIO mappings dropped (ClockDxe/HWIO `AddMemorySpace` ACCESS_DENIED = G81/G83 early-DXE failure cause, INFERRED static), `GdMapped` AT guard added. **G85 OBSERVED (2026-12-11):** ONLY `GD:ARMED EBS_TAIL` + `GD:GATE EBS_TAIL SKIP HANDOFF` (`DxeMain.g85.c:805,828`); no `GD:DISABLED/INIT/BEGIN DXE_END/DELTA/END`; Windows booted OK. INFERRED chain: `GdInit` (KEP constructor in BdsDxe, `KernelErrataPatcherLib.c:1049`) `AllocatePages(AllocateAddress,EfiReservedMemoryType)` @0xC1000000 (`GpuDiagG81.inc:443`) fails — new `Reserv` entry is already-Reserved, `CoreConvertPages` requires Conventional (`Page.c:730-738`) — early return (:445) before `InstallConfigurationTable` (:459)/EndOfDxe `CreateEventEx` (:461) ⇒ Phase1 (`GdEndDxe` :429) never registered/ran (did-not-run, not just invisible; `GD:DISABLED` early-screen invisibility UNKNOWN), no handoff GUID ⇒ `GdCoreCache` FALSE, `GdMapped` never reached. Code IS in built BdsDxe/DxeCore (strings verified); `PcdDebugPrintErrorLevel 0x80000002` includes WARN (ARMED/GATE visible). Reaching EBS ⇒ ClockDxe passed (fix works). Strict allowlist/exclusions, EBS ordering, and screen markers: `DIAG_GPU_READONLY_DESIGN.md`. GPU-local RSCC/PDC permission above is for a future driver, not expanded DIAG probing. Unclocked MMIO may trigger WHEA.

**G90 OBSERVED (2026-12-11, `857adcf2…`, boots A/B; values/nonces in per-boot log):** DXE_END and EBS_TAIL identical: only GCC (8) + GPU_IF (3) read; CX/GX/DISP_IF/DISP/INT2/MDSS/DSI gated-skip; `DELTA n=0` (EBS). Meaning (bits: `clk-branch.c:47,65-66` CLK_OFF=bit31; `gdsc-regulator.c:32-38,140-144,195` PWR_ON=bit31, SW_COLLAPSE=bit0; `gcc-parrot.c:2985-2987` bit0=enable; gate rule `GpuDiagG81.inc:211-212`): GPU_CFG_AHB/DISP_AHB `0x00000009` = branch ON (bit0=1, bit31=0; bit3 UNKNOWN); DISP_XO `0x80000000` = OFF (bit31=1, bit0=0) ⇒ DISP_IF gate fails, DISP/MDSS/DSI never probed; CX/GX GDSCR `0x0022F001` = SW_COLLAPSE=1 + PWR_ON=0 (collapsed/off; bits12-15 CLK_DIS_WAIT=0xF); CX HW_STATUS `0x00005FF4` bit31=0 (hw_ctrl mirror, `diwali-gdsc.dtsi:313-322`) ⇒ CX not ENABLED, CX+GX gates fail. `reads=41` = 11 unique loop reads + 30 gate double-sample re-reads (per-gate `n=` excludes gate reads); `gate_skips=82` = all gated-loop regs. INFERRED: GPU control island alive, CX/GX powered down, display clocks not (re)enabled by UEFI — SimpleFb scanout inherited, not MDSS-live proof. `DELTA n=0` covers only the 11 readable regs; gated state DXE_END→EBS UNKNOWN. **G91 OBSERVED (2026-12-11, `813f6a51…`):** EBS-tail block exactly as template, values identical G90, no `GD:CHG` (nonce/crc in per-boot log) ⇒ G90 state reproducible across boots. `ms=0` real, not order bug: `H[21]` set post-capture/pre-print (`GpuDiagG81.inc:287`, print `:316`; `GdMs:148-149` truncates to ms) — G90's 274 included in-capture DEBUG line delays (10 ms/line, `SiliciumPkg.dsc.inc:97`), G91 excludes them; telemetry only, harmless. Read-only DIAG limit reached: UEFI hands off with CX/GX GDSC-collapsed, DISP_XO off, GPU_CFG/DISP_AHB on; further GPU info needs powering CX/GX, outside read-only scope. DIAG line closed unless new question; next §12 power-backend design. Windows outcome on G91 boot UNKNOWN (not restated). **G92 OBSERVED (2026-12-11, `b2bce6e9…`):** Windows desktop; DXE_END Clock queries `PD cx=OK gx=OK npa=SKIP; CK cgm en=1 on=0, ahb en=1 on=1, gx3d en=0 on=0` (rest of block elided, UNKNOWN). `en=1/on=0` = driver-enabled but not toggling (`EFIClock.h:277-281,300-301`), INFERRED because CX GDSC collapsed/parent off. No UEFI named enabler for `gpu_cc_cx_gmu_clk` found (FV name strings = ClockDxe plan + DIAG only; source `EnableClock` callers = touch/UART, `KernelErrataPatcherLib.c:512,728`) ⇒ vote likely plan/bootloader default (INFERRED). `ahb 1/1` matches CBCR ON; `gx3d 0/0` matches GX off. Implication: enabling CX GDSC may make cx_gmu toggle with existing vote, no new vote needed (test = Stage-1). **G93 OBSERVED (2026-12-11, `ee27d454…`):** Windows desktop; early `GD:CXEN try/done` low-confidence (do not rely on early lines). `CXEN st=0 gdscr=f822f000 hw=80001fe0 cgm_on=1`; `CXDIS st=0 gdscr=5022f001 cgm_on=0`. Decode (`gdsc.c:20-26,37-43`; `gdsc-regulator.c:32-38,126-144`): enable cleared SW_COLLAPSE bit0, set PWR_ON bit31 ⇒ CX powered, GMU clock toggles on existing vote; EN_REST/EN_FEW wait fields (bits16-23=`0x22`) and CLK_DIS_WAIT bits12-15=`0xF` unchanged from baseline; bits27-30=`1111` set by enable (names UNKNOWN in cited sources). HW_STATUS bit31=1 (hw_ctrl PWR_ON poll path), other bits UNKNOWN. Post-disable: PWR_ON=0 + SW_COLLAPSE=1 restored + `cgm_on=0` ⇒ CX collapsed in control terms; bits28+30 remain (vs baseline none) — read was immediate (no poll in DIAG; CX node `no-status-check-on-disable`, `diwali-gdsc.dtsi:324`), so sticky-status vs power-down-in-progress UNKNOWN. Windows desktop ⇒ no immediate harm OBSERVED. Result: EFI Clock protocol CX GDSC enable works end-to-end. **G94 OBSERVED (2026-12-11, `41eecfad…`):** Windows desktop; poll `g0=5022f001 → g1=0022f001, us=93 it=8 to=0, hw=00005ff4 cgm=0` ⇒ bits28/30 transient power-down-in-progress (~93 µs), disable restores exact baseline ⇒ rollback validated. **G95 OBSERVED (2026-12-11, `cdfa6b9f…`):** Windows desktop; `GD:CXHOLD st=00000000 gdscr=f822f000 hw=80001fe0 cgm=1` (CX on at handoff). Windows read-only probe (`drivers/garnet-gpuccprobe`, run once, service removed, `collect/2026-12-11-gpucc-probe/`): `GPUCC: gdscr=f822f000 hw=80001fe0`, WHEA/SysErr 0 before+after ⇒ INFERRED CX GDSC powered through EBS into Windows (~2 min uptime); no WHEA cost OBSERVED. **cmd-db OBSERVED (2026-12-11, `collect/2026-12-11-cmddb/`, sha256 `34f71f01…`):** lives SMEM `0x80860000`+0x20000 (Android node `80860000.aop_cmd_db_region`); v1, magic `db30030c`. ARC (slv3): `cx.lvl@0x00030000`, `mx.lvl@0x00030010`, `ebi.lvl@0x00030020`, `gfx.lvl@0x00030050`, 32 B aux/level-table each (no `mxc.lvl` entry). BCM (slv5): `MC0@0x50000`, `SH0@0x50004`, `CN0@0x50030`, `ACV@0x5004c`. Meaning: PERF/BW votes now have concrete RPMh addresses+aux tables (full parse in collect dir); aux encoding → RPMh ARC/BCM command format still to decode before any vote. **G99 OBSERVED (2026-12-14, `d7bf91b8…` = G98 USB recipe + G95 CX hold):** Windows desktop; CXEN/CXHOLD identical to G95 (`gdscr=f822f000 hw=80001fe0 cgm=1`); EBS gates `003→007` (CX gate passes once CX on), `rd=57 gskip=68` vs G91 `41/82` (CX regs now read); `DELTA n=4` (DXE_END pre-enable vs EBS; `GD:CHG` lines not transcribed, UNKNOWN); `CK cgm_en=1 on=0` = DXE_END (pre-enable) sample, matches G92; `ahb en=0 on=1` vs G92 `en=1` UNKNOWN (transcription or real). GX still collapsed `0022f001`. Combination with xHCI 0007–0020 + HS PHY tune: no regression. **G99 Windows CBCR OBSERVED (2026-12-14, `collect/2026-12-14-gmu-cbcr-probe/`):** gpuccprobe extended (read `CX_GMU_CBCR` `0x03D9913C` only if GDSCR+HW PWR_ON) → `gdscr=f822f000 hw=80001fe0 cbcr=00000221`, WHEA/SysErr 0 before+after, service+files removed. Decode INFERRED (qcom `clk-branch.h` CBCR layout): CLK_OFF bit31=0 ⇒ GMU clock running in Windows; EN bit0=1; bits 11:8 wakeup=2, 7:4 sleep=2. Closes clock-persistence blocker for cx_gmu (GX/gfx3d still off).

## 11. Ranked blockers

1. R4: compliant power backend and ownership; APPS TCS forbidden. Local RSCC/PDC allowance is narrow.
2. R4: A710-vs-A740 register/features, firmware/authentication, SMMU/ICC and display-porting differences.
3. R2: minimal KMDOD skeleton, ACPI/resources, framebuffer ownership and recovery without blanking.
4. R1 (parked): GPU0 + IORT, SOSI, data-driven PoFx, firmware/security and A710 feature fit; no small binary-only fix.
5. Unknown Windows behavior: no Garnet KMD route has been built or tested.

## 12. Resume here

1. **State:** G99 = current GPU image (`d7bf91b8…` = G98 USB recipe + G95 CX hold, 2026-12-14); G95 (`cdfa6b9f…`, kept on disk): CX GDSC enabled pre-EBS and **kept on into Windows** (verified in Windows by gpuccprobe, §10); G91 (`813f6a51…`, kept) = read-only baseline (CX collapsed). Build tree `sources/g85-clean` = G98 recipe (xHCI 0007–0020) + G85 DIAG + G92–G95 Clock-protocol CX enable (no disable in G95). cmd-db dumped+parsed: `collect/2026-12-11-cmddb/` (§10). Probe drivers: `drivers/garnet-gpuccprobe`, `drivers/garnet-cmddbprobe` + `tools/win/gpucc_probe.ps1`, `cmddb_dump.ps1` (run-once, removed after use). Private design/RE scratchpad preserved: `collect/2026-12-11-gpu-analysis/` (power design + GMU/SQE RE; blob-derived text stays there).
2. **Next in order:** (a) decode cmd-db aux → ARC vote values per `adreno_gen7_rpmh.c` (PERF/BW tables, GPU_FIRMWARE.md §HFI); (b) GMU boot design from KMDF side: fw load ITCM/DTCM (GPU_FIRMWARE.md §Boot), GPU-local RSCC/PDC init, HFI queues/messages; (c) first GPU write experiment needs explicit approval (GPU_CC/RSCC writes; APPS RPMh TCS remains forbidden).
   - 2026-12-14 (a) done (static, private `collect/2026-12-11-gpu-analysis/cmddb-votes.md`): ARC/BCM aux decoded OBSERVED; GX/CX/MX ARC vote arrays + DDR BCM votes computed per KGSL gen7 INFERRED (high); active DDR type, Windows votes, HFI acceptance UNKNOWN.
   - 2026-12-14 (b) done (static, private `gmu-boot-design.md`): **CM3 release NO-GO (INFERRED)** — GMU fw has external regions at fixed IOVAs (`0x4000…`, persist `0x60000000`) ⇒ needs GMU SID 5 SMMU translation on Windows; physically contiguous RAM alone insufficient. KGSL gen7 order: CM3 → PDC → RSCC → HFI; PDC assumes AOP config (garnet UNKNOWN). Other blockers: clock persistence, CX/MX/ICC without APPS TCS, MMIO permissions. Candidate read-only step: Windows probe read `CX_GMU_CBCR` `0x03D9913C` (same page as gpuccprobe), WHEA before/after — needs user approval.
   - 2026-12-14 SMMU study (static, private `gmu-smmu-study.md`): GPU SMMU `0x03DA0000` separate from APPS SMMU, GMU SID 5 OBSERVED (dts facts); no valid IORT table in built FVMAIN (only code strings; tables DSDT/FACP/APIC/GTDT/PPTT) OBSERVED ⇒ Windows gets no SMMU description from us. `qcsmmu8380` binds `ACPI\QCOM0C09`, has SID→context-bank code; client API/fixed-IOVA support UNKNOWN. Ranked: (1) RE Qualcomm SMMU provider + Windows IOMMU API; (2) own GPU-SMMU provider only if exclusive ownership + EL1 access proven; (3) UEFI pre-config (reserved memory + verifiable handoff). (2)/(3) high DMA/WHEA/hang risk.
   - 2026-12-14 qcsmmu RE (static, private `qcsmmu-re.md`; Surface Laptop 7 `qcsmmu8380` 1.0.4160.6000 `63bac30b…` + CRD `qcdxkm8380` 31.0.133.1 `c4689efb…`, X Elite packages, not garnet): interface GUID `c178bd17-15dc-4145-a907-61327ec6284d` present in both binaries OBSERVED (verified); KMD path: query interface → client activate → CB query → VA space → attach CB → **exact-IOVA reserve** → MDL map; GMU loader keeps fw `0x4000`/`0x60000000` windows at fixed IOVAs OBSERVED (agent RE). INF maps GPU SID 5 → CB3. No caller gating found. Contract INFERRED: ACPI `QCOM0C09` node for GPU SMMU `0x03DA0000`/0x40000 + IRQs + PEP/clocks + INF `S2CB` registry map; garnet has none. Provider init = GPU-SMMU hardware writes (needs approval). Garnet SID mask/IRQ topology differ from donor; hypervisor ownership of GPU SMMU UNKNOWN.
   - 2026-12-14 GPU SMMU ownership (static, private `gpu-smmu-ownership.md`): **SMMU reads NO-GO for now**. Android `arm-smmu` + KGSL `skip-init`; XBL/TZ/HYP carry GPU-SMMU config (26 IRQs identical to Android) ⇒ exclusive EL1 ownership UNKNOWN. XBL declares span `0x20000` vs Android/donor `0x40000` (CB3 may fall outside granted range). GMU SID 5 (user 0, secure 2) mask `0x400` vs donor mask 0 ⇒ donor INF S2CB map not reusable as-is. ClockDxe names `gcc_hlos1_vote_gpu_smmu_clk` `0x0018D000` / `_gds` `0x0018D03C` vs Linux GPU_CC `0x03D97000`: relation UNKNOWN. Draft ACPI `QCOM0C09` (disabled, IRQ `0x2C1` + CB `0x2C6–0x2CB`) private only.
   - 2026-12-14 G99 Windows stage-A gate probe (`collect/2026-12-14-gpu-smmu-gates-probe/`, run once, removed): `cfg_ahb=00000009 cx_gdscr=f822f000 cx_hw=80001fe0 cx_gmu=00000221 gpucc_ahb=00000000 hub_cx_int=00000001 memnoc_gfx=00000003 snoc_dvm_gfx=00000001`, all stable, WHEA/SysErr 0 OBSERVED. Decode INFERRED (`clk-branch.h`): every branch CLK_OFF bit31=0 ⇒ running; `gpucc_ahb` en=0 but running (external vote, matches G99 DXE `ahb en=0 on=1`); `memnoc_gfx` en+HWCG. ⇒ GPU SMMU clock/power prerequisites (vdd = CX GDSC + listed branches) present in Windows; `0x03D97000` HLOS1 SMMU vote not read. Next gate: SMMU `0x03DA0000` ID0 single read — highest-risk step, needs explicit user approval.
   - 2026-12-14 G99 stage-B (user-approved, `collect/2026-12-14-gpu-smmu-idr0-probe/`): GPU SMMU sIDR0 `0x03DA0020` = `4c017e18`, stable double read, WHEA/SysErr 0 OBSERVED ⇒ Windows EL1 can read GPU-SMMU global ID space (no trap at this instant). Decode INFERRED (Linux `arm-smmu.h` ID0 fields): S1TS=1, S2TS=0, NTS=0 (stage-1 only, as KGSL), SMS=1 (stream matching), ATOSNS=1, PTFS no-AArch32(S)=0, NUMIRPT=1, CTTW=1, BTM=1, NUMSIDB=15 (fits SID mask `0x400`), EXIDS=0, NUMSMRG=24. Hypervisor emulation vs real HW UNKNOWN (values plausible for real). Next (each needs approval): ID1/ID2/ID7 `+0x24/+0x28/+0x3C` (CB count, page size, CB span) → sCR0 → SMR/S2CR. No writes.
   - 2026-12-14 G99 stage-C (user-approved, `collect/2026-12-14-gpu-smmu-idr-probe/`): sIDR1 `40000016`, sIDR2 `00005511`, sIDR7 `00000024`, stable, WHEA/SysErr 0 OBSERVED. Decode INFERRED (`arm-smmu.h`): ID1 PAGESIZE=4 KiB, NUMPAGENDXB=4 ⇒ 32 global pages, NUMS2CB=0, **NUMCB=22**; CB space base `0x03DC0000`, **CB3 = `0x03DC3000`**, full span `0x40000` (= Android/donor). XBL-declared span `0x20000` covers only global space ⇒ CB pages outside XBL's range (access permission there UNKNOWN). ID2 IAS=36 bit, OAS=36 bit, UBS=48 bit, granules 4K+64K (no 16K). ID7 = MMU-500 r2p4. Next (each needs approval): sCR0 `+0x0` → SMR/S2CR `+0x800/+0xC00` n=0..5 → CB3 SCTLR `0x03DC3000`. No writes.
3. Draft R2 KMDOD skeleton/ownership design (fallback route).
4. R4 A710 KMD plan from Sharky reference; isolate nonportable assumptions + AGPL obligations.

No driver build/install or GPU power programming until its route-specific prerequisites and safety review are complete.

## Sources

- `GPU_FIRMWARE.md` (GMU/SQE formats, HFI, boot sequence); `collect/2026-12-11-gpu-analysis/` (private power design + blob RE scratchpad)
- `collect/2026-12-11-cmddb/`, `collect/2026-12-11-gpucc-probe/` (private dumps+logs, §10)
- `collect/2026-12-09-gpu-android/SUMMARY.md`
- `collect/2026-12-09-gpu-static/{ACPI_SURVEY,ACPI_GPU0_TABLE,A710_VS_A730,GPU_POWERUP_SEQ,ZAP_PIL_ROUTE,KMD8380_RE,SHARKY_A740_KMD,POWER_BACKEND_OPTIONS,R2_DISPLAY_ONLY,PANEL_FACTS,DIAG_GPU_READONLY_DESIGN}.md`
- `downloads/gpu_research_20261209/{FINDINGS,VERIFY}.md`; `downloads/gpu_oem_20261209/CATALOG.md`
- Older background: `collect/2026-11-30-gpu-reference.md`, `collect/2026-11-30-gpu-dts-facts.md`, and GPU-related archived snapshots.
- Earlier detailed evidence: `downloads/gpu_infs_20261130/`.
