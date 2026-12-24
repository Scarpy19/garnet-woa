# GPU — state and next step

**State (2026-12-24):** the A710 runs Vulkan, Direct3D 11 and Direct3D 12 programs in Windows 11 25H2 through our own WDDM driver, Mesa Turnip, DXVK and vkd3d-proton (libraries copied beside each program). The desktop is not accelerated: Microsoft Basic Display owns the UEFI framebuffer. No GPU reset yet.

**Goal (user, 2026-12-23):** accelerated desktop (DWM) and native DirectX, or the closest achievable.

**Images:** G108 for the KMDF driver, G109 for the WDDM trial (`STATUS.md`). A loaded driver is not GPU function.

Read on demand: `GPU_WDDM.md` (WDDM driver, user-mode layers, results per build), `GPU_BRINGUP.md` (evidence, SMMU contract, lessons), `GPU_FIRMWARE.md` (GMU/SQE/HFI formats).

## Routes

- **Active:** own WDDM 2.7 miniport on our bring-up: render-only works, display half next. `SharkyWoA/Adreno740-KMD` (AGPL) is a reference, never copied: `collect/2026-12-09-gpu-static/SHARKY_A740_KMD.md`.
- **Fallback, display only:** own KMDOD on the UEFI framebuffer, no 3D: `collect/2026-12-09-gpu-static/R2_DISPLAY_ONLY.md`.
- Not chosen: adapting qcdx8380 — not a small binary patch (INFERRED): `collect/2026-12-09-gpu-static/KMD8380_RE.md`.
- Hardware (OBSERVED, Android): Adreno710v1, deviceID `0x07010000`, max 940 MHz; panel N16_36, id `0x4e313600360d00`, 1220x2712, 60/90/120 Hz (`collect/2026-12-09-gpu-android/SUMMARY.md`). `collect/2026-12-09-gpu-static/PANEL_FACTS.md` mostly describes the N16_42 variant: do not mix.
- **Boundary:** the user permits a future driver to program GPU-local RSCC `0x3d50000` and PDC `0x0b270000`; APPS RPMh TCS remains forbidden. `collect/2026-12-09-gpu-static/POWER_BACKEND_OPTIONS.md`.

## Hazards (each one crashed or could crash the phone)

- **Never write `RBBM_SECVID_TRUST_CNTL`** (PA `0x03d3d000`): BSOD 0x124 (G99, 2026-12-15, `collect/2026-12-14-hfi/g99-trust.RJZOkcgq/`). Reading is OK. Leave secure mode only with the zap + `CP_SET_SECURE_MODE(0)`.
- **Never touch a GPU-SMMU context bank without the clock vote**: SError, then watchdog (`dumps/ramdump_cb3sctlr_d7bf91b8_20261214_145705/ANALYSIS.md`).
- **Never map GR0/GR1 with `PAGE_NOCACHE`** (0x124, `dumps/ramdump_smmuw2_d7bf91b8_20261214_215609/ANALYSIS.md`) and **never write CBAR TYPE=0** (0x124, `dumps/ramdump_smmuw2b_d7bf91b8_20261214_221022/ANALYSIS.md`).
- After the GMU is released, never free or unmap its memory; only a reboot clears it.
- GX registers only with the GX GDSC on and `GFX_PWR_CLK_STATUS&3==0`.

## 10. What was proven

Moved to `GPU_BRINGUP.md`. Short form: GMU, HFI, CP and zap start from Windows; compute, Vulkan, drawing and a Direct3D 11 app give exact results; 1000 submits and 51 clients killed mid-job without a fault.

- The source of `drivers/garnet-gpu/` now also serves the miniport; its KMDF binary `2b1116bf…` (with the E1 readout) PASSED on the phone (G108, 2026-12-24). Source of `f586f6c7…`: `collect/2026-12-23-gpu-m2/source-f586f6c7.tar.xz`.

## 11. Open problems

1. WDDM: GPU interrupt (GSIV 332, never connected; the driver polls), GPU reset after a hang.
2. Power ownership: CX/MX/ICC votes without the APPS TCS.
3. Display: framebuffer ownership and recovery without blanking (R2); A710-vs-A740 differences.

## 12. Resume here

0. **First: the page fault that crashes Windows** (`GPU_WDDM.md` Hazards). With the D3D11 driver installed, normal programs trigger it within seconds. Two changes, one per build, in this order (user, 2026-12-24): CB4 SCTLR HUPCF=1; then 64 KiB aligned GPU addresses in Turnip. Steps: `collect/2026-12-24-wddm-a710/NEXT.md`. The display half waits for this.
1. **Desktop (now).** Two parts, both offline first:
   - D3D11 user-mode driver, phase 2 (`drivers/garnet-umd/`): runtime callbacks, shared surfaces, present; registered through the INF.
   - Full adapter (`drivers/garnet-wddm/`): render plus one display source. A flip copies to the UEFI framebuffer; no display register is touched; vertical sync comes from a timer. Shared layout: `struct gw_surface` in `garnet_wddm_abi.h`.
   - Order on the phone: user-mode driver on the render-only build, then the display half.
   - Not chosen: BasicDisplay plus render-only — does not accelerate DWM (INFERRED).
2. **Deferred (user, 2026-12-24):** GPU reset, after the desktop trial, `collect/2026-12-24-wddm-a710/RESET.md`. Other improvements: backlog in `collect/2026-12-24-improvements/`.
3. **KMDF driver** (`drivers/garnet-gpu/`, G108): regression and tests E1, E3a, E3b PASS (2026-12-24, `collect/2026-12-23-gpu-e1e3/README.md`): interrupt mask and status 0; CB4 is 32-bit LPAE (TCR `0x80800000`, CBA2R 0); driver window at `0xc0000000` works; writes below 512 KiB reach memory, not GMEM (UNKNOWN while a job draws through GMEM). Runners `tools/win/gpu_m2.ps1`, then `tools/win/gpu_client.ps1`. It replaced the DIAG pair `drivers/garnet-gmuboot` + `drivers/garnet-scm`.
4. GPU work toward the goal is approved in general (user, 2026-12-23); `AGENTS.md` prohibitions still apply. Standby loses the GPU until reboot.
