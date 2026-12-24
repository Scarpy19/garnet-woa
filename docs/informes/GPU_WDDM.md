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
- **Open: GPU hang of the desktop**, builds 24, 26, 27, 28; not seen in 30 and 31. Cause UNKNOWN: section below.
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

### Loads

Boot, hashes and evidence path of every load: the per-boot log. Tests: `collect/2026-12-24-wddm-a710/v<build>.tests/`.

| Build | Change | Result |
|---|---|---|
| inert, `none` 1–4 | rollback proof, then a driver that only logs | PASS after an unclean restart (cause UNKNOWN), a bugcheck 0x7E (handle, above) and a code 43 (registry value, above) |
| `a710` 1–6 | real GPU; 2: 0.5 ms wait timer; 3: performance data; 4: cached snooped allocations; 6: privileged internal buffers | PASS. 5 (real-time executor thread): no gain, dropped |
| 8, 11, 15 | D3D11 driver in the package; Start=4; faults logged | FAIL: problem 31 (8), page fault and bugcheck 0x7E (11, 15) |
| 18, 19 | CB4 SCTLR `0x127` (HUPCF 1); 64 KiB aligned mappings | PASS: 8 deliberate faults survived; then 0 faults |
| 20 | several surfaces in one present | PASS, explorer idle |
| 21 `91943144…` | GPU reset after a hang | PASS, full run: **render-only fallback** |
| 22, 23 `full` | first display loads | FAIL: code 43; black screen and bugcheck 0x7E |
| 24 `full` | the four display fixes above | PASS, first picture, right and fluid (user); later a GPU hang and 7 dwm crashes |
| 25 `full` `a993d9bc…` | Turnip stack fix | PASS, **last full run**: a deliberate hang costs one dwm restart, 0 dwm crashes |
| 26 `full` | GPU copies each frame, CPU copy as fallback | FAIL: 0 GPU copies (the wait was an absolute time in the past); one GPU hang |
| 27 `full` `82670431…` | that wait fixed; a hang saves the CP state (`HangFirst`, `HangLast`) | GPU copy works, picture right (user); FAIL: one GPU hang, reset OK |
| 28 `full` `6df07d35…` | early and late hang snapshots | hang reproduced within 10 s, reset OK (section below) |
| 29 `full` `4a773871…` | a page table change that waited 3 s for a stuck job contains the GPU first | not booted alone; its change runs in 30 and 31 |
| 30 `full` `83e814ce…`, Turnip `1707b59e…`, D3D11 `a9eb5993…` | 29, device-loss fixes, command buffer checksums, a wait before recording over a pending buffer | `desk.ps1` 14 min: no hang, no reset. Only the 5-dword autotune fence buffer changed (expected); it filled the journal |
| 31 `full`, .sys of 30, Turnip `b3a7abfe…` | no checksums; early reuse counted, not delayed | `desk.ps1` 8 min: no hang, no reset, 0 UNEXPECTED; 27404 GPU copies, mean 3.3 ms, 13 CPU copies |
| 32 `full` `e4c745e7…`, DLLs of 31 | static review fixes, job timing (off) | FAIL at step `idle`: 4 hangs in a row right after the install, all reset, Explorer and dwm crashed. The other steps, 8 min later in the same boot: PASS, old presentation model 5 of 5, deliberate hang recovered. **Installed** |
| 33 `full` `3590675f…`, Turnip `045ad222…`, D3D11 `d5d28862…` | crash fix, hang probe, EDID (`DisableEdid`=0) | built, not installed |

Never seen in a saved log: paging submits. They cannot carry GPU work with our caps (INFERRED, `collect/2026-12-24-paging-review/`). Not covered: several faults in one job (MULTI), many faults in a row, GPU fill/copy paging, preemption, a hang inside a draw, load at boot. Builds 26 to 31 had no full run (`go.sh` without `-d`); 32 did it in two parts.

### GPU hang of the desktop (open)

- Reproducer: `desk.ps1` (phone `C:\drivers\hang-repro`): two D3D11 windows while the desktop is minimized and restored. Build 28 hung within 10 s (one run, 39 min after boot). The same program off-screen: 20 min, no hang. 200 screen turns with build 25: no hang.
- OBSERVED (`v28.tests/hang-173808`; build 27 has the same shape): the CP stops where a shorter command stream ends inside a longer submitted one (IB `1060000`, 532 dwords, seam at `1ed`). What the CP fetched equals memory, and memory did not change between 1 and 3 s. INFERRED: the mix was there when it was fetched, not written after the hang.
- INFERRED: both streams are recordings of one command buffer. Candidates: memory reused before the job ended, a fence seen too early, a job run with the IB list of an earlier one.
- Builds 30 (14 min) and 31 (8 min) ran `desk.ps1` without a hang or a reset. Build 31 has neither checksums nor the wait, so those did not hide it there. No early reuse was logged in 31 (0 UNEXPECTED).
- **Not proven fixed.** The changes 30 and 31 share act only after a lost device or a 3 s wait, and neither was logged, so no known change explains the difference. Build 28 failed once, much later after boot (39 min; 30 and 31 were tested from 5 to 22 min), so its failure rate is UNKNOWN.
- **Back in 0.0.32.0** (`v32.tests/flicker`, analysis `collect/2026-12-25-hang-v32/`). OBSERVED: the GPU ran a recording with the length of another one. Last hang: 0x12b dwords submitted, ending in a CP_EVENT_WRITE without its payload; the dwm dump holds a valid 0x4ad dword recording at that address. First hang: the reverse, and memory changed after the fetch. No `UNEXPECTED` 7 or 8, although dwm submitted again after the first hang.
- INFERRED (moderate): Turnip records again because the monitored fence already looks done. Who signals it early is UNKNOWN. dwm has two contexts and the log does not tell them apart, so two pending jobs prove nothing.
- Probe in 0.0.33.0: a reset leaves a stamp in the command buffer and the 1 s snapshot reads it. `UNEXPECTED` d = reset although the fence said done; e = reset while the fence said pending; c = no matching stamp; b = not readable.
- Crashes after the resets (`collect/2026-12-25-umd-lost/`): DXVK used the null it gets when memory cannot be allocated on a lost device. dwm: from the dump; Explorer: INFERRED. Fixed in 0.0.33.0 (`drivers/garnet-umd/alloc.patch`), host test only.
- Without a proven fix it stays a known fault and the display features go on (user). If it returns: save the evidence before a restart; `UNEXPECTED` 7 = early reuse (meaning of 7 to 10: `collect/2026-12-24-ib-reuse/NOTES.md`; 8 to 10 need the checksums of build 30).
- Not chosen: Astra's `wait-before-publish.patch`: serializes everything and may hide the race. Its fuller `wait_idle` patch (`collect/2026-12-24-wait-idle/`): kept for memory damage. GBIF QSB values (KGSL writes `00071620`, we do not): secondary idea, untested.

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
