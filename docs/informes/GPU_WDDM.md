# GPU — WDDM driver stack

OBSERVED unless marked otherwise: G109, Windows 11 25H2, 2026-12-24/25, WHEA 0. Evidence paths are private. See [display](GPU_DISPLAY.md), [clients](GPU_UMD.md) and [power](GPU_POWER.md). Read all relevant hazards before loading. Versions: [status](../STATUS.md).

## Miniport (`drivers/garnet-wddm/`)

- WDDM 2.7, GpuMmu, 31-bit addresses, 4 KiB pages, one 3D node, one job at a time, polled. Bring-up shared with the KMDF driver: `drivers/garnet-gpu/hw_a710.c`.
- Variants: `none` touches no hardware and logs what dxgkrnl asks; `a710` drives the GPU, render-only; `full` = `a710` plus one display source. Host tests with mutants: `drivers/garnet-wddm/test.sh`.
- INF version = `0.0.<build>.0` from build 5 on (0.0.1.0 before).
- Design `collect/gpu/wddm/2026-12-23-wddm-exec/DESIGN.md`, review `CODE_REVIEW.md` beside it; gates `collect/gpu/wddm/2026-12-23-wddm-design/WDDM_DESIGN.md`; callbacks and caps `collect/gpu/wddm/2026-12-23-wddm-ddi/MATRIX.md`; startup reading `collect/gpu/wddm/2026-12-24-wddm-none/STATIC.md`.
- `SupportPerEngineTDR` stays 0, but `ResetEngine` must exist: for every hang dxgmms2 calls it without a NULL check (0x7E in builds 11 and 15). Ours returns STATUS_UNSUCCESSFUL; Windows then calls `ResetFromTimeout`, which resets the GX logic (`hw_recover`), and completes all pending work itself. Not chosen: per-engine reset, which would spare the other programs — it needs an exact aborted fence, else bugcheck 0x119.
- Not chosen: a rewrite after reading the reference drivers (2026-12-25; ours uses the Windows scheduler and memory manager directly, theirs a private escape). Not chosen: porting SharkyWoA's miniport — it writes the APPS TCS. BasicDisplay plus render-only as the end state — does not accelerate DWM (INFERRED).

### Hazards

- The service must be Start=3 until `AddDevice`: `dxgkrnl!DpiAddDevice` refuses any other value with c00000bb (problem 31). It stays at 3, so PnP loads the driver at every boot; Start=4 before a restart keeps it unloaded. Never make the start depend on a registry flush: that early it fails (c000014d, problem 31, 0.0.47.0, OBSERVED).
- With the D3D11 driver installed our adapter is DXGI adapter 0: normal Windows programs use it at once. Do not load builds 11, 15 (page fault), 23 (`GPU_DISPLAY.md`), 30 or 31 (a hostile local program can stop Windows through their diagnosis code, `check_ibs`; OBSERVED in code, `collect/gpu/wddm/2026-12-24-static-review/`).
- **Unmapped 64 KiB tails, fixed in builds 18 and 19.** A clear through the resolve block (CCU) reads the whole 64 KiB block around its target; an unmapped part faults and, with CB4 SCTLR HUPCF 0, the job never ends: 0x7E (builds 11, 15). So map start and length in 64 KiB steps; HUPCF 1 keeps a faulting job alive. `dumps/ramdump_wddm15_f0e61a0a_20261224_033536/ANALYSIS.md`.
- Internal buffers are privileged pages since 2026-12-24 (`GG_PRIV`=3 in `hw_a710.c`): SQE `0x4c3`, ring `0x483`, scratch `0x403`, as KGSL. A client that reads them gets nothing and hangs its own job (KMDF, G108). `collect/gpu/wddm/2026-12-24-gpu-privilege/`.
- A hung job is reset in 2.4 to 3.4 s (OBSERVED, 4 hangs); every program loses its device, dwm and explorer recover by themselves. Windows stops on purpose after more than 5 resets in 60 s. Sleep would still lose the GPU (INFERRED): phone awake.
- After an unclean end the clock is wrong until the first network sync, and an armed `GarnetWddmRescue` may be refused (0x800710e0, OBSERVED): do not count on it. Arm it after the sync; delete it after a crash.
- Stop, start and update without a restart, from 0.0.51.0 (OBSERVED, over 40 cycles): the GMU and the GPU tables stay alive in RAM the UEFI already hides (`KEEP_PA` `0xb7000000`, 2 MB); the next start checks them read-only, resets the GPU and takes it over in about 1.5 s. A failed check refuses the start and leaves the basic display. Raise `KEEP_MAGIC` with any change of that layout. 0.0.49.0 and older: one bring-up per boot. A start puts back the refresh rate saved in Windows, not a temporary one.
- `PHYSICALADAPTERCAPS` must return `DxgkPhysicalAdapterHandle` = `DXGKRNL_INTERFACE.DeviceHandle`. NULL is bugcheck 0x7E in `dxgkrnl!DpiGetPnpRegistryKeyName` (`dumps/ramdump_wddmnone2_49ca26c9_20261224_004318/ANALYSIS.md`).
- `HKLM\SYSTEM\CurrentControlSet\Control\GraphicsDrivers\DisableAutoAcpiPostDeivce`=1 (sic) is required while render-only. Without it dxgkrnl takes our ACPI adapter for the boot display (`DpiFdoDetectPostDevice`): event 549 `StartAdapter_PostDeviceIsRenderOnly`, code 43, black screen, Windows alive.
- The `wddm_client` binary older than the first `a710` load submitted arbitrary data: never run it on `a710`.

- **Busy boot:** up to 0.0.64.0 the start gives up when the secure call is interrupted more than 64 times: code 43, basic display (OBSERVED once, 0.0.63.0, boot 2026-12-25 23:58:24). From 0.0.65.0 the limit is 2000; 0.0.69.0 also repeats a busy answer. Not proven by enough boots yet.

### State and limits

Render-only fallback: build 21 (`91943144…`). Tests: `drivers/garnet-wddm/phone/go.sh`.

- **Desktop hang, fixed in 0.0.35.0.** Windows signals the fence of dwm's jobs before the GPU has finished them (OBSERVED on 41 of 48 logged jobs, 0 of 103 of other programs; why: UNKNOWN), so Turnip recorded over a buffer in use. Now Turnip waits for a marker written by the GPU, and a completed job is not run again. Since 0.0.56.0 a job still open after 10 s is a lost device, not an endless wait. `collect/gpu/wddm/2026-12-25-hang-fix/NOTES.md`.
- **GPU read faults after a mode change** (0.0.44.0 to 0.0.60.0; fixed in 0.0.61.0, 10 of 10 rounds clean, OBSERVED): Windows rotates its kernel allocations with the swap chain buffers, so `pfnDeallocateCb(hRTResource)` frees what the buffer stands for NOW; our D3D11 driver assumed the one it was created with, read the dead buffer and freed its address again. INFERRED: the same late free caused the one GPU hang at a driver restart (0.0.57.0). `collect/gpu/wddm/2026-12-25-modechange-hang/`.
- **Checked against the Microsoft documentation** (2026-12-25): `collect/gpu/wddm/2026-12-25-wddm-docs/` (`REVIEW.md`: defects and the documented way for each planned feature; `DDI.md`: every DDI). Read it before touching either.
- `UNEXPECTED` in the log: f = Windows' fence ahead of the GPU marker, harmless, logged at 1, 2, 4, 8...; 10 = completed job resubmitted, not run; 7 = command buffer reset before its job ended (its count was wrong before 0.0.35.0); at a hang: d = reset although the fence said done, e = reset while pending, c = no matching stamp, b = not readable (seen at the deliberate hang).
- Not covered: several faults in one job (MULTI), many faults in a row, GPU paging work (cannot occur with our caps, INFERRED), a hang inside a draw.
- Not chosen: real-time executor thread — no gain (build 5). CPU-only frame copy — 8 ms, GPU 3.3 ms. Command buffer checksums — filled the log (build 30). `wait-before-publish.patch` — serializes everything, may hide the race.
- `wait_idle` (since 0.0.29.0): a job can start between sample and write; failed containment continues. Not chosen: `collect/gpu/wddm/2026-12-24-wait-idle/fix.patch` (bugcheck e0475702). UNKNOWN: CCU floor read mechanism outside resolve clears.
- Paging refusal risks 0x119 (`collect/gpu/wddm/2026-12-24-paging-review/`). Diagnosis hooks `UNEXPECTED` 7/8, `hw_peek`, `check` remain; remove before release.

### Facts learned

- The GPU snoops CPU caches: MAIR index 1 write-back, inner shareable (`GW_CACHED`). The vendor DT marks the GPU SMMU `dma-coherent`; KGSL lists IOCOHERENT.
- CPU reads of GPU memory, slow core / fast core: uncached 142 / 1570 MB/s, cached 4900 / 6900.
- One `SHOW_FAILED` line in the mode test is known: a picture freed during a mode change; the next one is fine (0.0.63.0, 0.0.68.0, 0.0.69.0).
- The log stops taking routine entries at 3840: a FLIP or SUBMIT count that no longer grows is not a hang.

## Procedure

Install, rescue restart and rollback: `collect/gpu/wddm/2026-12-23-wddm-inf/ROLLBACK.md`. New build: from the PC, live over 0.0.50.0 or later (older: service Start=4, then restart into G109): `drivers/garnet-wddm/phone/go.sh -q <package dir>` (quick), without `-q` the full run; `-n` dry run. A build under test is left at Start=4: the next boot shows the basic display. Any failure: first `phone/triage.sh <new dir>`. Frame rate: `phases.ps1`, `load.ps1` in `C:\drivers\garnet-fps`.

Decode a hang trace with `pm4.py` (`collect/gpu/wddm/2026-12-24-wddm-a710/`). Desktop hang reproducer: `collect/gpu/wddm/2026-12-24-hang-repro/desk.ps1 -Seconds 120`, hung v28 in 10 s.
