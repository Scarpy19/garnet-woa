# GPU — architecture and safety

OBSERVED: the A710 drives the Windows desktop through our miniport and installed D3D11 driver. [Status and next action](../STATUS.md).

**Goal (user, 2026-12-23):** accelerated desktop (DWM) and native DirectX, or the closest achievable.

**Images:** G108 for the KMDF driver, G112 for the WDDM driver, G109 for its older versions (`STATUS.md`). A loaded driver is not GPU function.

Read on demand: [kernel and recovery](GPU_WDDM.md), [display](GPU_DISPLAY.md), [clients](GPU_UMD.md), [power](GPU_POWER.md), [bring-up and SMMU](GPU_BRINGUP.md), [firmware](GPU_FIRMWARE.md).

## Routes

- **Active:** own WDDM 2.7 miniport on our bring-up: render-only and display variants tested; see version-specific limits. `SharkyWoA/Adreno740-KMD` (AGPL) is a reference, never copied: `collect/gpu/bringup/2026-12-09-gpu-static/SHARKY_A740_KMD.md`.
- **Fallback, display only:** own KMDOD on the UEFI framebuffer, no 3D: `collect/gpu/bringup/2026-12-09-gpu-static/R2_DISPLAY_ONLY.md`.
- Not chosen: adapting qcdx8380 — not a small binary patch (INFERRED): `collect/gpu/bringup/2026-12-09-gpu-static/KMD8380_RE.md`.
- Hardware (OBSERVED, Android): Adreno710v1, deviceID `0x07010000`, max 940 MHz; panel N16_36, id `0x4e313600360d00`, 1220x2712, 60/90/120 Hz (`collect/2026-12-09-gpu-android/SUMMARY.md`). `collect/gpu/bringup/2026-12-09-gpu-static/PANEL_FACTS.md` mostly describes the N16_42 variant: do not mix.
- **Boundary:** the user permits a future driver to program GPU-local RSCC `0x3d50000` and PDC `0x0b270000`; APPS RPMh TCS remains forbidden. `collect/gpu/bringup/2026-12-09-gpu-static/POWER_BACKEND_OPTIONS.md`.

## Hazards (each one crashed or could crash the phone)

- **Never write `RBBM_SECVID_TRUST_CNTL`** (PA `0x03d3d000`): BSOD 0x124 (G99, 2026-12-15, `collect/gpu/bringup/2026-12-14-hfi/g99-trust.RJZOkcgq/`). Reading is OK. Leave secure mode only with the zap + `CP_SET_SECURE_MODE(0)`.
- **Never touch a GPU-SMMU context bank without the clock vote**: SError, then watchdog (`dumps/ramdump_cb3sctlr_d7bf91b8_20261214_145705/ANALYSIS.md`).
- **Never map GR0/GR1 with `PAGE_NOCACHE`** (0x124, `dumps/ramdump_smmuw2_d7bf91b8_20261214_215609/ANALYSIS.md`) and **never write CBAR TYPE=0** (0x124, `dumps/ramdump_smmuw2b_d7bf91b8_20261214_221022/ANALYSIS.md`).
- After the GMU is released, never free or unmap its memory; only a reboot clears it.
- GX registers only with the GX GDSC on and `GFX_PWR_CLK_STATUS&3==0`.

## What was proven

Moved to `GPU_BRINGUP.md`. Short form: GMU, HFI, CP and zap start from Windows; compute, Vulkan, drawing and a Direct3D 11 app give exact results; 1000 submits and 51 clients killed mid-job without a fault.

- The source of `drivers/garnet-gpu/` now also serves the miniport; its KMDF binaries `2b1116bf…` (E1 readout) and `127d6a7c…` (privileged internal buffers) PASSED on the phone (G108, 2026-12-24). Source of `f586f6c7…`: `collect/gpu/bringup/2026-12-23-gpu-m2/source-f586f6c7.tar.xz`.

## Open problems

1. WDDM: GPU interrupt (GSIV 332, never connected; the driver polls).
2. Power ownership: CX/MX/ICC votes without the APPS TCS.

## Variants

1. Display (`full`): see `GPU_DISPLAY.md` and `GPU_WDDM.md`.
2. Render-only build 21 is the fallback with a full run PASS: page faults, endless redraw and GPU hangs solved (`GPU_WDDM.md`). Reset design and evidence: `collect/gpu/wddm/2026-12-24-wddm-a710/RESET.md`. Improvements: `collect/gpu/wddm/2026-12-24-improvements/`.
3. **KMDF driver** (`drivers/garnet-gpu/`, G108): regression and tests E1, E3a, E3b PASS (2026-12-24, `collect/gpu/bringup/2026-12-23-gpu-e1e3/README.md`): interrupt mask and status 0; CB4 is 32-bit LPAE (TCR `0x80800000`, CBA2R 0); driver window at `0xc0000000` works; writes below 512 KiB reach memory, not GMEM (UNKNOWN while a job draws through GMEM). Runners `tools/win/gpu_m2.ps1`, then `tools/win/gpu_client.ps1`. It replaced the DIAG pair `drivers/garnet-gmuboot` + `drivers/garnet-scm`.
4. GPU work toward the goal is approved in general (user, 2026-12-23); `AGENTS.md` prohibitions still apply. Device power-down (D3) loses the GPU until reboot; the driver's power request prevents it in standby (OBSERVED up to 27 min, on USB power).
