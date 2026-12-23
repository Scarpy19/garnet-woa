# GPU — state and next step

**State (2026-12-23):** Vulkan and one Direct3D 11 app run on the A710 in Windows 11 25H2 through our KMDF driver, Mesa Turnip and DXVK. The desktop is not accelerated (UEFI framebuffer + Microsoft Basic Display). A WDDM driver is written and never loaded.

**Goal (user, 2026-12-23):** accelerated desktop (DWM) and native DirectX, or the closest achievable. That needs the WDDM driver.

**Images:** G108 for the KMDF driver, G109 for the WDDM trial (`STATUS.md`). A loaded driver is not GPU function.

Read on demand: `GPU_BRINGUP.md` (evidence, SMMU contract, lessons), `GPU_FIRMWARE.md` (GMU/SQE/HFI formats).

## Routes

- **Active:** own WDDM 2.7 miniport on our bring-up, render-only first. `SharkyWoA/Adreno740-KMD` (AGPL) is a reference, never copied: `collect/2026-12-09-gpu-static/SHARKY_A740_KMD.md`.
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

- The source of `drivers/garnet-gpu/` now also serves the miniport; its KMDF binary has a new hash (`92112771…`) and has not run on the phone. Source of `f586f6c7…`: `collect/2026-12-23-gpu-m2/source-f586f6c7.tar.xz`.

## 11. Open problems

1. WDDM: whether Windows accepts the adapter, GPU interrupt (GSIV 332, never connected), GPU reset after a hang, process isolation.
2. Power ownership: CX/MX/ICC votes without the APPS TCS.
3. Display: framebuffer ownership and recovery without blanking (R2); A710-vs-A740 differences.

## 12. Resume here

1. **Bring-up:** `drivers/garnet-gpu/hw_a710.c` serves both drivers; it replaced the DIAG pair `drivers/garnet-gmuboot` + `drivers/garnet-scm`. GPU-SMMU contract (1a): `GPU_BRINGUP.md`. `sources/g85-clean` = G109.
2. **WDDM miniport** (`drivers/garnet-wddm/`, private; never loaded):
   - Two builds: `none` touches no hardware and logs what dxgkrnl asks (first load); `a710` drives the GPU.
   - Design: GpuMmu, 31-bit addresses, 4 KiB pages, one 3D node, one job at a time, polled. `collect/2026-12-23-wddm-exec/DESIGN.md`, gates `collect/2026-12-23-wddm-design/WDDM_DESIGN.md`; callbacks and caps `collect/2026-12-23-wddm-ddi/MATRIX.md`; code review `collect/2026-12-23-wddm-exec/CODE_REVIEW.md`.
   - Host tests PASS with 40 mutants caught; nothing proven on the device.
   - User-mode D3D11: own glue + Triton (MIT) + DXVK (zlib) on Turnip, not written. `collect/2026-12-23-wddm-umd/UMD.md`.
   - Not chosen: porting SharkyWoA's miniport — it writes the APPS TCS. BasicDisplay plus render-only as the end state — does not accelerate DWM (INFERRED).
   - **Hazards (INFERRED):** with `a710`, a hung or faulting job, or sleep, ends in a bugcheck (no GPU reset). Run only our own client and keep the phone awake.
3. **Next:** offline, write the clients for tests E1, E3a and E3b (`collect/2026-12-23-wddm-exec/DESIGN.md` section 10). Then on the phone, G108: regression of the new `garnetgpu.sys`, tests E1, E3a, E3b. Then G109: prove the rollback with the inert driver, then load `none`. Procedure: `collect/2026-12-23-wddm-inf/ROLLBACK.md`.
4. **Each GPU boot:** `tools/win/gpu_m2.ps1` (KMDF) brings the GPU up once, `tools/win/gpu_client.ps1` runs further clients; standby loses it until reboot. Never load the KMDF driver and the miniport in one boot. GPU work toward the goal is approved in general (user, 2026-12-23); `AGENTS.md` prohibitions still apply.
