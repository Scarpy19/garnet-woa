# GPU — current investigation

**State (2026-12-23):** Vulkan and one Direct3D 11 app run on the A710 in Windows 11 25H2 through our KMDF driver, Mesa Turnip and DXVK. The desktop is not accelerated: UEFI framebuffer + Microsoft Basic Display. A WDDM driver is written and never loaded. Next: §12.

**Images:** early evidence ran on G99 `d7bf91b8…` with Windows 23H2. Current: G108 for the KMDF driver, G109 for the WDDM trial (`STATUS.md`).

A loaded probe is not GPU function. Evidence tags apply to the boot named in each line.

## Routes and platform

**Goal (user, 2026-12-23):** hardware-accelerated desktop (DWM) and native DirectX, or the closest achievable. That needs a WDDM driver (R4); the KMDF driver and Turnip are steps toward it.

- **R4 — acceleration (active):** own WDDM 2.7 miniport on our bring-up, render-only first (§12). `SharkyWoA/Adreno740-KMD` (AGPL) is a reference, never copied. `collect/2026-12-09-gpu-static/SHARKY_A740_KMD.md`.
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

Full detail: private `collect/2026-12-11-gpu-analysis/GPU-history-2026-12-23.md` (this doc before the last reduction), `collect/2026-12-11-gpu-analysis/GPU-history-2026-12-22.md` (per-stage hashes and registers), `collect/2026-12-11-gpu-analysis/GPU-history-2026-12.md`.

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

**KMDF driver `drivers/garnet-gpu/` on 25H2** (private). All rows but the first: boot 2026-12-23 00:51:43, G108 per user, `garnetgpu.sys` `f586f6c7…`, WHEA 0, heap restored.

| Step | OBSERVED | Evidence |
|---|---|---|
| M1, simulated GPU (boot 2026-12-22 23:30:40, image not recorded) | driver shell PASS; user write-combined mapping takes unaligned access; `sc stop` refused | `collect/2026-12-23-gpu-m1/` |
| M2/M3a/M3b, real GPU | START stage 14; both fixtures exact; 2002 submissions, 0.09 ms submit + wait | `collect/2026-12-23-gpu-m2/` |
| M4, Turnip compute | 21 of 21 processes exact, then 1000 submits in one process | `collect/2026-12-23-turnip-m4/` |
| M3c-e, lifetime | alloc/free during a job, 800 jobs on reused addresses, 51 clients killed mid-job | `collect/2026-12-23-gpu-m3/` |
| M5, Vulkan loader | inbox `vulkan-1.dll` finds Turnip through an HKLM manifest; private-memory shader exact | `collect/2026-12-23-turnip-m5/` |
| Offscreen drawing | 303 images exact, repeated with tiled images | `collect/2026-12-23-turnip-gfx/`, `collect/2026-12-23-turnip-wsi/regress.txt` |
| Window | 720x720, 38 to 47 fps; the CPU copies each frame | `collect/2026-12-23-turnip-window/` |
| **Direct3D 11 app** | unmodified DXVK 3.2.1 beside the app, feature level 11_1, 157 to 175 fps; frame within 1 of 255 of Microsoft's software renderer; CPU copy to the window | `collect/2026-12-23-d3d11-cube/`, `collect/2026-12-23-dxvk/` |

- UCHE invalidate is the client's job. Not chosen for KMDF: prefix in the ring envelope — redundant there. The WDDM miniport does send it, because its processes share addresses.
- Missing 16x4 blocks: our port forced linear images, but the RB always writes depth as TILE6_3. Fix: normal tiling. Not causes: CCU layout, flushes, LRZ.
- Tiling (OBSERVED, depth dump): HBB 14, bank swizzle levels 2 and 3 (`0x6`), 8-channel macrotiles. UNKNOWN: CPU copies of tiled images, UBWC metadata of mipmapped images.
- KMDF and Turnip designs: `collect/2026-12-22-gpu-kmdf/DESIGN.md`, `collect/2026-12-22-gpu-kmdf/TURNIP.md`. Turnip port: `collect/2026-12-23-turnip-wsi/turnip-win32-wsi.patch`.
- The source of `drivers/garnet-gpu/` now also serves the miniport; its KMDF binary has a new hash (`92112771…`) and has not run on the phone. Source of `f586f6c7…`: `collect/2026-12-23-gpu-m2/source-f586f6c7.tar.xz`.
- INFERRED: rail votes need no host PDC/RSCC setup; boot firmware already enabled the PDC.
- Ruled out as cause of the lost stores: CACHE_CLEAN, UAV descriptor, UCHE ways, GBIF table.
- Stale SMMU fault record: CB3/CB4 FSR reads `0x200` = format field, no fault. FAR/FSYNR hold power-on garbage that differs per boot. Compare FSR exactly and trust FAR/FSYNR only with fault bits set (`collect/2026-12-14-hfi/smmu-fault-record.md`).
- `deafbead` = unimplemented register (CP_BV_*/LPAC do not exist on A710).

## 11. Open problems

1. WDDM: whether Windows accepts the adapter, GPU interrupt (GSIV 332, never connected), GPU reset after a hang, process isolation.
2. Power ownership: CX/MX/ICC votes without the APPS TCS.
3. Display: framebuffer ownership and recovery without blanking (R2); A710-vs-A740 differences.

## 12. Resume here

1. **State:** `drivers/garnet-gpu/hw_a710.c` does the bring-up for both drivers; it replaced the DIAG pair `drivers/garnet-gmuboot` + `drivers/garnet-scm`. `sources/g85-clean` = G109.

1a. **GPU-SMMU access contract from Windows EL1 (G99, `drivers/garnet-smmuvote`):**
   - (i) Context banks `0x03DC0000+n*0x1000` are direct: touch them only with vote `0x03D97000` bit0 set and CLK_OFF=0 confirmed, release after.
   - (ii) GR0 `0x03DA0000` / GR1 `0x03DA1000` are emulated by Gunyah: no `PAGE_NOCACHE`; SMR, S2CR and CBAR type 1 writes accepted; free a bank with SCTLR.M=0, never CBAR 0.
   - (iii) No ATOS (ID0 ATOSNS=1): only real traffic proves a translation.
   - Working setup: GMU SID 5 → CB3 (SMR `84000005`), GPU core SID 0 → CB4 (SMR `84000000`).

2. **WDDM miniport** (`drivers/garnet-wddm/`, private; never loaded):
   - Two builds: `none` touches no hardware and logs what dxgkrnl asks (first load); `a710` drives the GPU.
   - Design: GpuMmu, 31-bit addresses, 4 KiB pages, one 3D node, one job at a time, polled. `collect/2026-12-23-wddm-exec/DESIGN.md`, gates `collect/2026-12-23-wddm-design/WDDM_DESIGN.md`; callbacks and caps `collect/2026-12-23-wddm-ddi/MATRIX.md`; code review `collect/2026-12-23-wddm-exec/CODE_REVIEW.md`.
   - Host tests PASS with 40 mutants caught; nothing proven on the device.
   - User-mode D3D11: own glue + Triton (MIT) + DXVK (zlib) on Turnip, not written. `collect/2026-12-23-wddm-umd/UMD.md`.
   - Not chosen: porting SharkyWoA's miniport — it writes the APPS TCS. BasicDisplay plus render-only as the end state — does not accelerate DWM (INFERRED).
   - **Hazards (INFERRED):** with `a710`, a hung or faulting job, or sleep, ends in a bugcheck (no GPU reset). Run only our own client and keep the phone awake.
3. **Next:** offline, write the clients for tests E1, E3a and E3b (`collect/2026-12-23-wddm-exec/DESIGN.md` section 10). Then on the phone, G108: regression of the new `garnetgpu.sys`, tests E1, E3a, E3b. Then G109: prove the rollback with the inert driver, then load `none`. Procedure: `collect/2026-12-23-wddm-inf/ROLLBACK.md`.
4. **Each GPU boot:** `tools/win/gpu_m2.ps1` (KMDF) brings the GPU up once, `tools/win/gpu_client.ps1` runs further clients; standby loses it until reboot. Never load the KMDF driver and the miniport in one boot. GPU work toward the goal is approved in general (user, 2026-12-23); `AGENTS.md` prohibitions still apply.

## Sources

`GPU_FIRMWARE.md`; `collect/2026-12-11-gpu-analysis/` (GMU, SMMU, Gunyah and cmd-db RE); `collect/2026-12-09-gpu-static/`; `downloads/gpu_research_20261209/`; `downloads/gpu_oem_20261209/CATALOG.md`.
