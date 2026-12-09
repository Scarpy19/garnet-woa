# WPSS deferred start — static decision (2026-12-08)

Choose **B: WPSS-only loader + runtime PAS6 start** (future, 4–7 days). Host-order hypothesis, not proven WLFW fix.

## G72 observed; G73 fixes built, NOT booted
G72 clean/GetVariable EMPTY worked; PING error87; no node13. Baseline claim corrected: KEP/AML matched G70 but cfg remained G71. `[RETAIL]` lacked FULL_WPSS and ImagePath lacked adrastea. PILDxe1828 checks config list185c4; 1910–1924 prints string12cba and returns5 BEFORE loader. Not a variable/policy query or evidence of Windows reset.
G73 restores exact `uefipil.g66.cfg` (G70 baseline); FV driver/AML/cfg each verified once. Sources `.g73`, hashes recipe README. No new PAS/SMC/HVC.
- GUID78b05ac2-49ea-47ac-9371-da1ee9720001; command `GarnetWpssCommand` LE32{1,474e4950 PING}, attrs7 (Windows ExSet requires NV). NV is transport-only: consumed, NEVER backend/stored. Status `GarnetWpssStatus` LE{u32 version1,u32 state0/474e4f50 PONG,u64 counter}, attrs6/read-only RAM.
- VA event converts cached Get/Set/gRT pointers; static image relocates; table CRC updated. No runtime allocation/log/MMIO. Boot screen `DEFER: ready`.
- Subsystem12, emulated NV PCD1; host tests pass, C# compiles. G73 Windows PING untested. Source `tools/win/start_wpss_deferred.ps1`, deployed `C:\drivers\start_wpss_deferred_g73.ps1`: elevated -Status→EMPTY counter0; -Ping→PONG counter1/version1/attrs6; repeats increment. Rollback G70. G72 read-only probe: oem38 running, PILC/TFTP stopped; no restart/PAS/capture started.

## OBSERVED
Mu paths relative to `sources/Mu-Silicium-v4.1/`.
- `Binaries/garnet/QcomPkg/Drivers/PILDxe/PILDxe.efi`: closed DXE_DRIVER, no exports. GUID RVA180c8; interface18198: revision10003, methods16f8/171c/173c/175c/177c/17d8. KEP +8→16f8→1be4→1828 ProcessPilImage; no separate public INIT/MEM/AUTH.
- Internal split exists: 1828 dispatches callback table 12bf8 (type3), load metadata 2ad4, validate 23d0, MEM_SETUP 24e4, segments3020, AUTH329c, post33c8, cleanup3738. AUTH at3370→2204 uses ID02000205, param1, config PAS at+ec. Post callback can call UNLOCK02000206 at3418 (config+101), and1828 marks loaded at1b9c. Blind auth-stubbing is unsafe.
- Draft's 12d5c/12dec/12e39/12e59/13524/1354c/13687 are **strings, not instructions**. Detection uses GLINK, not proven IMEM (`WIFI_WPSS_PARENT.md`, Test E).
- `Silicon/Qualcomm/QcomPkg/Include/Protocol/scm_sip_interface.h:753–821`: INIT02000201/82, MEM02000202/3, AUTH02000205/1. INIT=PAS+metadata, no length. PILDxe2204 adds40000000 before ScmSipSysCall; audit raw ABI/returns/busy in ScmDxeLA.
- `tools/pc/assemble_garnet_wpss.py`: ELF32/Hexagon, 11 PHDRs; private MDT/MBN `collect/2026-12-08-g71-wpss/`, physical85300000–86c00000. Preserve ADSP PIL.

## Design / files (proposed)
- Future: private FV MDT/MBN, bounded ELF/hash/BSS loader; INIT6→MEM6(85300000,1900000)→copy/cache (audit stock order). Runtime metadata retained, physical address separate. PAS6 AUTH only; no retry/reset/unlock. Audit ABI/caches/EL2/VBS.
- Gate locator/TFTP readiness; GLINK-only/no-PIL parent, miniport disabled until start. No SSR; keep emulated NV.

## Gates / alternatives / approved test sequence
- A: internal split only; patch must suppress post/unlock/loaded flag and retain metadata. C: no reset-hold evidence; full PIL releases reset. UEFI locator/TFTP needs another stack.
- UNKNOWN: late edge in qcGLINK/IPCC/router; G7 proves neither discovery nor replay. qcsubsys may remain NOTLOADED/timeout without re-probe; detection0 is not adoption. Fresh WPSS should query locator (INFERRED), not observed.
- IRQ619: G66 masked preboot; Windows must own watchdog before start. No runtime GIC writes. Crash policy/PEP votes UNKNOWN.
- After G72 validation: approved PREPARE-only boot without node13, then explicit AUTH after readiness; trace PAS/late node13/locator/WLFW45/watchdog, then miniport. One variable/boot; no retry; three no-progress boots→static.

## Windows side
- `.4411` derives from `.4408`: GLINK-only, Mappings fix, restart0, detection1. OBSERVED WPP/RE: detection1 means NOTLOADED, not adoption; `.4408` enumerated on an already-running WPSS. See `WIFI_WPSS_PARENT.md` G70 boot2 and Test E. UNKNOWN: late edge, child enumeration and no-load/no-reset lifecycle on G74; no guarantee.
- `prepare_g74_windows.ps1` exports the bound parent, disables the present child, then installs a separately signed .4411 package. Rollback re-adds the export; Windows rank can prevent downgrade. Verify binding and persistent child disable; no parent restart. If child absent/disable unconfirmed, stop.
- `start_wifi_after_wpss.ps1` fails closed until `start_wpss_deferred.ps1` implements `-Start`; current G73 script only PING/status. After one start it requires QRTR node13 and locator 0x40/1 before enabling child; timeout leaves it disabled. Late enumeration, service identity and WLFW remain unproven.

## After late START
OBSERVED (user G75/G76): runtime AUTH succeeds; node13 root/SSCTL alive, no45 despite locator/TFTP ready before G76 START. Parent Code43, WLAN disabled. Failed trace/no directory does NOT prove no TFTP requests.
Evidence: `collect/2026-12-08-wpss-after-start/` (AOSP redbull-4.19 icnss2, upstream SMP2P/PDR/sysmon, private FW strings).

INFERRED ranking:
1. Missing SMP2P **channel handshake**, not an invented power bit. DT6409-6443 advertises `wlan` both directions, SMEM269/268. Linux smp2p.c:513 creates name/valid_entries during probe. FW b06+421202 `smp2p_apps_q6_init`, +470ee8/+470f10/+470f38 cannot read/wait/listen; miniport disabled may leave Windows channel absent. Blocking WLAN init is plausible, NOT proven by strings.
2. Missing SSCTL peer-up: sysmon_start sends existing peers AFTER_POWERUP; failed parent may omit this. No proof absent MPSS gates WLAN; do not fake modem-up.
3. Servreg subscription/ACK: icnss main:1857,1912 locates `wlan/fw` then registers listeners. Recovery monitoring, not a proven PD-start command; SSR_ONLY bypass exists. Root111 is not evidence of wlan_pd.
4. Ancillary QMI/MSA lower: Android DMS follows WLFW; icnss main:541-605 sends MSA_INFO/READY after WLFW discovery. Power-save sends are PM paths.
5. Separate PD/TFTP image lowest: b06 contains qmi_platform_task/wlfw handlers; only literal PD path is msm/wpss/root_pd. No exact wlan_pd, wlanmdsp, TFTP/RFSA filename found; absence is not proof.

NEXT: read-only SMEM268/269 headers, version/valid_entries, `wlan` names/values via an audited accessor (not implemented). Missing entry supports #1; present entry weakens it. No bit writes/PAS/reboot.
Alternative: native ARM64 qsocketipcrum send/recv is feasible but ABI/timeouts need audit; current IPC lookup is cache-only. First safe QMI: locator40 GET_DOMAIN_LIST21("wlan/fw"). Register-listener is NOT read-only and needs ACK/cleanup; no restart.
