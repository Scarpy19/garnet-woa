# CPU clock, hidden RAM, brightness — garnet

Owner of these three topics. Offline study 2026-12-22 unless a boot tag is given. Evidence (private): `collect/2026-12-22-offline-research/{cpufreq,ram,brightness}/REPORT.md`; per-boot log.

## CPU clock: keep as is

- OBSERVED (G9–G12): silver CPUs 0–3 = EPSS0 `0x17d91000`, gold CPUs 4–7 = EPSS1 `0x17d92000`; request index at `+0x320`, enable at `+0`. Boot clocks by benchmark: silver ~1.80 GHz, gold ~1.89 GHz.
- OBSERVED (G12, `SetCpuPerfLevel` before EBS): silver level 7→8 = 1804.8→1958.4 MHz works (+8.5 % ceiling; bench ~1922–1936 MHz). Gold level 7 had no effect (EPSS1 enable bit0 = 0); ClockDxe's 691.2 MHz gold report is wrong.
- Decision: no fixed maximum, no `_CPC`. UNKNOWN: EL1 access to EPSS from Windows, thermal policy under sustained load, whether DDR/L3 votes suffice.
- Open: why gold EPSS is disabled and what sets its clock. First test if resumed: read-only silver EPSS snapshot before EBS.
- Older studies: `CPU_FREQ_FEASIBILITY.md`, `CPPC_DVFS_STUDY.md` (private archive). `_LPI`/C3 idle: discarded.

## Hidden RAM

`MemoryMapLib.c` (G98) hides 1238.3 MiB inside usable RAM partitions; Windows saw 6701 MB (G8b). Classes:

| Class | MiB | Ranges |
|---|---|---|
| A: Android uses it as plain System RAM | 740.9 | HYP Reserved `0x830000000`–`0x83FC00000` (252); Kernel `0xA8000000` (256); OEM VM `0xBB000000` (80); VM PIL `0xE0000000` (6) + `0xE0A00000` (1); PIL gaps `0x87300000` (33), `0x89E1C000` (29.9), `0x9A200000` (83) |
| B: needs its own test | 360.1 | modem 230, Demura tail 25, camera/video/CDSP/IPA 25.1, guest VMs 80 |
| C: never | 137.3 | HYP, SMEM, AOP, CPUCP, WLAN FW, WPSS, ADSP, GPU zap, splash, TZ |

- OBSERVED: class A ranges are Android `System RAM` with no DT carveout. INFERRED: safe for Windows; not proven on the phone.
- Remove the `HYP Reserved` entry, do not turn it into `Conv`: it runs 4 MiB past the partition end (`0x83FC00000`), owner UNKNOWN.
- Zeroes in a dump do not prove memory is free: the WPSS range also reads zero.
- Kernel (256) stays reserved by user decision; excluding it, class A = 484.9 MiB.
- OBSERVED (G100 = G98 minus `HYP Reserved`, one boot 2026-12-22): PASS. 6953 MB visible (was 6701), range ends at `0x83FC00000`; `tools/win/ram_fill.ps1 -LeaveFreeMB 200` (peak 5248 MB, min free 178.1 MB, about 2 min hold, 8 checks) 0 mismatches, WHEA 0. In the public recipe since G107. Remaining blocks: the user wants them, later (2026-12-24).
- To resume: base = live tree (G107); one block per image, in this order: OEM VM (80), VM PIL front and gap (7), PIL gaps (145.9). Each boot: screen line `Successfully Mapped RAM Range`; then total RAM, `tools/win/resmap.ps1`, `tools/win/ram_fill.ps1 -LeaveFreeMB 200`, WHEA. On failure put the block back and record why.
- ADSP carveout vs Windows RAM: `ADSP_LOAD_PLAN.md` §7.

## Brightness

Works since display build 0.0.40.0 (2026-12-25, OBSERVED): the normal Windows slider and WMI (`WmiSetBrightness`), 14 to 44 ms per change, no picture fault, also while the GPU is loaded. Part of the default `full` build of our display driver (`GPU_WDDM.md`).

- **Range (user):** 0 % = level 52, 100 % = 2047, square curve `52 + 1995 * p^2 / 10000` (small steps at the dark end). 52 is what Android itself used on this phone in one capture; the panel minimum in its device tree is 8, the initial level 307, 2047 the normal maximum. Above 2047 is HBM (heat, burn-in): **left out for good** (user, 2026-12-25); the transport refuses it.
- **Slider:** the driver answers `DxgkDdiQueryInterface` for the brightness interface. A change goes in at most 4 steps, one per frame. The percent is saved in the driver key (`BrightnessPercent`; 36 % if missing) and sent at start; then Windows applies the value of its power plan.
- **Transport:** DCS `51 <hi> <lo>`, long write, low power, through the DSI0 (`0x0AE94000`) command FIFO while video runs, 2 to 6 ms after a frame starts (inside the 60 Hz front porch). No DMA, so no display SMMU. Before each send it checks clocks, PLL, timing, idle and errors; afterwards it restores the registers and waits for a clean frame.
- **Hazard, FIFO status:** the high-speed lane FIFOs are not empty while the picture runs (`0x00c` = `1210`). Require only the low-power FIFO empty (`0x1000`) and no error bits.
- **Fault:** any failed check stops brightness until the driver restarts, the picture stays. Log: `CALL 51xx`; `5109 1` = sent, `510S` with a reason = failed at stage S.
- **Refresh rates:** 0.0.45.0 changes brightness at 60, 90 and 120 Hz without errors (OBSERVED). A send that comes too late for its slot is tried again once per second; only real hardware errors stop it. 0.0.41.0 (stable) sends at 60 Hz only; 0.0.43.0 stopped at 120 Hz because it took a late send for a fault.
- **Limits:** the level survives a restart and turning the panel off and on (user, OBSERVED). UNKNOWN: what level UEFI leaves (probably above 307, INFERRED).
- Display registers (clocks, DSI0, INTF1, CTL0) are readable from Windows with the panel on (read-only probe, WHEA 0).
- Not chosen: DMA fetch (display SMMU state UNKNOWN); a separate KMDF tool (no Windows slider that way).
- Evidence (private): `collect/2026-12-24-wddm-a710/v39.tests` to `v43.tests`, `collect/2026-12-24-refresh/probe/run-20261225`.
