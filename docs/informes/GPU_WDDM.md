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
- After a GPU reset some programs crashed in our D3D11 driver (c0000005 at `+0x962a8` WidgetBoard, dump read; `+0x651ec` TextInputHost, INFERRED the same): an exception between two halves of a flush left a null command chunk. Fixed in the DLL of builds 30 and 31, host tests PASS; **not exercised on the phone**, no reset happened since. `collect/2026-12-24-umd3/NOTES.md`.
- **Open: GPU hang of the desktop**, builds 24, 26, 27, 28; not seen in 30 and 31. Cause UNKNOWN: section below.
- The user-mode DLL cannot be replaced without a restart: Windows reads its path at adapter start and the installed file is locked (OBSERVED).
- Internal buffers are privileged pages since 2026-12-24 (`GG_PRIV`=3 in `hw_a710.c`): SQE `0x4c3`, ring `0x483`, scratch `0x403`, as KGSL. A client that reads them gets nothing and hangs its own job (KMDF, G108). `collect/2026-12-24-gpu-privilege/`.
- A hung job is reset in 2.4 to 3.4 s (OBSERVED, 4 hangs); every program loses its device, dwm and explorer recover by themselves. Windows stops on purpose after more than 5 resets in 60 s. Sleep would still lose the GPU (INFERRED): phone awake.
- After an unclean end the clock starts at the time of the crash and jumps at the first network sync. An armed `GarnetWddmRescue` then becomes due: on 2026-12-24 Windows refused to run it (0x800710e0), do not count on it. Before arming, wait for the sync; after a crash, delete the task.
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

| Build | Boot | Change | Result |
|---|---|---|---|
| inert | before `none` | rollback proof | PASS, `collect/2026-12-24-wddm-inert/` |
| `none` 1–4 | | first loads | 1, 2 bugcheck 0x7E (handle above); 3 code 43 (registry value above); 4 PASS, also at boot. `collect/2026-12-24-wddm-none/` |
| `a710` 1 `01ec4eac…` | 01:16:57 | real GPU | PASS, 1100 exact compute jobs. `collect/2026-12-24-wddm-a710/` |
| 2 `4a34afdb…` | 01:40:41 | 0.5 ms wait timer instead of 15.6 ms ticks | PASS, D3D11 cube 33 to 200+ fps |
| 3 `1879116f…` | 01:50:48 | NODEPERFDATA, ADAPTERPERFDATA answered | PASS |
| 4 `33ee7ae4…` | 02:11:07 | cached allocations the GPU snoops | PASS, table below |
| 5 `b5a219f4…` | 02:19:33 | real-time executor thread | PASS, no gain: dropped |
| 6 `0e55e5e3…` | 02:47:01 | internal buffers privileged | PASS |
| 8 `cf218a2c…` | 03:03:10 | service set to Start=4 in `DriverEntry`; D3D11 driver in the package | FAIL, problem 31 (above). `v8.tests/` |
| 11 `534a6690…` | same | Start=4 in `AddDevice` | PASS, also a normal D3D11 program; then bugcheck 0x7E (above). `v11.tests/` |
| 15 `f0e61a0a…` | 03:32:21 | client page faults tolerated and logged | FAIL, bugcheck 0x7E before our first job: same fault, same lost end marker (above). `v15.tests/` |
| 18 `37921ac7…` | 11:34:19 | CB4 SCTLR 0x127 (HUPCF 1); a lost job is contained before its pages are released | PASS, kernel driver only: 8 deliberate faults, later jobs exact. `v18.tests/live-k/` |
| 18 | 11:39:49 | same, D3D11 driver installed | PASS; fault count UNKNOWN (log not saved); XAML programs redraw without end |
| 19 `ca5e60e0…` | 12:03:02 | Turnip maps at 64 KiB addresses, 64 KiB lengths; log saved every second | PASS, 0 faults; explorer still 14.2 s of CPU in 15 s. `v19.tests/` |
| 20 `ca5e60e0…` | 12:44:22 | D3D11 driver accepts several surfaces in one present | PASS, 0 faults, explorer idle. `v20.tests/` |
| 21 `91943144…` | 13:43:46 | GPU reset after a hang | PASS, kernel driver only: 3 hangs recovered, exact jobs after each. `v21.tests/live-k/` |
| 21 | 13:50:06 | same, D3D11 driver installed | PASS, then 1 hang with the desktop on our GPU: recovered. `v21.tests/live/` |
| 22 `full` `1bbf7370…` | 14:08:59 | first display load | FAIL, code 43; BasicDisplay took the screen back. `v22.tests/live-d/` |
| 23 `full` `76bd4e84…` | 14:21:09 | `UpdateMonitorLinkInfo` | FAIL: adapter starts, black screen, bugcheck 0x7E |
| 24 `full` `6de6d59f…` | 14:50:47 | the four fixes above | PASS: first picture on our adapter, right and fluid (user); dwm and explorer on our driver, no SHOW_FAILED. `v24.tests/live-d/`. Then **FAIL** 34 min after boot: a GPU hang (cause UNKNOWN), reset OK, but the new dwm crashed 7 times before one stayed (below) |
| 25 `full` `a993d9bc…`, Turnip `47bcea2c…` | 15:37:24 | Turnip stack fix; first reset of the boot and IB position kept; mode questions no longer fill the log | PASS, full run, 0 faults: after a deliberate hang one new dwm, 0 dwm crashes. 200 screen turns without a hang. TextInputHost and WidgetBoard crashed in our D3D11 driver 1 s after the hang. `v25.tests/` |
| 26 `full` `115fc3f2…`, Turnip `47bcea2c…` | 16:18:29 | GPU copies each frame into the framebuffer, CPU copy as fallback; `wddm_log.ps1` counts both | FAIL: no GPU copy at all, all 354 fell back to the CPU (the wait was an absolute time in the past). Also one GPU hang in a desktop job, reset OK, 0 dwm crashes: the CP waits at the end of a dwm job whose IBs were all fetched. `v26.tests/reset1/` |
| 27 `full` `82670431…`, Turnip `47bcea2c…` | 16:34:20 | Wait of one tick fixed; a hang now saves the CP state and the last command words (`HangFirst`, `HangLast`) | GPU copy works: 939 frames, mean 3.5 ms (CPU 8 ms), 0 faults, picture right and as fluid as before (user). FAIL: a GPU hang in a dwm job 4 min after the start, reset OK, desktop back, 0 dwm crashes, WHEA 0. `v27.tests/reset1/` |
| 28 `full` `6df07d35…`, Turnip `47bcea2c…` | boot 16:58:58, loaded | Hang evidence only: a snapshot after 1 s and one at the reset, the command queue as fetched, identity of the job | WHEA 0; hang reproduced within 10 s with two windows being minimized; the GPU reads a command list that holds a shorter one on top (OBSERVED), probably reused too early (INFERRED) |
| 29 `full` `4a773871…`, Turnip `47bcea2c…` | not booted alone (its .sys change runs in 30, 31) | A page table change that waited 3 s for a stuck job first contains the GPU; before, it changed pages the job could still use | host tests PASS |
| 30 `full` `83e814ce…`, Turnip `1707b59e…`, D3D11 `a9eb5993…` | boot 18:07:36 | Diagnosis: checksum of every command buffer at submit, before the start and after the end; Turnip waits before it records over a pending one. Also 29 and the device-loss fixes of the D3D11 driver | `desk.ps1` 14 min (28 hung within 10 s, one run): no hang, no reset, WHEA 0. Only the 5-dword autotune fence buffer changed (expected); it filled the journal, so later notes are lost. Section below |
| 31 `full` `83e814ce…` (same .sys as 30), Turnip `b3a7abfe…`, D3D11 `a9eb5993…` | boot 18:35:34 | As 30 without checksums; a command buffer recorded over a pending one is counted, not delayed | `desk.ps1` 2 x 4 min: no hang, no reset, 0 UNEXPECTED, dwm never restarted, WHEA 0; 27404 GPU copies, mean 3.3 ms, 13 CPU copies. **Installed now.** `v31.tests/` |

Not covered: several faults in one job (MULTI), many faults in a row, GPU fill/copy paging, preemption, a hang inside a draw, load at boot. Builds 28 to 31 had no full run (`go.sh` without `-d`).

### GPU hang of the desktop (open)

- Reproducer: `desk.ps1` (phone `C:\drivers\hang-repro`): two D3D11 windows while the desktop is minimized and restored. Build 28 hung within 10 s (one run, 39 min after boot). The same program off-screen: 20 min, no hang. 200 screen turns with build 25: no hang.
- OBSERVED (`v28.tests/hang-173808`; build 27 has the same shape): the CP stops where a shorter command stream ends inside a longer submitted one (IB `1060000`, 532 dwords, seam at `1ed`). What the CP fetched equals memory, and memory did not change between 1 and 3 s. So the mix was there when it was fetched, not written after the hang.
- INFERRED: both streams are recordings of one command buffer. Candidates: memory reused before the job ended, a fence seen too early, a job run with the IB list of an earlier one.
- Builds 30 (14 min) and 31 (8 min) ran `desk.ps1` without a hang or a reset. Build 31 has neither checksums nor the wait, so those did not hide it there. No early reuse was logged in 31 (0 UNEXPECTED).
- **Not proven fixed.** The changes 30 and 31 share act only after a lost device or a 3 s wait, and neither was logged, so no known change explains the difference. Build 28 failed once, much later after boot (39 min; 30 and 31 were tested from 5 to 22 min), so its failure rate is UNKNOWN.
- Not blocking now, so not pursued (user rule, `AGENTS.md`). If it returns: save the evidence before a restart; `UNEXPECTED` 7 = early reuse (meaning of 7 to 10: `collect/2026-12-24-ib-reuse/NOTES.md`; 8 to 10 need the checksums of build 30).
- Not chosen: Astra's `wait-before-publish.patch`: serializes everything and may hide the race. Its fuller `wait_idle` patch (`collect/2026-12-24-wait-idle/`): kept for memory damage. GBIF QSB values (KGSL writes `00071620`, we do not): secondary idea, untested.

### Facts learned

- dxgkrnl discards its own usage statistics when NODEPERFDATA or ADAPTERPERFDATA fails (`collect/2026-12-24-wddm-a710/PERF.md`, probe `kmtq.c`). We report 345 MHz: the clock we request, not a measurement. Temperature, power and fan are 0 = not measured.
- The GPU snoops CPU caches: MAIR index 1 write-back, inner shareable (`GW_CACHED`). The vendor DT marks the GPU SMMU `dma-coherent`; KGSL lists IOCOHERENT.
- Presenting copies every frame with the CPU. Reads of GPU memory, slow core / fast core: uncached 142 / 1570 MB/s, cached 4900 / 6900.

- Display variant: the CPU copies each 13 MB frame to the framebuffer. A window at 60 Hz (300 presents in 4.9 s, 3 runs) costs 0.48 to 0.50 of a core in one System thread, about 8 ms per frame; the idle desktop 0.02 of a core (OBSERVED, `phone/copycost.ps1`, `v24.tests/copycost.txt`). That this thread is our copy is INFERRED (start address beside our log thread, load follows the presents). Matches the uncached fast-core rate above; on a slow core a frame would take about 90 ms (INFERRED), so expect stutter under CPU load until the GPU does the copy.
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
| Same, phase 2, `c41fe053…` + Turnip `58f2badd…` | `umd_test` and `umd_rt_test private` PASS on build 6 (test program plays the runtime: device, clear, triangle, 200 frames, 0 callbacks from foreign threads; the first build `aa5ae4cb…` made 671). Direct load | `collect/2026-12-24-umd2/live2/` |
| Same, installed by the INF, `4a9dbd5e…` | On the system `d3d11.dll`, feature level 11_1: offscreen, shared, keyed mutex PASS; window 300 presents in 4.9 s PASS once, crash at the second run (above) | `collect/2026-12-24-wddm-a710/v11.tests/` |

User-mode driver design: own glue + Triton (MIT) + DXVK (zlib) on Turnip, `collect/2026-12-23-wddm-umd/UMD.md`.

## Procedure

Install, rescue restart and rollback: `collect/2026-12-23-wddm-inf/ROLLBACK.md`. New build: restart into G109, then on the phone in `C:\drivers\garnet-wddm-a710`: `swap.ps1` (old package out), `run.ps1` (load, NOP, compute), `stress.ps1`; then `C:\drivers\garnet-turnip-wddm\run.ps1`. All steps from the PC, any build: `bash drivers/garnet-wddm/phone/go.sh <package dir>` (`-n`: dry run). Frame rate: `phases.ps1`, `load.ps1` in `C:\drivers\garnet-fps`.
