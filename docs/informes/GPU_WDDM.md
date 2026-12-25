# GPU — WDDM driver stack

Owner of the WDDM miniport, its user-mode clients and their results. State and next step: `GPU.md`. Runs are G109, 25H2, 2026-12-24/25, OBSERVED, WHEA 0, unless noted. `drivers/garnet-*` and `collect/` are private.

## Miniport (`drivers/garnet-wddm/`)

- WDDM 2.7, GpuMmu, 31-bit addresses, 4 KiB pages, one 3D node, one job at a time, polled. Bring-up shared with the KMDF driver: `drivers/garnet-gpu/hw_a710.c`.
- Variants: `none` touches no hardware and logs what dxgkrnl asks; `a710` drives the GPU, render-only; `full` = `a710` plus one display source. Host tests with mutants: `drivers/garnet-wddm/test.sh`.
- INF version = `0.0.<build>.0` from build 5 on (0.0.1.0 before).
- Design `collect/2026-12-23-wddm-exec/DESIGN.md`, review `CODE_REVIEW.md` beside it; gates `collect/2026-12-23-wddm-design/WDDM_DESIGN.md`; callbacks and caps `collect/2026-12-23-wddm-ddi/MATRIX.md`; startup reading `collect/2026-12-24-wddm-none/STATIC.md`.
- `SupportPerEngineTDR` stays 0, but `ResetEngine` must exist: for every hang dxgmms2 calls it without a NULL check (0x7E in builds 11 and 15). Ours returns STATUS_UNSUCCESSFUL; Windows then calls `ResetFromTimeout`, which resets the GX logic (`hw_recover`), and completes all pending work itself. Not chosen: per-engine reset, which would spare the other programs — it needs an exact aborted fence, else bugcheck 0x119.
- Not chosen: a rewrite after reading the reference drivers (2026-12-25; ours uses the Windows scheduler and memory manager directly, theirs a private escape). Not chosen: porting SharkyWoA's miniport — it writes the APPS TCS. BasicDisplay plus render-only as the end state — does not accelerate DWM (INFERRED).

### Hazards

- The service must be Start=3 until `AddDevice`: `dxgkrnl!DpiAddDevice` refuses any other value with c00000bb (problem 31). Our `AddDevice` then writes 4, so `a710` should never load by itself at a later boot.
- With the D3D11 driver installed our adapter is DXGI adapter 0: normal Windows programs use it at once. Do not load builds 11, 15 (page fault), 23 (below), 30 or 31 (a hostile local program can stop Windows through their diagnosis code, `check_ibs`; OBSERVED in code, `collect/2026-12-24-static-review/`).
- **Page faults, fixed in builds 18 and 19.** A clear through the resolve block (CCU) reads the whole 64 KiB block around its target; an unmapped part faults and, with CB4 SCTLR HUPCF 0, the job never ends: 0x7E (builds 11, 15). So map start and length in 64 KiB steps; HUPCF 1 keeps a faulting job alive. `dumps/ramdump_wddm15_f0e61a0a_20261224_033536/ANALYSIS.md`.
- `pfnPresent1` may bring several surfaces (DirectComposition): submit all, give only the last to `pfnPresentCb`. Refusing makes XAML programs create the device again without end (OBSERVED, build 19).
- **dwm compiles pipelines on a thread with a 128 KiB stack**: large local arrays in our user-mode DLLs kill the desktop (0xC00000FD, build 24). Largest Turnip frame since build 25: 15 KiB. `dumps/dwm_v24_20261224_1528/ANALYSIS.md`.
- The user-mode DLL cannot be replaced without a restart: Windows reads its path at adapter start and the installed file is locked (OBSERVED).
- Internal buffers are privileged pages since 2026-12-24 (`GG_PRIV`=3 in `hw_a710.c`): SQE `0x4c3`, ring `0x483`, scratch `0x403`, as KGSL. A client that reads them gets nothing and hangs its own job (KMDF, G108). `collect/2026-12-24-gpu-privilege/`.
- A hung job is reset in 2.4 to 3.4 s (OBSERVED, 4 hangs); every program loses its device, dwm and explorer recover by themselves. Windows stops on purpose after more than 5 resets in 60 s. Sleep would still lose the GPU (INFERRED): phone awake.
- After an unclean end the clock is wrong until the first network sync, and an armed `GarnetWddmRescue` may be refused (0x800710e0, OBSERVED): do not count on it. Arm it after the sync; delete it after a crash.
- One GPU bring-up per boot: a new build needs a restart. Never load the KMDF driver and the miniport in one boot.
- `PHYSICALADAPTERCAPS` must return `DxgkPhysicalAdapterHandle` = `DXGKRNL_INTERFACE.DeviceHandle`. NULL is bugcheck 0x7E in `dxgkrnl!DpiGetPnpRegistryKeyName` (`dumps/ramdump_wddmnone2_49ca26c9_20261224_004318/ANALYSIS.md`).
- **Display variant, rules learned from builds 22 and 23** (evidence `dumps/ramdump_wddm23_76bd4e84_20261224_142744/ANALYSIS.md`; fixed in build 24, PASS):
  - `UpdateMonitorLinkInfo` is mandatory; without it the start fails with event 549, code 43 (cause INFERRED).
  - A primary must not be `Cached`: VidMm refuses it, the mode is never set, black screen. The frame copy then reads uncached memory (cost below).
  - The segment must be `LocalBudgetGroup`. With only `NonLocalBudgetGroup` dxgmms2 divides by zero (0x7E) after a paging operation over 100 ms. Render-only build 21 has the same declaration, so the same risk (INFERRED; not seen).
  - `DxgkCbGetHandleData` returns NULL to a WDDM 2 driver: use `DxgkCbAcquireHandleData` and `DxgkCbReleaseHandleData`.
  - No registry flush inside a callback: it stalls paging. The log is saved once per second, so a crash can lose the last second.
- `HKLM\SYSTEM\CurrentControlSet\Control\GraphicsDrivers\DisableAutoAcpiPostDeivce`=1 (sic) is required while render-only. Without it dxgkrnl takes our ACPI adapter for the boot display (`DpiFdoDetectPostDevice`): event 549 `StartAdapter_PostDeviceIsRenderOnly`, code 43, black screen, Windows alive.
- The `wddm_client` binary older than the first `a710` load submitted arbitrary data: never run it on `a710`.
- Turnip is registered as the system Vulkan driver (`HKLM\SOFTWARE\Khronos\Vulkan\Drivers`): any Vulkan program may use it while the driver is loaded.

### State and limits

Every build, with hashes and evidence: the per-boot log. Render-only fallback: build 21 (`91943144…`). Tests: `drivers/garnet-wddm/phone/go.sh`.

- **Newest: 0.0.45.0** (`refresh` build, 2026-12-25, boot 04:28:00, OBSERVED): 0.0.41.0 plus 60/90/120 Hz. Full run still to do. Known defects, found by reading, not yet seen on the phone (0.0.41.0 shares them, INFERRED):
  - On release `StopAndRelease` returns TargetId `ffffffff` instead of the given target: Windows may lose the picture at a driver swap.
  - After a GPU reset the CPU frame copy can read primary pages that Windows has purged.
  - The D3D11 driver promises feature level 11_1 without forced sample count (Direct2D icons may be nearly transparent) and reads integer vertex inputs as float (wrong triangles). `collect/2026-12-25-refs/STACKS.md`.
- **Stable since 0.0.38.0, now 0.0.41.0** (2026-12-25, full run PASS with hard desktop use): desktop on our adapter, windows of both presentation models, recovery from a hung job, EDID, night light, brightness (`HW_TUNING.md`), panel off and on. The GPU copies each frame to the UEFI framebuffer (CPU copy as fallback).
- **Desktop hang, fixed in 0.0.35.0.** Windows signals the fence of dwm's jobs before the GPU has finished them (OBSERVED on 41 of 48 logged jobs, 0 of 103 of other programs; why: UNKNOWN), so Turnip recorded over a buffer in use. Now Turnip waits for a completion marker written by the GPU, and a job resubmitted after completion is not run again. Limit: if the marker never arrives and Windows reports no device loss, that program waits forever. `collect/2026-12-25-hang-fix/NOTES.md`.
- **60, 90 and 120 Hz chosen by Windows** (0.0.45.0, OBSERVED): three target modes, 60 the default; `CommitVidPn` switches the panel. Steady 120 Hz: median frame 8.31 ms, about 1 % late. Just after a change more frames are late, cause UNKNOWN. Design: `collect/2026-12-24-refresh/PLAN.md`. Test: `phone/hzset.ps1` (`HZ=2 go.sh -d`).
- **GPU read faults after a mode change** (0.0.44.0 and 0.0.45.0, OBSERVED): a job of dwm reads addresses of the old primary just unmapped; tolerated, reads only, picture good. The log stops at 64. Cause UNKNOWN; the kernel side unmaps in the right order, so our D3D11 driver or Turnip frees too early (INFERRED). `collect/2026-12-25-wddm-docs/REVIEW.md`.
- **Register both MPO flip DDIs, whatever the caps say.** Windows calls them without a NULL check, against its own documentation (OBSERVED): `SetVidPnSourceAddressWithMultiPlaneOverlay` at panel off (0xD1, 0.0.35.0), `...Overlay3` when a mode change destroys the primary (0x3B, 0.0.44.0).
  - Registering the 3 variant moves every ordinary flip to it (WDDM 2.2 and later, static): the flip must really happen there, and completion is VSync type `CRTC_VSYNC_WITH_MULTIPLANE_OVERLAY2` with the `PresentId` of the picture shown, not the address. A mode change still uses the old DDI.
  - A disabled plane: return success; report its `PresentId` if it is not 0; ID 0 (panel off, destroyed primary) must not replace the ID of a pending flip. Never return an error. The old picture stays for power-on; visibility and `CommitVidPn` make the screen black.
  - `dumps/ramdump_wddm35_adb5fd2c_20261225_013318/stk.txt`, `dumps/ramdump_wddm44_5083f6e8_20261225_040549/ANALYSIS.md`. The Adreno 740 driver does the same (`collect/2026-12-25-refs/KMD740.md`).
- **Checked against the Microsoft documentation** (2026-12-25): `collect/2026-12-25-wddm-docs/` (`REVIEW.md`: defects and the documented way for each planned feature; `DDI.md`: every DDI). Read it before touching a DDI or a cap.
- **EDID**: `QueryDeviceDescriptor` gives 128 bytes, `Garnet OLED`; registry `DisableEdid`=1 turns it off. Read registry defaults with the type in `DefaultType`, not in `Flags` (c0000024).
- **Night light**: `SetTargetGamma` and the path gamma ramp, applied by the copy shader (`colour.asm`), CPU code as fallback (`colour.c`); `ForceCpuCopy`=1 selects it. Mean copy 4.5 ms, longest 16.6 ms (OBSERVED, mixed desktop use). `HKLM\SOFTWARE\GarnetWddm\Copies` counts GPU and CPU copies.
- `UNEXPECTED` in the log: f = Windows' fence ahead of the GPU marker, harmless, logged at 1, 2, 4, 8...; 10 = completed job resubmitted, not run; 7 = command buffer reset before its job ended (its count was wrong before 0.0.35.0); at a hang: d = reset although the fence said done, e = reset while pending, c = no matching stamp, b = not readable (seen at the deliberate hang).
- Not covered: several faults in one job (MULTI), many faults in a row, GPU paging work (cannot occur with our caps, INFERRED), a hang inside a draw, load at boot.
- Not chosen: real-time executor thread — no gain (build 5). CPU-only frame copy — 8 ms, GPU 3.3 ms. Command buffer checksums — filled the log (build 30). `wait-before-publish.patch` — serializes everything, may hide the race.

### Facts learned

- dxgkrnl discards its own usage statistics when NODEPERFDATA or ADAPTERPERFDATA fails (`collect/2026-12-24-wddm-a710/PERF.md`, probe `kmtq.c`). We report 345 MHz: the clock we request, not a measurement. Temperature, power and fan are 0 = not measured.
- The GPU snoops CPU caches: MAIR index 1 write-back, inner shareable (`GW_CACHED`). The vendor DT marks the GPU SMMU `dma-coherent`; KGSL lists IOCOHERENT.
- CPU reads of GPU memory, slow core / fast core: uncached 142 / 1570 MB/s, cached 4900 / 6900.
- Display variant, copy of each 13 MB frame: GPU 3.3 to 3.5 ms (builds 27, 30, 31). The CPU copy, now only the fallback, took about 8 ms, half a core at 60 Hz (build 24, `phone/copycost.ps1`), and would take about 90 ms on a slow core (INFERRED).
- The log stops taking routine entries at 3840: a FLIP or SUBMIT count that no longer grows is not a hang.

D3D cube, cached (build 4) against uncached (build 3): D3D11 305 / 222 fps idle, 28 / 3 beside 8 busy threads; D3D12 335 / 285 (`collect/2026-12-24-fps/`). What remains under load is ordinary CPU competition with the program itself (INFERRED). Right after a restart Windows is busy: measure later.

## Clients

| Layer | State | Evidence |
|---|---|---|
| `wddm_client` (D3DKMT, compute fixture) | PASS; negative control on `none` fails as it must | `drivers/garnet-wddm/wddm_client.c` |
| Turnip over D3DKMT, `6ee8b9ba…` | PASS: compute, 303 exact triangles in sysmem, gmem, gmem with UBWC | `collect/2026-12-24-turnip-wddm/` |
| D3D11 per app: DXVK 3.2.1 | PASS, at most 1 level from WARP | `C:\drivers\garnet-d3d11-wddm\cube.ps1` |
| D3D12 per app: vkd3d-proton 3.2, unpatched | PASS, FL 11_1, SM 6.0. No FP64 shaders or timestamps; FL 12_0 blocked by sparse residency | `collect/2026-12-24-vkd3d/` |
| D3D11 user-mode driver, installed by the INF | On the system `d3d11.dll`, declares feature level 11_1: offscreen, shared, keyed mutex and window PASS; dwm, explorer and normal programs use it. Programs survive a GPU reset (0.0.35.0, 0.0.38.0) | `drivers/garnet-umd/`, `collect/2026-12-24-umd2/`; device loss `collect/2026-12-24-umd3/`, `collect/2026-12-25-umd-lost/README.md` |
| OpenGL per app: Zink on Turnip | `smoke` PASS (GL 3.2, exact pixels); `scene` draws its first picture, then crashes inside Mesa, cause UNKNOWN (0.0.45.0) | `collect/2026-12-25-opengl/NOTES.md` |

User-mode driver design: own glue + Triton (MIT) + DXVK (zlib) on Turnip, `collect/2026-12-23-wddm-umd/UMD.md`.

## Procedure

Install, rescue restart and rollback: `collect/2026-12-23-wddm-inf/ROLLBACK.md`. New build: restart into G109, then all steps from the PC: `bash drivers/garnet-wddm/phone/go.sh <package dir>` (`-n`: dry run, `-d`: first look at a display build). Frame rate: `phases.ps1`, `load.ps1` in `C:\drivers\garnet-fps`.
