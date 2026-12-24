# GPU — WDDM driver stack

Owner of the WDDM miniport, its user-mode clients and their results. State and next step: `GPU.md`. Runs are G109, 25H2, 2026-12-24, OBSERVED, WHEA 0, unless noted. `drivers/garnet-*` and `collect/` are private.

## Miniport (`drivers/garnet-wddm/`)

- WDDM 2.7, GpuMmu, 31-bit addresses, 4 KiB pages, one 3D node, one job at a time, polled. Bring-up shared with the KMDF driver: `drivers/garnet-gpu/hw_a710.c`.
- Variants: `none` touches no hardware and logs what dxgkrnl asks; `a710` drives the GPU, render-only; `full` = `a710` plus one display source. Host tests with mutants: `drivers/garnet-wddm/test.sh`.
- INF version = `0.0.<build>.0` from build 5 on (0.0.1.0 before).
- Design `collect/2026-12-23-wddm-exec/DESIGN.md`, review `CODE_REVIEW.md` beside it; gates `collect/2026-12-23-wddm-design/WDDM_DESIGN.md`; callbacks and caps `collect/2026-12-23-wddm-ddi/MATRIX.md`; startup reading `collect/2026-12-24-wddm-none/STATIC.md`.
- `SupportPerEngineTDR` stays 0, but `ResetEngine` must exist: for every hang dxgmms2 calls it without a NULL check (0x7E in builds 11 and 15). Ours returns STATUS_UNSUCCESSFUL; Windows then calls `ResetFromTimeout`, which resets the GX logic (`hw_recover`), and completes all pending work itself. Not chosen: per-engine reset, which would spare the other programs — it needs an exact aborted fence, else bugcheck 0x119.
- Not chosen: porting SharkyWoA's miniport — it writes the APPS TCS. BasicDisplay plus render-only as the end state — does not accelerate DWM (INFERRED).

### Hazards

- The service must be Start=3 until `AddDevice`: `dxgkrnl!DpiAddDevice` refuses any other value with c00000bb (problem 31). Our `AddDevice` then writes 4, so `a710` should never load by itself at a later boot.
- With the D3D11 driver installed our adapter is DXGI adapter 0: normal Windows programs use it at once. Do not load builds 11 or 15 (page fault) or 23 (below).
- **Page faults, fixed in builds 18 and 19.** A clear through the resolve block (CCU) reads the whole 64 KiB block around its target (OBSERVED, `fault_client.c`). An unmapped part faults, and with CB4 SCTLR HUPCF 0 the SMMU drops the rest of the job, end marker included: bugcheck 0x7E (builds 11, 15). So map start and length in 64 KiB steps; HUPCF 1 keeps the job alive if a fault still happens. `dumps/ramdump_wddm15_f0e61a0a_20261224_033536/ANALYSIS.md`.
- `pfnPresent1` may bring several surfaces (DirectComposition): submit all, give only the last to `pfnPresentCb`. Refusing makes XAML programs create the device again without end (OBSERVED, build 19).
- **dwm compiles pipelines on a thread with a 128 KiB stack**: large local arrays in our user-mode DLLs kill the desktop (0xC00000FD in `__chkstk`, build 24). Fixed in Turnip for build 25; the largest frame is now 15 KiB (was 71). `dumps/dwm_v24_20261224_1528/ANALYSIS.md`.
- After a GPU reset some programs crashed in our D3D11 driver (c0000005 at `+0x962a8` WidgetBoard, dump `dumps/app_v27_20261224_1638/`; `+0x651ec` TextInputHost, INFERRED the same): an exception between two halves of a flush left a null command chunk. Fixed in the DLL of builds 30 and 31, host tests PASS; **not exercised on the phone**, no reset happened since. `collect/2026-12-24-umd3/NOTES.md`.
- **Builds 30 and 31 carry diagnosis code that a hostile local program can use to stop Windows** (`check_ibs` in `kmd.c`: unbounded work on the executor thread, then bugcheck 0x116; OBSERVED in code, duration INFERRED, never run). Our own user-mode driver does not trigger it in build 31. Fixed in 0.0.32.0: `collect/2026-12-24-static-review/`.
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

- Works: desktop on our adapter, the GPU copies each frame to the UEFI framebuffer (CPU copy as fallback), windows of both presentation models, recovery from a hung job.
- **Open: GPU hang of the desktop**, intermittent, recovered by a reset; builds 24, 26 to 28 and 32. OBSERVED: the GPU runs a recording with the length of another one. INFERRED: Turnip records again over a command buffer whose fence looks done too early; who signals it is UNKNOWN. No build is stable with it. Analysis: `collect/2026-12-25-hang-v32/`. If it returns: save the evidence before a restart.
- `UNEXPECTED` in the log: 7 = command buffer reset before its job ended; from build 33, at a hang: d = reset although the fence said done, e = reset while pending, c = no matching stamp, b = not readable.
- Not covered: several faults in one job (MULTI), many faults in a row, GPU paging work (cannot occur with our caps, INFERRED), a hang inside a draw, load at boot.
- Discarded: real-time executor thread (no gain); CPU-only frame copy (8 ms, GPU 3.3 ms); command buffer checksums (filled the log); `wait-before-publish.patch` (serializes everything, may hide the race). Untested idea: GBIF QSB values as KGSL writes them (`00071620`).

### Facts learned

- dxgkrnl discards its own usage statistics when NODEPERFDATA or ADAPTERPERFDATA fails (`collect/2026-12-24-wddm-a710/PERF.md`, probe `kmtq.c`). We report 345 MHz: the clock we request, not a measurement. Temperature, power and fan are 0 = not measured.
- The GPU snoops CPU caches: MAIR index 1 write-back, inner shareable (`GW_CACHED`). The vendor DT marks the GPU SMMU `dma-coherent`; KGSL lists IOCOHERENT.
- CPU reads of GPU memory, slow core / fast core: uncached 142 / 1570 MB/s, cached 4900 / 6900.
- Display variant, copy of each 13 MB frame: GPU 3.3 to 3.5 ms (builds 27, 30, 31). The CPU copy, now only the fallback, took about 8 ms, half a core at 60 Hz (build 24, `phone/copycost.ps1`), and would take about 90 ms on a slow core (INFERRED).
- The log stops taking routine entries at 3840: a FLIP or SUBMIT count that no longer grows is not a hang.

| D3D cube, fps (`collect/2026-12-24-fps/`) | Build 3, uncached | Build 4, cached |
|---|---|---|
| D3D11, Windows idle | 222 | 305 |
| D3D12, Windows idle | 285 | 335 |
| D3D11 on the slow cores | 51 | 258 |
| D3D11 beside 4 busy threads | 44 | 161 |
| D3D11 beside 8 busy threads | 3 | 28 |

What remains under load is ordinary CPU competition with the program itself (INFERRED). Right after a restart Windows is busy: measure later.

## Clients

| Layer | State | Evidence |
|---|---|---|
| `wddm_client` (D3DKMT, compute fixture) | PASS; negative control on `none` fails as it must | `drivers/garnet-wddm/wddm_client.c` |
| Turnip over D3DKMT, `6ee8b9ba…` | PASS: compute, 303 exact triangles in sysmem, gmem, gmem with UBWC | `collect/2026-12-24-turnip-wddm/` |
| D3D11 per app: DXVK 3.2.1 | PASS, at most 1 level from WARP | `C:\drivers\garnet-d3d11-wddm\cube.ps1` |
| D3D12 per app: vkd3d-proton 3.2, unpatched | PASS, FL 11_1, SM 6.0. No FP64 shaders or timestamps; FL 12_0 blocked by sparse residency | `collect/2026-12-24-vkd3d/` |
| D3D11 user-mode driver, phase 1 | PASS loaded directly, not registered: device, clear, triangle exact | `drivers/garnet-umd/`, `collect/2026-12-24-umd/` |
| Same, installed by the INF | On the system `d3d11.dll`, feature level 11_1: offscreen, shared, keyed mutex and window PASS; dwm, explorer and normal programs use it (full runs of builds 20, 21, 25) | `drivers/garnet-umd/`, `collect/2026-12-24-umd2/`; device-loss fixes `collect/2026-12-24-umd3/` |

User-mode driver design: own glue + Triton (MIT) + DXVK (zlib) on Turnip, `collect/2026-12-23-wddm-umd/UMD.md`.

## Procedure

Install, rescue restart and rollback: `collect/2026-12-23-wddm-inf/ROLLBACK.md`. New build: restart into G109, then all steps from the PC: `bash drivers/garnet-wddm/phone/go.sh <package dir>` (`-n`: dry run, `-d`: first look at a display build). Frame rate: `phases.ps1`, `load.ps1` in `C:\drivers\garnet-fps`.
