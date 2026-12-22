# GPU — current investigation

**State:** first A710 compute from Windows works and is repeatable (2026-12-15, G99); no acceleration, no display driver. Desktop = UEFI framebuffer + Microsoft Basic Display. Next: driver shell M1 and Turnip T2, both offline (§12).

**Images:** GPU evidence below ran on G99 `d7bf91b8…` with Windows 23H2; the compute runner also passed on G102. Current GPU image = G108 (`STATUS.md`): Windows boots, runner not run on it. Not tested on 25H2.

A loaded probe is not GPU function. Evidence tags apply to the boot named in each line.

## Routes and platform

- **R4 — acceleration (active):** own A710 gen1 KMD, `SharkyWoA/Adreno740-KMD` as reference, not a port; AGPL obligations to audit. `collect/2026-12-09-gpu-static/SHARKY_A740_KMD.md`.
- **R2 — display only (fallback):** own KMDOD on the UEFI framebuffer; no 3D. `collect/2026-12-09-gpu-static/R2_DISPLAY_ONLY.md`.
- Not chosen: R1, adapting qcdx8380 — INFERRED not a small binary patch (GPU0 + IORT, SOSI, PoFx, firmware and A710 features). `collect/2026-12-09-gpu-static/KMD8380_RE.md`.
- OBSERVED (Android): Adreno710v1, deviceID `0x07010000`, max 940 MHz; panel N16_36 `0x4e313600360d00`, 1220×2712, 60/90/120 Hz. `collect/2026-12-09-gpu-android/SUMMARY.md`, `collect/2026-12-09-gpu-static/PANEL_FACTS.md`. Firmware: `GPU_FIRMWARE.md`.
- **Boundary:** the user permits a future driver to program GPU-local RSCC `0x3d50000` and PDC `0x0b270000`; APPS RPMh TCS remains forbidden. `collect/2026-12-09-gpu-static/POWER_BACKEND_OPTIONS.md`.

## Hazards (each one crashed or could crash the phone)

- **Never write `RBBM_SECVID_TRUST_CNTL`** (PA `0x03d3d000`): BSOD 0x124 (G99, 2026-12-15, `collect/2026-12-14-hfi/g99-trust.RJZOkcgq/`). Reading is OK. Leave secure mode only with the zap + `CP_SET_SECURE_MODE(0)`.
- **Never touch a GPU-SMMU context bank without the clock vote**: SError, then watchdog (`dumps/ramdump_cb3sctlr_d7bf91b8_20261214_145705/ANALYSIS.md`).
- **Never map GR0/GR1 with `PAGE_NOCACHE`** (0x124, `dumps/ramdump_smmuw2_d7bf91b8_20261214_215609/ANALYSIS.md`) and **never write CBAR TYPE=0** (0x124, `dumps/ramdump_smmuw2b_d7bf91b8_20261214_221022/ANALYSIS.md`).
- After the GMU is released, never free or unmap its memory; only a reboot clears it.
- GX registers only with the GX GDSC on and `GFX_PWR_CLK_STATUS&3==0`.

## 10. What was proven

Full chronology with per-stage hashes and registers: private `collect/2026-12-11-gpu-analysis/GPU-history-2026-12-22.md` (earlier detail: `collect/2026-12-11-gpu-analysis/GPU-history-2026-12.md`).

| Step (G99 unless noted) | OBSERVED | Evidence |
|---|---|---|
| CX power kept into Windows (G95) | CX GDSCR `0x3d99108=f822f000`; GX `0x3d9905c=0022f001` collapsed | `collect/2026-12-11-gpucc-probe/` |
| cmd-db | SMEM `0x80860000`; ARC `cx.lvl@0x00030000`, `mx.lvl@0x00030010`, `ebi.lvl@0x00030020`, `gfx.lvl@0x00030050`; BCM `MC0@0x50000`, `SH0@0x50004`, `CN0@0x50030`, `ACV@0x5004c` | `collect/2026-12-11-cmddb/` |
| GPU SMMU | 22 context banks and 24 SMRs unprogrammed; vote register `0x03D97000` | `collect/2026-12-14-gpu-smmu-writes/` |
| Clocks | GMU 200 MHz (CFG `602`) and hub 150 MHz (CFG `603`) after GCC `0x162000` b16 vote | `collect/2026-12-14-gmuclk.txt`, `collect/2026-12-14-hubclk.txt` |
| GMU cold boot | `FW_INIT_RESULT` `100` in about 2.5 ms | `collect/2026-12-14-gmuboot-1.txt` |
| HFI | tables (DDR7 = LPDDR4X), CORE_FW_START and GX vote all ACK 0; order taken from an Android trace | `collect/2026-12-14-hfi/`, `collect/2026-12-14-android-gpu/ANALYSIS.md` |
| Rail votes | the GMU fills its own GPU RSCC slots | `collect/2026-12-14-hfi/v5-rscc.txt` |
| GX on, first GPU registers | GX GDSCR `f8222800`, RBBM_STATUS `00000001` | `collect/2026-12-14-hfi/v6-gxon.txt`, `collect/2026-12-14-hfi/v7-gpucore.txt` |
| CP | SQE start, CP_ME_INIT, CP_MEM_WRITE, IB, timestamp fence | `collect/2026-12-14-hfi/v9-cp.txt`, `collect/2026-12-14-hfi/v10-cp.txt` |
| Lost shader stores: cause | GPU still secure: SECVID TSB_STATUS reports the blocked write | `collect/2026-12-14-hfi/g99-tsb.mNEkdHrR/` |
| **Compute writes memory** | own `garnet-scm` loads `a710_zap` (SCM PAS 13, all calls 0), then `CP_SET_SECURE_MODE(0)`; SSBO 0..31 exact | `collect/2026-12-14-hfi/g99-zap.ybxm7CGJ/` |
| Repeatable | runner `collect/2026-12-14-hfi/compute-run.py` PASS on 5 fresh boots; also on G102 | `collect/2026-12-14-hfi/g99-run.8i4opc6y/`, `collect/2026-12-14-hfi/g99-run.0iko5vwa/` |
| 20 submissions + ring wrap in one boot | WPTR 8188→9, WHEA 0 | `collect/2026-12-14-hfi/g99-run.0252tydj/` |

- INFERRED: rail votes need no host PDC/RSCC setup; boot firmware already enabled the PDC.
- Ruled out as cause of the lost stores: CACHE_CLEAN, UAV descriptor, UCHE ways, GBIF table.
- Stale SMMU fault record: CB3/CB4 FSR reads `0x200` = format field, no fault. FAR/FSYNR hold power-on garbage that differs per boot. Compare FSR exactly and trust FAR/FSYNR only with fault bits set (`collect/2026-12-14-hfi/smmu-fault-record.md`).
- `deafbead` = unimplemented register (CP_BV_*/LPAC do not exist on A710).

## 11. Open problems

1. R4: IRQ binding, safe halt and recovery, clean KMDF ABI, Turnip.
2. Power ownership: CX/MX/ICC votes without the APPS TCS.
3. Display: framebuffer ownership and recovery without blanking (R2); A710-vs-A740 differences.

## 12. Resume here

1. **State:** private drivers `drivers/garnet-gmuboot` (v10, stages A–E) and `drivers/garnet-scm` do the bring-up; `sources/g85-clean` = G108.

1a. **GPU-SMMU access contract from Windows EL1 (G99, `drivers/garnet-smmuvote`):**
   - (i) Context banks `0x03DC0000+n*0x1000` are direct: touch them only with vote `0x03D97000` bit0 set and CLK_OFF=0 confirmed, release after.
   - (ii) GR0 `0x03DA0000` / GR1 `0x03DA1000` are emulated by Gunyah: no `PAGE_NOCACHE`; SMR, S2CR and CBAR type 1 writes accepted; free a bank with SCTLR.M=0, never CBAR 0.
   - (iii) No ATOS (ID0 ATOSNS=1): only real traffic proves a translation.
   - Working setup: GMU SID 5 → CB3 (SMR `84000005`), GPU core SID 0 → CB4 (SMR `84000000`).

2. **Next (offline):** M1 driver shell and T2 `tu_knl_win32`. Design, milestones and state: `collect/2026-12-22-gpu-kmdf/DESIGN.md`, `collect/2026-12-22-gpu-kmdf/TURNIP.md` (private). M0 core tests and T1 Turnip capture PASS 2026-12-22.
3. **First live run:** GPU runner on G108, from the repo root, on a fresh boot. GPU writes need explicit user approval per experiment.

## Sources

`GPU_FIRMWARE.md`; `collect/2026-12-11-gpu-analysis/` (GMU, SMMU, Gunyah and cmd-db RE); `collect/2026-12-09-gpu-static/`; `downloads/gpu_research_20261209/`; `downloads/gpu_oem_20261209/CATALOG.md`.
