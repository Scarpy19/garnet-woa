# CPU clock and hidden RAM — garnet

Offline study 2026-12-22 unless a boot tag is given. Evidence (private): `collect/windows/2026-12-22-offline-research/{cpufreq,ram,brightness}/REPORT.md`; per-boot log.

## CPU clock: keep as is

- OBSERVED (G9–G12): silver CPUs 0–3 = EPSS0 `0x17d91000`, gold CPUs 4–7 = EPSS1 `0x17d92000`; request index at `+0x320`, enable at `+0`. Boot clocks by benchmark: silver ~1.80 GHz, gold ~1.89 GHz.
- OBSERVED (G12, `SetCpuPerfLevel` before EBS): silver level 7→8 = 1804.8→1958.4 MHz works (+8.5 % ceiling; bench ~1922–1936 MHz). Gold level 7 had no effect (EPSS1 enable bit0 = 0); ClockDxe's 691.2 MHz gold report is wrong.
- Decision: no fixed maximum, no `_CPC`. UNKNOWN: EL1 access to EPSS from Windows, thermal policy under sustained load, whether DDR/L3 votes suffice.
- Open: why gold EPSS is disabled and what sets its clock. First test if resumed: read-only silver EPSS snapshot before EBS.
- Older studies: `CPU_FREQ_FEASIBILITY.md`, `CPPC_DVFS_STUDY.md` (private archive). `_LPI`/C3 idle: discarded (watchdogs).
- OBSERVED (G109, 2026-12-26): Windows knows no idle and no performance state for any core (Kernel-Processor-Power event 55), so an idle core only waits. The "C2" counter of parked gold cores is a Windows label (INFERRED). At rest each core is at most 3.2 % busy: a lower fixed clock would save little (INFERRED).
- Retention state `0x2`, on hold: the hypervisor of this phone has it (OBSERVED in a dump), but an ordinary interrupt probably cannot wake the core from it, and a refused request would crash the phone (both INFERRED). Do not try it, not even once. `collect/windows/2026-12-26-cpu-heat/revision-pc/REVISION.md`.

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

Brightness: [display](GPU_DISPLAY.md#brightness).
