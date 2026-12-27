# Display, refresh and brightness

OBSERVED unless marked otherwise: G109, Windows 11 25H2, 2026-12-24/25, WHEA 0. Evidence paths are private.
Read [miniport hazards and rollback](GPU_WDDM.md) first. Screen recovery: `collect/gpu/display/2026-12-24-wddm-display/INSTALL_FULL.md`. Shared layout: `struct gw_surface` in `garnet_wddm_abi.h`. VSync is software; no display interrupt yet, and every picture is still copied.

## Contracts and failure modes
- **Display variant, rules learned from builds 22 and 23** (evidence `dumps/ramdump_wddm23_76bd4e84_20261224_142744/ANALYSIS.md`; fixed in build 24, PASS):
  - `UpdateMonitorLinkInfo` is mandatory; without it the start fails with event 549, code 43 (cause INFERRED).
  - A primary must not be `Cached`: VidMm refuses it, the mode is never set, black screen. The frame copy then reads uncached memory (cost below).
  - The segment must be `LocalBudgetGroup`. With only `NonLocalBudgetGroup` dxgmms2 divides by zero (0x7E) after a paging operation over 100 ms. Render-only build 21 has the same declaration, so the same risk (INFERRED; not seen).
  - `DxgkCbGetHandleData` returns NULL to a WDDM 2 driver: use `DxgkCbAcquireHandleData` and `DxgkCbReleaseHandleData`.
  - No registry flush inside a callback: it stalls paging. The log is saved once per second, so a crash can lose the last second.
- **0.0.47.0** (2026-12-25, boot 18:22:30, OBSERVED): full run ALL PASS, `HZSET PASS` x3, WHEA 0. 0.0.41.0 plus 60/90/120 Hz, documented VSync flags and the release and reset corrections. See mode-change faults in `GPU_WDDM.md`.
  - Stopping the driver live left the screen black up to 0.0.48.0; fixed in 0.0.49.0 (OBSERVED, desktop usable on the basic display). Cause and rule: `GPU_UMD.md`.
  - No CPU frame copy runs between a GPU reset and its end (host tests; one hang recovered on the phone).
- **0.0.38.0 → 0.0.41.0** (2026-12-25, full run PASS with hard desktop use): desktop on our adapter, windows of both presentation models, recovery from a hung job, EDID, night light, brightness, panel off and on. The GPU copies each frame to the UEFI framebuffer (CPU copy as fallback).
- **60, 90 and 120 Hz chosen by Windows** (OBSERVED): three target modes, 60 the default; `CommitVidPn` switches the panel; Windows kept 90 Hz across restarts. Median frame right after a change: 8.3 / 11.1 / 16.6 ms (0.0.45.0: 8.9 to 9.3 / 12.3 / 17.1; it held back a VSync per flip). Design: `collect/gpu/display/2026-12-24-refresh/PLAN.md`. Test: `phone/hzset.ps1` (`HZ=2 go.sh -d`).
- **Register both MPO flip DDIs, whatever the caps say.** Windows calls them without a NULL check, against its own documentation (OBSERVED): `SetVidPnSourceAddressWithMultiPlaneOverlay` at panel off (0xD1, 0.0.35.0), `...Overlay3` when a mode change destroys the primary (0x3B, 0.0.44.0).
  - Registering the 3 variant moves every ordinary flip to it (WDDM 2.2 and later, static): the flip must really happen there, and completion is VSync type `CRTC_VSYNC_WITH_MULTIPLANE_OVERLAY2` with the `PresentId` of the picture shown, not the address. A mode change still uses the old DDI.
  - A disabled plane: return success; report its `PresentId` if it is not 0; ID 0 (panel off, destroyed primary) must not replace the ID of a pending flip. Never return an error. The old picture stays for power-on; visibility and `CommitVidPn` make the screen black.
  - `dumps/ramdump_wddm35_adb5fd2c_20261225_013318/stk.txt`, `dumps/ramdump_wddm44_5083f6e8_20261225_040549/ANALYSIS.md`. The Adreno 740 driver does the same (`collect/gpu/references/2026-12-25-refs/KMD740.md`).
- **Up to 0.0.72.0 desktop composition takes two refresh periods** (OBSERVED, 0.0.71.0, 2026-12-27, windowed D3D11, PresentMon). Median time between dwm presents: 16.78 ms at 120 Hz and 33.34 ms at 60 Hz. PresentMon reports 138/298 and 148/297 recorded application frames shown respectively. Cause: Windows heard of a flip only after the copy (3.6 to 5 ms) and the next latch, and submits the next one about 4 ms later, too late for the following refresh. 0.0.73.0 (build word `flip-pipeline`) tells the flip at the tick and copies it behind: 16.68, 11.10 and 8.35 ms at 60, 90 and 120 Hz, 97, 95 and 88 to 90 % of the frames shown. Side effect: the report comes one refresh before the picture. `collect/gpu/wddm/2026-12-27-cadence/README.md`.
- **EDID**: `QueryDeviceDescriptor` gives 128 bytes, `TianMa N16` from 0.0.54.0 (maker INFERRED from the touch firmware name; panel N16 OBSERVED); registry `DisableEdid`=1 turns it off. Read registry defaults with the type in `DefaultType`, not in `Flags` (c0000024).
- **Night light**: `SetTargetGamma` and the path gamma ramp, applied by the copy shader (`colour.asm`), CPU code as fallback (`colour.c`); `ForceCpuCopy`=1 selects it. Mean copy 4.5 ms, longest 16.6 ms (OBSERVED, mixed desktop use). `HKLM\SOFTWARE\GarnetWddm\Copies` counts GPU and CPU copies.
- Display variant, copy of each 13 MB frame: GPU 3.3 to 3.5 ms (builds 27, 30, 31). The CPU copy, now only the fallback, took about 8 ms, half a core at 60 Hz (build 24, `phone/copycost.ps1`), and would take about 90 ms on a slow core (INFERRED).

- After fallback, Windows and panel rates may differ. `refresh_agent.ps1` (60 Hz) untested; UNKNOWN whether `CDS_RESET` recommits the mode.
- **Lower sizes** (since 0.0.53.0, OBSERVED): 1080x2400 and 720x1600 at 60/90/120 Hz, stretched to native by the copy (integer bilinear); picture and touch right at each (user). `collect/gpu/display/2026-12-25-scaled/NOTES.md`.

## Brightness

Works since display build 0.0.40.0 (2026-12-25, OBSERVED): the normal Windows slider and WMI (`WmiSetBrightness`), 14 to 44 ms per change, no picture fault, also while the GPU is loaded. Part of the default `full` build of our display driver (`GPU_WDDM.md`).

- **Range (user):** 0 % = level 52, 100 % = 2047, square curve `52 + 1995 * p^2 / 10000` (small steps at the dark end). 52 is what Android itself used on this phone in one capture; the panel minimum in its device tree is 8, the initial level 307, 2047 the normal maximum. Above 2047 is HBM (heat, burn-in): **left out for good** (user, 2026-12-25); the transport refuses it.
- **Slider:** the driver answers `DxgkDdiQueryInterface` for the brightness interface. A change goes in at most 4 steps, one per frame. The percent is saved in the driver key (`BrightnessPercent`; 36 % if missing) and sent at start; then Windows applies the value of its power plan.
- **Transport:** DCS `51 <hi> <lo>`, long write, low power, through the DSI0 (`0x0AE94000`) command FIFO while video runs, 2 to 6 ms after a frame starts (inside the 60 Hz front porch). No DMA, so no display SMMU. Before each send it checks clocks, PLL, timing, idle and errors; afterwards it restores the registers and waits for a clean frame.
- **Hazard, FIFO status:** the high-speed lane FIFOs are not empty while the picture runs (`0x00c` = `1210`). Require only the low-power FIFO empty (`0x1000`) and no error bits.
- **Fault:** a latched hardware fault stops brightness until the driver restarts; the picture stays. Log: `CALL 51xx`; `5109 1` = sent, `510S` with a reason = failed at stage S.
- **Refresh rates:** brightness changes at 60, 90 and 120 Hz without errors (0.0.47.0, 105 changes 1 s apart, OBSERVED). Back to back, an older level shows for a moment in about 4 %, right at rest. A send that comes too late for its slot is tried again once per second; only real hardware errors stop it. 0.0.41.0 sends at 60 Hz only; 0.0.43.0 stopped at 120 Hz because it took a late send for a fault.
- **Limits:** the level survives a restart and turning the panel off and on (user, OBSERVED). UNKNOWN: what level UEFI leaves (probably above 307, INFERRED).
- Readable from Windows with the panel on (WHEA 0, OBSERVED): clocks, DSI0, INTF1, CTL0, the interrupt registers (all disabled; VSync of INTF1 latches in the status, `collect/gpu/display/2026-12-24-refresh/probe2/run1/`) and VIG0 `0x0ae05000` up to +0xa4, equal to the firmware state (0.0.64.0).
- **The pipe can show another buffer** (OBSERVED, 2026-12-25/26): the display stream is not translated, address = physical (G111), so a buffer must be contiguous. Writing VIG0 `SRC0` and flushing moved the picture to `b8ca0000` and back in one frame each (0.0.67.0, trial build); +0xa4 is the address in use. UNKNOWN: ordinary RAM as source, addresses past the 13 MB shown. `collect/gpu/display/2026-12-26-flip-trial/`.
- Not chosen: DMA fetch (display SMMU state UNKNOWN); a separate KMDF tool (no Windows slider that way).
- Evidence (private): `collect/gpu/wddm/2026-12-24-wddm-a710/v39.tests` to `v43.tests`, `collect/gpu/display/2026-12-24-refresh/probe/run-20261225`.
