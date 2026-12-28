# GPU: WDDM miniport

The kernel driver `drivers/garnet-wddm/`: what it is, what crashes it and how to recover. OBSERVED unless marked: G109, Windows 11 25H2, 2026-12-24 to 27, WHEA 0. Evidence paths are private. See also [display](GPU_DISPLAY.md), [clients](GPU_UMD.md), [power](GPU_POWER.md) and [versions](../STATUS.md).

**Read every hazard before loading the driver.**

## Design

- WDDM 2.7, GpuMmu, 31-bit addresses, 4 KiB pages, one 3D node, one job at a time, polled. It shares its bring-up with the KMDF driver: `drivers/garnet-gpu/hw_a710.c`.
- Variants: `none` touches no hardware and logs what dxgkrnl asks; `a710` drives the GPU, render-only; `full` adds one display source. Host tests with mutants: `drivers/garnet-wddm/test.sh`.
- **Read before touching a DDI:** `collect/gpu/wddm/2026-12-25-wddm-docs/` (`REVIEW.md`: defects and the documented way per feature; `DDI.md`: every DDI).
- Design `collect/gpu/wddm/2026-12-23-wddm-exec/DESIGN.md`, review `CODE_REVIEW.md` beside it; gates `collect/gpu/wddm/2026-12-23-wddm-design/WDDM_DESIGN.md`; callbacks and caps `collect/gpu/wddm/2026-12-23-wddm-ddi/MATRIX.md`; startup `collect/gpu/wddm/2026-12-24-wddm-none/STATIC.md`.
- Not chosen: a rewrite like the reference drivers — they use a private escape, ours the Windows scheduler and memory manager.
- Not chosen: SharkyWoA's miniport — writes the APPS TCS.
- Not chosen: BasicDisplay plus render-only — does not accelerate DWM (INFERRED).

## Hazards

### Start and restart

- The service must be Start=3 until `AddDevice`: `dxgkrnl!DpiAddDevice` refuses any other value with c00000bb (problem 31). At 3, PnP loads the driver at every boot; Start=4 before a restart keeps it unloaded.
- Never make the start depend on a registry flush: that early it fails (c000014d, problem 31).
- **Busy boot:** up to 0.0.64.0 the start gives up after 64 interrupted secure calls: code 43, basic display (seen once). The limit is 2000 from 0.0.65.0; 0.0.69.0 also repeats a busy answer. 3 good boots since; not proven.
- **Stop, start and update without a restart, from 0.0.51.0.** The GMU and the GPU tables stay alive in RAM the UEFI already hides (`KEEP_PA` `0xb7000000`, 2 MB). The next start checks them read-only, resets the GPU and takes it over in about 1.5 s. A failed check refuses the start and leaves the basic display. Raise `KEEP_MAGIC` with any change of that layout. Older builds: one bring-up per boot.
- `PHYSICALADAPTERCAPS` must return `DxgkPhysicalAdapterHandle` = `DXGKRNL_INTERFACE.DeviceHandle`. NULL is bugcheck 0x7E in `dxgkrnl!DpiGetPnpRegistryKeyName` (`dumps/ramdump_wddmnone2_49ca26c9_20261224_004318/ANALYSIS.md`).
- Render-only needs `HKLM\SYSTEM\CurrentControlSet\Control\GraphicsDrivers\DisableAutoAcpiPostDeivce`=1 (sic). Without it dxgkrnl takes our ACPI adapter for the boot display (`DpiFdoDetectPostDevice`): event 549 `StartAdapter_PostDeviceIsRenderOnly`, code 43, black screen, Windows alive.
- After an unclean end the clock is wrong until the first network sync, and `GarnetWddmRescue` may be refused (0x800710e0). Arm it after the sync; delete it after a crash.

### Builds and programs never to run

- Builds 11 and 15 (page fault), 23 (`GPU_DISPLAY.md`), 30 and 31 (a hostile local program can stop Windows through `check_ibs`; `collect/gpu/wddm/2026-12-24-static-review/`). Our adapter is DXGI adapter 0, so normal programs use it at once.
- A `wddm_client` binary older than the first `a710` load: it submits arbitrary data.

### Hangs, resets and memory

- `ResetEngine` must exist although `SupportPerEngineTDR` stays 0: dxgmms2 calls it for every hang without a NULL check (0x7E). Ours returns STATUS_UNSUCCESSFUL. Windows then calls `ResetFromTimeout`, which resets the GX logic (`hw_recover`), and completes all pending work itself.
- Not chosen: per-engine reset, which would spare the other programs — needs an exact aborted fence, else bugcheck 0x119.
- A hung job is reset in 2.4 to 3.4 s. Every program loses its device; dwm and explorer recover. Windows stops on purpose after more than 5 resets in 60 s. Sleep loses the GPU: keep the phone awake (`GPU.md`).
- **After a GPU hang, look at the small dump first** (from 0.0.85.0, OBSERVED): Windows writes `C:\Windows\LiveKernelReports\WATCHDOG\*.dmp` (0x117, about 310 KB) before the reset, also when 0x116 follows; later moved to `C:\ProgramData\Microsoft\Windows\WER\ReportQueue\Kernel_117_*`. It holds the hung job, its buffers and the last log entries: `drivers/garnet-wddm/phone/dbginfo.py`. Why a reset failed: `LogPrev` and `TracePrev`, the log and trace of the previous boot (`wddm_log.ps1` and `tools/win/gpu_reset_trace.ps1` with `-Previous`; simulated boot only). `collect/gpu/wddm/2026-12-28-fault-dump/`.
- **Map start and length in 64 KiB steps.** A clear through the resolve block (CCU) reads the whole 64 KiB block around its target. An unmapped part faults and, with CB4 SCTLR HUPCF 0, the job never ends; HUPCF 1 keeps it alive. UNKNOWN: how the CCU reads outside resolve clears. `dumps/ramdump_wddm15_f0e61a0a_20261224_033536/ANALYSIS.md`.
- Internal buffers are privileged pages (`GG_PRIV`=3 in `hw_a710.c`): SQE `0x4c3`, ring `0x483`, scratch `0x403`, as KGSL. A client that reads them gets nothing and hangs its own job. `collect/gpu/wddm/2026-12-24-gpu-privilege/`.
- **Windows signals the fence of dwm's jobs before the GPU finishes them** (41 of 48 logged jobs, 0 of 103 of other programs; why UNKNOWN). Turnip waits for a GPU marker instead, a completed job is not run again, and after 10 s an open job is a lost device. Without this the desktop hangs. `collect/gpu/wddm/2026-12-25-hang-fix/NOTES.md`.
- **`pfnDeallocateCb(hRTResource)` frees what the buffer stands for NOW**, not what it was created with: Windows rotates its kernel allocations with the swap chain buffers. Ignoring this gave GPU read faults after a mode change (fixed in 0.0.61.0). `collect/gpu/wddm/2026-12-25-modechange-hang/`.
- `wait_idle`: a job can start between sample and write; a failed containment continues. Not chosen: `collect/gpu/wddm/2026-12-24-wait-idle/fix.patch` — bugcheck e0475702.
- Refusing a paging operation risks 0x119 (`collect/gpu/wddm/2026-12-24-paging-review/`).

## Limits and facts

- Not covered: several faults in one job (MULTI), many faults in a row, a hang inside a draw, GPU paging work (cannot occur with our caps, INFERRED).
- The GPU snoops CPU caches: MAIR index 1 write-back, inner shareable (`GW_CACHED`). CPU reads of GPU memory, slow / fast core: uncached 142 / 1570 MB/s, cached 4900 / 6900.
- Remove before release: the diagnosis hooks `UNEXPECTED` 7/8, `hw_peek` and `check`.
- Not chosen: real-time executor thread — no gain.
- Not chosen: CPU-only frame copy — slower than the GPU (`GPU_DISPLAY.md`).
- Not chosen: command buffer checksums — filled the log.
- Not chosen: `wait-before-publish.patch` — may hide the race.

## Reading the log

The log stops taking routine entries at 3840: a FLIP or SUBMIT count that no longer grows is not a hang. Up to 0.0.74.0 a `SHOW_FAILED` right after `DISPLAY 9 0 0` is harmless: Windows hid the source during the copy and the driver refused it. From 0.0.75.0 only a failure while the source is visible is logged.

| `UNEXPECTED` | Meaning |
|---|---|
| f | Windows' fence ahead of the GPU marker: harmless, logged at 1, 2, 4, 8... |
| 7 | command buffer reset before its job ended |
| 10 | completed job submitted again, not run |
| d, e | at a hang: reset although the fence said done; reset while pending |
| c, b | at a hang: no matching stamp; stamp not readable |

## Procedure

- Install, rescue restart and rollback: `collect/gpu/wddm/2026-12-23-wddm-inf/ROLLBACK.md`. Render-only fallback: build 21 (`91943144…`).
- New build, from the PC and live: `drivers/garnet-wddm/phone/go.sh -q <package dir>` (quick), without `-q` the full run, `-n` dry run. Over a build older than 0.0.50.0: Start=4, then restart into G109.
- A build under test stays at Start=4: the next boot shows the basic display.
- Any failure: first `phone/triage.sh <new dir>`.
- Hang trace: `pm4.py` (`collect/gpu/wddm/2026-12-24-wddm-a710/`). Reproducer: `collect/gpu/wddm/2026-12-24-hang-repro/desk.ps1 -Seconds 120`. Frame rate: `phases.ps1`, `load.ps1` in `C:\drivers\garnet-fps`.
