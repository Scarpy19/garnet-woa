# A710 power and clocks

- dxgkrnl discards its own usage statistics when NODEPERFDATA or ADAPTERPERFDATA fails (`collect/gpu/wddm/2026-12-24-wddm-a710/PERF.md`, probe `kmtq.c`). We report 345 MHz: the clock we request, not a measurement. Power and fan are 0 = not measured.

- OBSERVED offline: `collect/gpu/power/2026-12-24-clock-study/verify_tables.py` matches vendor PERF/BW tables (DDR7). Boot perf 2, BW 2. Operation above 345 MHz without ACD/BCL UNKNOWN.
- **GPU temperature** (0.0.63.0, build word `temperature`, OBSERVED): sensors 11/12, TSENS0 `0x0c263000` +0xcc/+0xd0, read once a second with the panel on and the GPU healthy; the hotter one goes to Windows in `ADAPTERPERFDATA`. Task Manager and HWiNFO show it; reopen them after a driver restart. No thermal limit acts on it yet. UNKNOWN: who owns the TSENS clock, reads with the GX off. `collect/gpu/power/2026-12-25-temperature-reader/NOTES.md`.
- `collect/gpu/power/2026-12-24-clock-study/STUDY.md`: before using the prototype, move registry polling/flush off the executor (paging stall); separate mapping from first read in the log (`PAGE_NOCACHE` crash risk). Never read qfprom. No APPS TCS writes. The user ceiling is 734 MHz, not a validated operating point.
- OBSERVED Android enables IFPC. Windows: keep disabled. A GX reset does not prove restore after collapse. Require proven wake/restore and serialized access including copy completion and unmap; see `collect/gpu/power/2026-12-24-power-study/DESIGN.md` and `GPU.md` hazards. Wake latency and live rollback UNKNOWN.
- Not chosen: slumber (unproven resume); full stop (terminal); fixed high clock (boot hang risk).
