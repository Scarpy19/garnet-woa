# GPU — current investigation

**OBSERVED:** G99 `d7bf91b8…` is the current GPU DIAG image (G98 USB + G95 CX hold); Windows desktop and USB work, CX remains on in Windows. G98 is the current general verified image, not G99. G95 `cdfa6b9f…` and read-only baseline G91 `813f6a51…` remain available. `docs/STATUS.md`; `patches/recipe-20261126/README.md`.

**OBSERVED:** Windows probes have been built and run, including GPU-SMMU register writes; no Garnet acceleration or display KMD route is known to have been built or tested. Current display is UEFI SimpleFbDxe / Microsoft Basic Display; no acceleration. Do not equate a loaded probe with GPU function.

## Routes and platform

- **R4 — acceleration:** new A710 gen1 KMD, using `SharkyWoA/Adreno740-KMD` as reference, not a direct port; audit AGPL obligations, hardware, firmware/security, SMMU, power and display. `collect/2026-12-09-gpu-static/SHARKY_A740_KMD.md`.
- **R2 — display only:** fallback own KMDOD, preserve GOP scanout; no 3D/GMU and no proven cold panel init. `collect/2026-12-09-gpu-static/R2_DISPLAY_ONLY.md`.
- **R1 — qcdx8380 adaptation parked:** INFERRED not plausible as a small binary-only patch: GPU0 + IORT, SOSI identity, data-driven PoFx, firmware/security and A710 features all need coherent support. `collect/2026-12-09-gpu-static/KMD8380_RE.md`.
- **OBSERVED:** Android Adreno710v1 Vulkan software deviceID `0x07010000`, vendor `0x5143`, max 940 MHz; not proof qcdx accepts A710. `collect/2026-12-09-gpu-android/SUMMARY.md`. Firmware `a710_sqe.fw`, `gmu_gen70000.bin`, `a710_zap.*`; ZAP/PIL/TZ compatibility UNKNOWN. `GPU_FIRMWARE.md`; `collect/2026-12-09-gpu-static/ZAP_PIL_ROUTE.md`.
- **OBSERVED:** Android panel N16_36 `0x4e313600360d00`, 1220×2712, 60/90/120 Hz; retain GOP handoff, Android modes are not a Windows cold-init recipe. `collect/2026-12-09-gpu-static/PANEL_FACTS.md`.
- **Boundary:** user permits a future driver to program GPU-local RSCC `0x3d50000` and PDC `0x0b270000`; APPS RPMh TCS remains forbidden. Permission does not prove a safe complete power backend or authorize shared RPMh writes. `collect/2026-12-09-gpu-static/POWER_BACKEND_OPTIONS.md`.

## 10. DIAG and evidence chronology

Each line refers only to the specified boot or static analysis; full original text and supporting pointers: [private GPU history](../../collect/2026-12-11-gpu-analysis/GPU-history-2026-12.md).

- 2026-12-11 G85 `a1e81f74…`: OBSERVED EBS handoff skip; INFERRED reserved-page allocation prevented registration; ClockDxe mapping fix passed. `patches/recipe-20261126/README.md`.
- 2026-12-11 G90 `857adcf2…` / G91 `813f6a51…`: OBSERVED CX/GX `0022f001` collapsed, DISP_XO `80000000` off, AHB `00000009` on; G91 reproduced readable state. `patches/recipe-20261126/README.md`.
- 2026-12-11 G92 `b2bce6e9…`: OBSERVED CX_GMU en=1/on=0, AHB 1/1, GX3D 0/0; INFERRED collapsed CX prevents toggling. `patches/recipe-20261126/README.md`.
- 2026-12-11 G93 `ee27d454…`: OBSERVED CX enable `f822f000`, GMU clock on; disable `5022f001`, GMU off. `patches/recipe-20261126/README.md`.
- 2026-12-11 G94 `41eecfad…`: OBSERVED rollback `5022f001` → `0022f001` in 93 µs, no timeout. `patches/recipe-20261126/README.md`.
- 2026-12-11 G95 `cdfa6b9f…`: OBSERVED Windows `gdscr=f822f000 hw=80001fe0`, WHEA/SysErr 0; INFERRED CX persisted through EBS. `collect/2026-12-11-gpucc-probe/`.
- 2026-12-11 cmd-db `34f71f01…`: OBSERVED SMEM `0x80860000`, ARC `cx.lvl@0x00030000`, `mx.lvl@0x00030010`, `ebi.lvl@0x00030020`, `gfx.lvl@0x00030050`; BCM `MC0@0x50000`, `SH0@0x50004`, `CN0@0x50030`, `ACV@0x5004c`. `collect/2026-12-11-cmddb/`.
- 2026-12-14 G99 `d7bf91b8…`: OBSERVED CX hold `f822f000`, GX collapsed `0022f001`, USB OK; Windows GMU CBCR `00000221`, WHEA/SysErr 0; INFERRED CX GMU clock running. `collect/2026-12-14-gmu-cbcr-probe/`.
- 2026-12-14 cmd-db decode: OBSERVED aux decoded; INFERRED GX/CX/MX ARC and DDR BCM arrays; active DDR type, Windows votes and HFI acceptance UNKNOWN. `collect/2026-12-11-gpu-analysis/cmddb-votes.md`.
- 2026-12-14 GMU design: INFERRED CM3 release NO-GO without SID 5 translation for fixed firmware IOVAs `0x4000…` / `0x60000000`; PDC AOP setup UNKNOWN. `collect/2026-12-11-gpu-analysis/gmu-boot-design.md`.
- 2026-12-14 SMMU study: OBSERVED no valid IORT in FVMAIN; `qcsmmu8380` binds `ACPI\QCOM0C09`; API/ownership initially UNKNOWN. `collect/2026-12-11-gpu-analysis/gmu-smmu-study.md`.
- 2026-12-14 qcsmmu RE: OBSERVED provider `63bac30b…` and KMD `c4689efb…` share GUID `c178bd17-15dc-4145-a907-61327ec6284d`; exact-IOVA reserve/map, donor SID 5→CB3; donor configuration not proven applicable. `collect/2026-12-11-gpu-analysis/qcsmmu-re.md`.
- 2026-12-14 ownership RE: OBSERVED GMU SID 5 mask `0x400`, XBL span `0x20000` versus Android `0x40000`; initial no-read rule superseded by voted access below. `collect/2026-12-11-gpu-analysis/gpu-smmu-ownership.md`.
- 2026-12-14 G99 stage A: OBSERVED gates stable, CX on, `memnoc_gfx=00000003`, WHEA/SysErr 0; INFERRED branches running. `collect/2026-12-14-gpu-smmu-gates-probe/`.
- 2026-12-14 G99 stage B: OBSERVED ID0 `4c017e18`, WHEA/SysErr 0; INFERRED S1, 24 SMRs, ATOSNS=1 (no ATOS). `collect/2026-12-14-gpu-smmu-idr0-probe/`.
- 2026-12-14 G99 stage C: OBSERVED ID1 `40000016`, ID2 `00005511`, ID7 `00000024`; INFERRED 22 CBs, CB3 `0x03DC3000`, 4 KiB pages, MMU-500 r2p4. `collect/2026-12-14-gpu-smmu-idr-probe/`.
- 2026-12-14 G99 stage D: OBSERVED sCR0 `00220406`; INFERRED enabled, unmatched streams fault. `collect/2026-12-14-gpu-smmu-scr0-probe/`.
- 2026-12-14 G99 stages E/F: OBSERVED SMR[0..23] zero, S2CR `00020000`, CBAR/CBA2R zero, WHEA 0; INFERRED NS view fault-all/unmapped. `collect/2026-12-14-gpu-smmu-smr-probe/`, `collect/2026-12-14-gpu-smmu-cbar-probe/`.
- 2026-12-14 G99 stage G: OBSERVED unvoted CB3 read caused SError in Gunyah VM 3 then watchdog; superseded by voted-access rule below. `dumps/ramdump_cb3sctlr_d7bf91b8_20261214_145705/ANALYSIS.md`.
- 2026-12-14 CB RE: OBSERVED Gunyah emulates GR0/GR1 with its own clock vote; CB pages direct; qcsmmu direct MMIO. `collect/2026-12-11-gpu-analysis/gunyah-gpu-smmu.md`, `collect/2026-12-11-gpu-analysis/qcsmmu-cb-access.md`.
- 2026-12-14 G99 stage H `9139cde0…`: OBSERVED HLOS SMMU vote `0x03D97000=80000000`, off/unvoted, WHEA/SysErr 0. `collect/2026-12-14-gpu-smmu-vote-probe/`.
- 2026-12-14 G99 first write `653dec75…`: OBSERVED vote `80000000`→`00000001`→`80000000`, WHEA/SysErr 0. `collect/2026-12-14-gpu-smmu-vote-write/`.
- 2026-12-14 G99 option B `151816ec…`: OBSERVED voted CB3 SCTLR `20802308` stable, no crash, vote released; INFERRED unvoted clock caused stage-G SError. `collect/2026-12-14-gpu-smmu-cb3-voted/`.
- 2026-12-14 G99 CB dump `6be7e191…` / `0e7c46d7…`: OBSERVED 22 CBs SCTLR.M=0, FSR=0; INFERRED free/unprogrammed, other reset-UNKNOWN values. `collect/2026-12-14-gpu-smmu-cb-regs/`.
- 2026-12-14 G99 W1 `75906f55…`: OBSERVED voted CB3 TTBR/MAIR/TCR write/read/restore, WHEA 0. `collect/2026-12-14-gpu-smmu-writes/`.
- 2026-12-14 G99 W2 `cb561c62…`: OBSERVED bugcheck 0x124 during GR0 NOCACHE mapping, before writes; INFERRED Gunyah abort on cache maintenance. `dumps/ramdump_smmuw2_d7bf91b8_20261214_215609/ANALYSIS.md`.
- 2026-12-14 G99 W2b boot 22:08:09 `3a89c2a8…`: OBSERVED S2CR `00020003`, CBAR `00010000`, SMR `84000005` accepted; CBAR restore 0 rejected → 0x124. `dumps/ramdump_smmuw2b_d7bf91b8_20261214_221022/ANALYSIS.md`.
- 2026-12-14 G99 W3 boot 22:21:56 `692f0d4e…`: OBSERVED CB3 LPAE enable/disable, WHEA 0; ATS PAR 0 is a no-op, not translation proof (ATOSNS=1). `collect/2026-12-14-gpu-smmu-writes/w3*.txt`.

## 11. Ranked blockers

1. R4 GMU cold-boot: persistent SID 5→CB3 translation and real-traffic verification; prerequisite clocks, ICB GFX→DDR, reset, CM3, HFI and firmware/security remain incomplete.
2. R4 safe power ownership: CX/MX/ICC and GMU votes without APPS TCS; local RSCC/PDC permission is narrow. ZAP/PIL/TZ, A710-vs-A740 register/features and display porting remain unresolved.
3. R2 minimal KMDOD, ACPI/resources, framebuffer ownership and recovery without blanking.
4. R1 parked: GPU0 + IORT, SOSI, PoFx, security/firmware and A710 feature fit; no small binary-only fix.

## 12. Resume here

1. **State:** G99 GPU DIAG; `sources/g85-clean` is G98 recipe + G85 DIAG and G95 CX hold. Probe sources `drivers/garnet-gpuccprobe`, `drivers/garnet-cmddbprobe`, `drivers/garnet-smmuvote`; run-once evidence under `collect/`. No route KMD function proven.
1a. **GPU-SMMU access contract from Windows EL1 (2026-12-14, G99; evidence bullets below + `drivers/garnet-smmuvote`):** (i) CB pages `0x03DC0000+n*0x1000` are stage-2 direct; touch only with HLOS vote `0x03D97000` bit0 set and CLK_OFF=0 confirmed, release after (unvoted access = SError → watchdog). (ii) GR0 `0x03DA0000`/GR1 `0x03DA1000` are Gunyah-emulated: map without `PAGE_NOCACHE` (cache maintenance = injected abort → bugcheck 0x124); SMR/S2CR/CBAR type 1 writes accepted; **never write CBAR TYPE=0** (rejected → 0x124); free a CB via SCTLR.M=0. (iii) All 22 CBs and 24 SMRs unprogrammed at Windows runtime. (iv) No ATOS (ID0 ATOSNS=1): translation verifiable only by real stream traffic (CB FSR/FAR). OBSERVED except where bullets say INFERRED.
2. **Next:** redesign GMU cold boot with SMMU findings → W4 persistent SID 5→CB3 map → read-only GMU prerequisite probe (clocks, ICB GFX→DDR, reset) → CM3-release experiment. GPU writes require explicit user approval per experiment; APPS RPMh TCS remains forbidden. Translation proof requires real stream traffic; W3 ATS does not prove it. Do not release CM3 before mapping and prerequisite review.
3. Draft R2 KMDOD ownership/skeleton; plan R4 A710 KMD against Sharky, isolating nonportable assumptions and AGPL obligations.

## Sources

- Private verbatim original and historical detail: `collect/2026-12-11-gpu-analysis/GPU-history-2026-12.md`; power/GMU RE in same directory.
- `GPU_FIRMWARE.md`; `collect/2026-12-11-cmddb/`; `collect/2026-12-09-gpu-android/SUMMARY.md`.
- `collect/2026-12-09-gpu-static/{ACPI_SURVEY,ACPI_GPU0_TABLE,A710_VS_A730,GPU_POWERUP_SEQ,ZAP_PIL_ROUTE,KMD8380_RE,SHARKY_A740_KMD,POWER_BACKEND_OPTIONS,R2_DISPLAY_ONLY,PANEL_FACTS,DIAG_GPU_READONLY_DESIGN}.md`.
- `downloads/gpu_research_20261209/{FINDINGS,VERIFY}.md`; `downloads/gpu_oem_20261209/CATALOG.md`; `collect/2026-11-30-gpu-reference.md`; `collect/2026-11-30-gpu-dts-facts.md`; `downloads/gpu_infs_20261130/`.
