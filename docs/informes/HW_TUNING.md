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

Route: a Windows slider in our display driver, which owns the screen since build 24 (`GPU_WDDM.md`). Order: second display feature, after colours (user, 2026-12-24). Steps: Knowledge plan "Brightness control from Windows".

- Panel takes DCS `0x51`, 12-bit; above 2047 is HBM (heat, burn-in), so clamp to 8..2047.
- Transport: one `0x51` through the DSI0 (`0x0AE94000`) command FIFO. OBSERVED in Android source: the FIFO path exists for this DSI v2.6 but is used only in secure sessions. UNKNOWN: whether it works in video mode.
- Not chosen: a separate KMDF tool beside BasicDisplay — no Windows slider that way (INFERRED), and our driver owns the display now.
- State: slider and DSI transport written, host tests PASS, compiled out, not run (`collect/2026-12-24-brightness/PHONE_TESTS.md`). The read-only register probe is approved (user, 2026-12-24), not run; its first read may crash Windows.
- Gate: read-only check from Windows that MDSS AHB clock is on and DSI0 is readable. An unclocked read can crash the SoC. Probe `collect/2026-12-24-refresh/probe/` (extends `drivers/garnet-dispprobe`), never loaded. Warn the user before it and before the first panel write.
- DMA fetch is only a fallback: display SMMU state UNKNOWN.
