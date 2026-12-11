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
ZAP signatures differ between 11-27 and 12-09 captures; cause UNKNOWN. Recheck current files before PIL.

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

G85 (`a1e81f74…`, `sources/g85-clean`, `*.g85.*` in `patches/recipe-20261126/`) supersedes G81 as GPU DIAG image: clean G82 + G81 DIAG, 5 clock-window identity MMIO mappings dropped (ClockDxe/HWIO `AddMemorySpace` ACCESS_DENIED = G81/G83 early-DXE failure cause, INFERRED static), `GdMapped` AT guard added. **G85 OBSERVED (2026-12-11):** ONLY `GD:ARMED EBS_TAIL` + `GD:GATE EBS_TAIL SKIP HANDOFF` (`DxeMain.g85.c:805,828`); no `GD:DISABLED/INIT/BEGIN DXE_END/DELTA/END`; Windows booted OK. INFERRED chain: `GdInit` (KEP constructor in BdsDxe, `KernelErrataPatcherLib.c:1049`) `AllocatePages(AllocateAddress,EfiReservedMemoryType)` @0xC1000000 (`GpuDiagG81.inc:443`) fails — new `Reserv` entry is already-Reserved, `CoreConvertPages` requires Conventional (`Page.c:730-738`) — early return (:445) before `InstallConfigurationTable` (:459)/EndOfDxe `CreateEventEx` (:461) ⇒ Phase1 (`GdEndDxe` :429) never registered/ran (did-not-run, not just invisible; `GD:DISABLED` early-screen invisibility UNKNOWN), no handoff GUID ⇒ `GdCoreCache` FALSE, `GdMapped` never reached. Code IS in built BdsDxe/DxeCore (strings verified); `PcdDebugPrintErrorLevel 0x80000002` includes WARN (ARMED/GATE visible). Reaching EBS ⇒ ClockDxe passed (fix works). Strict allowlist/exclusions, EBS ordering, and screen markers: `DIAG_GPU_READONLY_DESIGN.md`. GPU-local RSCC/PDC permission above is for a future driver, not expanded DIAG probing. Unclocked MMIO may trigger WHEA.

## 11. Ranked blockers

1. R4: compliant power backend and ownership; APPS TCS forbidden. Local RSCC/PDC allowance is narrow.
2. R4: A710-vs-A740 register/features, firmware/authentication, SMMU/ICC and display-porting differences.
3. R2: minimal KMDOD skeleton, ACPI/resources, framebuffer ownership and recovery without blanking.
4. R1 (parked): GPU0 + IORT, SOSI, data-driven PoFx, firmware/security and A710 feature fit; no small binary-only fix.
5. Unknown Windows behavior: no Garnet KMD route has been built or tested.

## 12. Resume here

1. G90 (user-approved; G86–G89 = USB host line): G89 recipe + G85 DIAG + 0xC1000000 DIAG RAM entry `Reserv`→`Conv` (restore AllocateAddress path); boot, capture `GD:DISABLED/INIT/BEGIN DXE_END/GATE…` lines first, then read RAM 0xC1000000 via smemprobe if Phase1 ran.
2. Choose/design compliant R4 power backend; do not use APPS RPMh TCS.
3. Draft R2 KMDOD skeleton/ownership design.
4. Write R4 A710 KMD plan using Sharky as reference; isolate nonportable assumptions and AGPL obligations.

No driver build/install or GPU power programming until its route-specific prerequisites and safety review are complete.

## Sources

- `collect/2026-12-09-gpu-android/SUMMARY.md`
- `collect/2026-12-09-gpu-static/{ACPI_SURVEY,ACPI_GPU0_TABLE,A710_VS_A730,GPU_POWERUP_SEQ,ZAP_PIL_ROUTE,KMD8380_RE,SHARKY_A740_KMD,POWER_BACKEND_OPTIONS,R2_DISPLAY_ONLY,PANEL_FACTS,DIAG_GPU_READONLY_DESIGN}.md`
- `downloads/gpu_research_20261209/{FINDINGS,VERIFY}.md`; `downloads/gpu_oem_20261209/CATALOG.md`
- Older background: `collect/2026-11-30-gpu-reference.md`, `collect/2026-11-30-gpu-dts-facts.md`, and GPU-related archived snapshots.
- Earlier detailed evidence: `downloads/gpu_infs_20261130/`.
