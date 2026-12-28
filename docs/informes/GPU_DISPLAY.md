# Display, refresh and brightness

The display half of our miniport: contracts with Windows, refresh, picture and brightness. OBSERVED unless marked: G109, from 0.0.100.0 G112, Windows 11 25H2, 2026-12-24 to 28, WHEA 0. Evidence paths are private; build history is in the per-boot log.

Read [miniport hazards and rollback](GPU_WDDM.md) first. Screen recovery: `collect/gpu/display/2026-12-24-wddm-display/INSTALL_FULL.md`. Shared layout: `struct gw_surface` in `garnet_wddm_abi.h`.

At native size the pipe shows dwm's own buffers; otherwise the GPU copies. VSync comes from the display interrupt on image G112 (from 0.0.100.0), with a software timer always behind it; on G109 the timer alone.

## Contracts with Windows

- `UpdateMonitorLinkInfo` is mandatory. Without it the start fails: event 549, code 43 (cause INFERRED).
- A primary must not be `Cached`. VidMm refuses it, the mode is never set and the screen stays black.
- The segment must be `LocalBudgetGroup`. With only `NonLocalBudgetGroup` dxgmms2 divides by zero (0x7E) after a paging operation over 100 ms. Render-only build 21 has that declaration, so the same risk (INFERRED).
- `DxgkCbGetHandleData` returns NULL to a WDDM 2 driver. Use `DxgkCbAcquireHandleData` and `DxgkCbReleaseHandleData`.
- Never flush the registry inside a callback (it stalls paging) or on the display thread: without VSync for 2 s Windows resets the GPU. OBSERVED once, first cold boot of 0.0.74.0: TDR 0x117 with no GPU job pending, while the real flip started. INFERRED cause: a slow flush there, removed in 0.0.77.0. The log is saved once per second, so a crash can lose the last second.
- Read registry defaults with the type in `DefaultType`, not in `Flags` (c0000024).
- No CPU frame copy may run between a GPU reset and its end.

Evidence of the first four: `dumps/ramdump_wddm23_76bd4e84_20261224_142744/ANALYSIS.md`.

### Flips: register both MPO DDIs, whatever the caps say

Windows calls them without a NULL check, against its own documentation: `SetVidPnSourceAddressWithMultiPlaneOverlay` at panel off (0xD1), `...Overlay3` when a mode change destroys the primary (0x3B).

- With the 3 variant registered, every ordinary flip goes to it, so the flip must really happen there. A mode change still uses the old DDI.
- Completion is VSync type `CRTC_VSYNC_WITH_MULTIPLANE_OVERLAY2` with the `PresentId` of the picture shown, not its address.
- For a disabled plane return success, never an error. Report its `PresentId` if it is not 0. ID 0 (panel off, destroyed primary) must not replace the ID of a pending flip.
- Keep the old picture for power-on. Visibility and `CommitVidPn` make the screen black.
- Evidence: `dumps/ramdump_wddm35_adb5fd2c_20261225_013318/stk.txt`, `dumps/ramdump_wddm44_5083f6e8_20261225_040549/ANALYSIS.md`. The Adreno 740 driver does the same (`collect/gpu/references/2026-12-25-refs/KMD740.md`).

## Refresh and composition

- **60, 90 and 120 Hz** are three target modes, 60 the default. `CommitVidPn` switches the panel, and Windows keeps the choice across restarts. Design `collect/gpu/display/2026-12-24-refresh/PLAN.md`; test `phone/hzset.ps1` (`HZ=2 go.sh -d`).
- **One composition per refresh, from 0.0.73.0** (`flip-pipeline`): Windows hears of a flip at the tick, one refresh before the picture. dwm presents every 16.68, 11.10 and 8.35 ms at 60, 90 and 120 Hz.
- **Hazard:** reporting a flip only after the copy and the next latch halves the rate, as up to 0.0.72.0. `collect/gpu/wddm/2026-12-27-cadence/README.md`.
- After a fallback, Windows and the panel may differ in rate. `refresh_agent.ps1` (60 Hz) is untested.

## Picture

- **No copy at native size (from 0.0.95.0):** when Windows maps a primary of dwm, the driver writes the pages of its own contiguous buffer into the page table, and the pipe reads that buffer. Three buffers below 4 GB, about 40 MB. Lower sizes, a colour ramp, primaries of Windows itself and the first minute after a start keep the copy below. `collect/gpu/display/2026-12-26-zero-copy/redirect-pc/REDIRECT.md`.
- **Hazard, telling Windows late:** with direct scanout, a picture reported only once shown leaves dwm about 6.8 ms and drops refreshes (0.0.94.0; seen in the 95th percentile, not the median). Report one refresh early while dwm's three primaries rotate and the next one is not on the screen.
- **Hazard, unfinished picture:** Windows can signal a job of dwm before the GPU ends it. The driver waits for the jobs queued before the flip.
- **Copy of a 13 MB frame:** 3.3 to 3.5 ms on the GPU; longest 16.6 ms in mixed desktop use. Fallback on the CPU: about 8 ms (`phone/copycost.ps1`), about 90 ms on a slow core (INFERRED). `ForceCpuCopy`=1 selects it; `HKLM\SOFTWARE\GarnetWddm\Copies` counts both.
- **When it copies:** job completion requests a copy at the next refresh. From 0.0.90.0, unflagged progress jobs from the 256th on skip it if the signal was not early and the process has no open primary; rechecked at completion. OBSERVED, off-screen load, one run each: 120.7 copies/s before, 4.75 after. UNKNOWN: a program that writes a primary without opening it (old picture until the next refresh). `collect/gpu/power/2026-12-28-v90-offscreen/README.md`.
- **Lower sizes:** 1080x2400 and 720x1600 at every rate, stretched by the copy; touch stays aligned. `collect/gpu/display/2026-12-25-scaled/NOTES.md`.
- **Under load:** the display thread (from 0.0.99.0) and the GPU job thread (0.0.103.0, Testing) need priority 16. OBSERVED with busy processors, shown of 298: 258 before, 282 after, 276 at rest. Priority shows no gain at rest. A memory load still halves the rate: dwm runs the same code about 5 times slower and waits for nothing; INFERRED slow memory, DDR clock UNKNOWN. `collect/gpu/display/2026-12-28-loads/README.md`, `collect/gpu/display/2026-12-28-load-trace/README.md`. Off-screen GPU load: 23 % less on 0.0.90.0 (`collect/gpu/wddm/2026-12-28-v90-latency/`), not repeated since.
- **Night light:** does nothing on 0.0.95.0: Windows sends only the default ramp (OBSERVED, cause and first version UNKNOWN, parked by the user). Code: `SetTargetGamma`, applied by the copy shader (`colour.asm`; CPU `colour.c`).
- **EDID:** `QueryDeviceDescriptor` returns 128 bytes, `TianMa N16` (maker INFERRED from the touch firmware). Registry `DisableEdid`=1 turns it off.

## Display hardware

- Readable from Windows with the panel on: clocks, DSI0, INTF1, CTL0, the interrupt registers and VIG0 `0x0ae05000` up to +0xa4. The firmware leaves all interrupts disabled; the VSync of INTF1 latches in the status (`collect/gpu/display/2026-12-24-refresh/probe2/run1/`).
- **VSync interrupt:** line 115 (SPI 83), bit 27 of the TOP enable, status and clear registers. The ISR only acknowledges and wakes the display thread, which reports and flips. Any line but 115 and 332 (unused) must be quiet or the start is refused. Before clocks, rate or power change it is masked and proven quiet. Eight interrupts at most without the thread. A line nobody can silence for 200 ms: bugcheck `0x47570115`. Off: DWORD `VsyncIrq`=0 in `HKLM\SOFTWARE\GarnetWddm\Irq`. `collect/gpu/display/2026-12-25-vsync-irq/README.md`, `collect/gpu/display/2026-12-28-g112-vsync/`.
- The line counter runs from 1 to the frame height (2752 at 120 Hz), so the last value is valid.
- **The pipe shows any contiguous buffer below 4 GB**, ordinary RAM included (OBSERVED, 0.0.92.0): the display stream is not translated, address = physical. Write VIG0 `SRC0` and flush; +0xa4 is the address in use. `collect/gpu/display/2026-12-26-flip-trial/`.

## Brightness

The normal Windows slider and WMI (`WmiSetBrightness`) work, 14 to 44 ms per change, also while the GPU is loaded.

- **Range (user):** 0 % = level 52, 100 % = 2047, curve `52 + 1995 * p^2 / 10000`. Device tree: minimum 8, initial 307, normal maximum 2047. Above is HBM (heat, burn-in): left out for good (user, 2026-12-25), and the transport refuses it.
- **Slider:** through `DxgkDdiQueryInterface`; at most 4 steps per change, one per frame. `BrightnessPercent` in the driver key keeps the percent (36 % if missing), sent at start; then Windows applies its power plan.
- **Transport:** DCS `51 <hi> <lo>`, long write, low power, through the DSI0 (`0x0AE94000`) command FIFO, 2 to 6 ms after a frame starts; no DMA, so no display SMMU. Checks clocks, PLL, timing, idle and errors before each send, restores the registers and waits for a clean frame.
- **Hazard, FIFO status:** the high-speed lane FIFOs are not empty while the picture runs (`0x00c` = `1210`). Require only the low-power FIFO empty (`0x1000`) and no error bits.
- **Late send:** tried again once per second; not a hardware fault. In fast changes an older level shows for a moment in about 4 %.
- **Fault:** a latched hardware fault stops brightness until the driver restarts; the picture stays. Log `CALL 51xx`: `5109 1` = sent, `510S` with a reason = failed at stage S.
- The level survives a restart and panel off and on. UNKNOWN: the level UEFI leaves (probably above 307, INFERRED).
- Not chosen: DMA fetch — display SMMU state UNKNOWN.
- Not chosen: a separate KMDF tool — no Windows slider.
- Evidence: `collect/gpu/wddm/2026-12-24-wddm-a710/v39.tests` to `v43.tests`, `collect/gpu/display/2026-12-24-refresh/probe/run-20261225`.
