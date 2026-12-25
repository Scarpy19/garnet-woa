# GPU bring-up evidence (reference; state and next step: `GPU.md`)

Read for why a step exists or what a register did. The working code is `drivers/garnet-gpu/hw_a710.c`. Full detail: private `collect/gpu/bringup/2026-12-11-gpu-analysis/GPU-history-2026-12-23.md` (this doc before the last reduction), `collect/gpu/bringup/2026-12-11-gpu-analysis/GPU-history-2026-12-22.md` (per-stage hashes and registers), `collect/gpu/bringup/2026-12-11-gpu-analysis/GPU-history-2026-12.md`.

## GPU-SMMU access contract from Windows EL1

Older notes cite this as `GPU.md` §12 1a. OBSERVED on G99, `drivers/garnet-smmuvote`.

- (i) Context banks `0x03DC0000+n*0x1000` are direct: touch them only with vote `0x03D97000` bit0 set and CLK_OFF=0 confirmed, release after.
- (ii) GR0 `0x03DA0000` / GR1 `0x03DA1000` are emulated by Gunyah: no `PAGE_NOCACHE`; SMR, S2CR and CBAR type 1 writes accepted; free a bank with SCTLR.M=0, never CBAR 0.
- (iii) No ATOS (ID0 ATOSNS=1): only real traffic proves a translation.
- Working setup: GMU SID 5 → CB3 (SMR `84000005`), GPU core SID 0 → CB4 (SMR `84000000`).

## First bring-up (Windows 23H2)

| Step (G99 unless noted) | OBSERVED | Evidence |
|---|---|---|
| CX power kept into Windows (G95) | CX GDSCR `0x3d99108=f822f000`; GX `0x3d9905c=0022f001` collapsed | `collect/gpu/bringup/2026-12-11-gpucc-probe/` |
| cmd-db | SMEM `0x80860000`; ARC `cx.lvl@0x00030000`, `mx.lvl@0x00030010`, `ebi.lvl@0x00030020`, `gfx.lvl@0x00030050`; BCM `MC0@0x50000`, `SH0@0x50004`, `CN0@0x50030`, `ACV@0x5004c` | `collect/gpu/bringup/2026-12-11-cmddb/` |
| GPU SMMU | 22 context banks and 24 SMRs unprogrammed; vote register `0x03D97000` | `collect/gpu/bringup/2026-12-14-gpu-smmu-writes/` |
| Clocks | GMU 200 MHz (CFG `602`) and hub 150 MHz (CFG `603`) after GCC `0x162000` b16 vote | `collect/gpu/bringup/2026-12-14-gmuclk.txt`, `collect/gpu/bringup/2026-12-14-hubclk.txt` |
| GMU cold boot | `FW_INIT_RESULT` `100` in about 2.5 ms | `collect/gpu/bringup/2026-12-14-gmuboot-1.txt` |
| HFI | tables (DDR7 = LPDDR4X), CORE_FW_START and GX vote all ACK 0; order taken from an Android trace | `collect/gpu/bringup/2026-12-14-hfi/`, `collect/2026-12-14-android-gpu/ANALYSIS.md` |
| Rail votes | the GMU fills its own GPU RSCC slots | `collect/gpu/bringup/2026-12-14-hfi/v5-rscc.txt` |
| GX on, first GPU registers | GX GDSCR `f8222800`, RBBM_STATUS `00000001` | `collect/gpu/bringup/2026-12-14-hfi/v6-gxon.txt`, `collect/gpu/bringup/2026-12-14-hfi/v7-gpucore.txt` |
| CP | SQE start, CP_ME_INIT, CP_MEM_WRITE, IB, timestamp fence | `collect/gpu/bringup/2026-12-14-hfi/v9-cp.txt`, `collect/gpu/bringup/2026-12-14-hfi/v10-cp.txt` |
| Lost shader stores: cause | GPU still secure: SECVID TSB_STATUS reports the blocked write | `collect/gpu/bringup/2026-12-14-hfi/g99-tsb.mNEkdHrR/` |
| **Compute writes memory** | own `garnet-scm` loads `a710_zap` (SCM PAS 13, all calls 0), then `CP_SET_SECURE_MODE(0)`; SSBO 0..31 exact | `collect/gpu/bringup/2026-12-14-hfi/g99-zap.ybxm7CGJ/` |
| Repeatable | runner `collect/gpu/bringup/2026-12-14-hfi/compute-run.py` PASS on 5 fresh boots; also on G102 | `collect/gpu/bringup/2026-12-14-hfi/g99-run.8i4opc6y/`, `collect/gpu/bringup/2026-12-14-hfi/g99-run.0iko5vwa/` |
| 20 submissions + ring wrap in one boot | WPTR 8188→9, WHEA 0 | `collect/gpu/bringup/2026-12-14-hfi/g99-run.0252tydj/` |

## Our driver, Vulkan and Direct3D 11

**KMDF driver `drivers/garnet-gpu/` on 25H2** (private). All rows but the first: boot 2026-12-23 00:51:43, G108 per user, `garnetgpu.sys` `f586f6c7…`, WHEA 0, heap restored.

| Step | OBSERVED | Evidence |
|---|---|---|
| M1, simulated GPU (boot 2026-12-22 23:30:40, image not recorded) | driver shell PASS; user write-combined mapping takes unaligned access; `sc stop` refused | `collect/gpu/bringup/2026-12-23-gpu-m1/` |
| M2/M3a/M3b, real GPU | START stage 14; both fixtures exact; 2002 submissions, 0.09 ms submit + wait | `collect/gpu/bringup/2026-12-23-gpu-m2/` |
| M4, Turnip compute | 21 of 21 processes exact, then 1000 submits in one process | `collect/gpu/turnip/2026-12-23-turnip-m4/` |
| M3c-e, lifetime | alloc/free during a job, 800 jobs on reused addresses, 51 clients killed mid-job | `collect/gpu/bringup/2026-12-23-gpu-m3/` |
| M5, Vulkan loader | inbox `vulkan-1.dll` finds Turnip through an HKLM manifest; private-memory shader exact | `collect/gpu/turnip/2026-12-23-turnip-m5/` |
| Offscreen drawing | 303 images exact, repeated with tiled images | `collect/gpu/turnip/2026-12-23-turnip-gfx/`, `collect/gpu/turnip/2026-12-23-turnip-wsi/regress.txt` |
| Window | 720x720, 38 to 47 fps; the CPU copies each frame | `collect/gpu/turnip/2026-12-23-turnip-window/` |
| **Direct3D 11 app** | unmodified DXVK 3.2.1 beside the app, feature level 11_1, 157 to 175 fps; frame within 1 of 255 of Microsoft's software renderer; CPU copy to the window | `collect/gpu/d3d11/2026-12-23-d3d11-cube/`, `collect/2026-12-23-dxvk/` |

## Lessons

- UCHE invalidate is the client's job. Not chosen for KMDF: prefix in the ring envelope — redundant there. The WDDM miniport does send it, because its processes share addresses.
- Missing 16x4 blocks: our port forced linear images, but the RB always writes depth as TILE6_3. Fix: normal tiling. Not causes: CCU layout, flushes, LRZ.
- Tiling (OBSERVED, depth dump): HBB 14, bank swizzle levels 2 and 3 (`0x6`), 8-channel macrotiles. UNKNOWN: CPU copies of tiled images, UBWC metadata of mipmapped images.
- KMDF and Turnip designs: `collect/gpu/bringup/2026-12-22-gpu-kmdf/DESIGN.md`, `collect/gpu/bringup/2026-12-22-gpu-kmdf/TURNIP.md`. Turnip port: `collect/gpu/turnip/2026-12-23-turnip-wsi/turnip-win32-wsi.patch`.
- INFERRED: rail votes need no host PDC/RSCC setup; boot firmware already enabled the PDC.
- Ruled out as cause of the lost stores: CACHE_CLEAN, UAV descriptor, UCHE ways, GBIF table.
- Stale SMMU fault record: CB3/CB4 FSR reads `0x200` = format field, no fault. FAR/FSYNR hold power-on garbage that differs per boot. Compare FSR exactly and trust FAR/FSYNR only with fault bits set (`collect/gpu/bringup/2026-12-14-hfi/smmu-fault-record.md`).
- `deafbead` = unimplemented register (CP_BV_*/LPAC do not exist on A710).

## Sources

`collect/gpu/bringup/2026-12-11-gpu-analysis/` (GMU, SMMU, Gunyah and cmd-db RE); `collect/gpu/bringup/2026-12-09-gpu-static/`; `downloads/gpu_research_20261209/`; `downloads/gpu_oem_20261209/CATALOG.md`.
