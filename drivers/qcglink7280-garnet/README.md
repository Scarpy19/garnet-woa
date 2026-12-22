# G7 GLINK replacement — static review, 2026-12-07

> Historical pre-test review. Current package and status: [WIN_BATTERY.md](../../docs/informes/WIN_BATTERY.md) §1; install: [driver kit](../../docs/DRIVER_KIT.md). Install/bootfix notes below are superseded.

**Verdict: GO for one controlled GLINK-only compatibility experiment; NOT proof of battery preservation or WPSS negotiation.**
No binary patch needed. Keep G66, client24-patched IPCC and existing ADSP-only SMP2P profile.
No device accessed; only files in this directory written. OBSERVED below = binary/file evidence.
Parent-supplied runtime context: patched IPCC booted, battery live; not independently measured here.
Selected disassembly and registry xrefs retained in evidence.txt; all addresses below are RVAs.

## OBSERVED — configuration and ACPI

G7 = yupik `Drivers/SOC/Buses/GLINK/qcglink7280.sys`, INF 1.0.4056.4400.
G8 = `downloads/win_battery_plan_20261129/qcglink8280/`, INF 1.0.4195.6500.
Original/staged G7 SHA256: `f5310c867ac725f7d7c167b8e2f23df3e8539cc2654ba7eb6eb65f9a5974f416`.
G8 SHA256: `6a52408f765d3c261353ab15430f8a7298a5d1d50d0d9ade24a4b26f65fe5cb0`.
Both services are **qcGLINK** (not qcglink7280); same KMDF 1.33 requirement.
G7 INF donor HID QCOM0A84 → staged INF **ACPI\QCOM0684 only**, DriverVer 12/07/2026,1.0.4195.6501.
INF version is package ranking only; binary remains original G7. New catalog/signing required.

Both binaries read the same registry names; no new mandatory G7 setting:
- `Parameters\Version`: mandatory DWORD, must be 1; no successful missing-value default.
- `HWMutexReg_PA/Size`, `TZ_WONCE_PA/Size`, `IPC_REGISTER_PA/Size`: mandatory DWORDs, no fallback addresses.
- `Parameters\SMP2P_interrupts\NumSmp2pInterrupts`: mandatory DWORD; enumerates numbered subkeys.
- Each numbered subkey reads mandatory DWORD `Host`, `Processor`, `irq`; **Reserved is not read**.
- `Parameters\Smp2pClientLbEnable`: optional DWORD, missing/query failure becomes 0.
- `RPM_MSG_RAM_PA/Size` are not read by either binary. No registry edge-table extension exists.
G7 name/query xrefs: Version 0x1566c; six hardware keys 0x122e0/12330/12458/124a4/125d4/12620;
SMP2P count 0x15058, tuple 0x14db4/14e1c/14e70, optional LB 0xfbe4.
Corresponding G8 hardware xrefs are +0x3c0; generic DWORD helper G7 0x14c60/G8 0x15020.

Staged Garnet_Parameters contains the entire proven profile:
Version=1; HWMutexReg=0x01F40000/0x20000; TZ_WONCE=0x01FD4000/8;
IPC_REGISTER=0x0ED1800C/4; NumSmp2pInterrupts=1; \0 Host=2,Processor=3,irq=2,Reserved=0.
Donor Glink_Reg section/writes removed; no RPM keys, WPSS SMP2P tuple, or donor 0x17C0000C.
Existing extra numbered registry subkeys are ignored when count=1; this INF does not delete user settings.
ImagePath-only deployment preserves Parameters byte-for-byte; verify against this profile before use.

Current GLNK has QCOM0684, UID0, _STA=0x0f, _DEP{IPCC,RPEN}, **no _CRS or _DSM**.
No additional ACPI evaluation/resource requirement found in G7's traced add/prepare paths.
Both use named \Device\IPCC; RPEN is an optional loopback-server path, not battery transport setup.
No fixed donor physical MMIO PA found in G7 mapping paths: hardware maps use registry; SMEM maps use TZ header.
G7 0x1251c reads the UINT64 TZ pointer, maps 24-byte header, checks SIII, takes base/size from header.
SMEM also remaps that header via the TZ pointer (0x13cc0); no hard-coded SMEM base substitution.
Wrong/missing MMIO/header still risks WHEA, null mapping dereference or explicit bugcheck; not sandboxed.

## OBSERVED — interfaces and ADSP

IPCC query GUID **{2130E2EE-62F7-4E86-AF75-0AA920EF6422}**, size0x50/version1, identical G7/G8.
G7 query at 0x10030–10044; callback/TX use returned function pointers, not donor IPCC register layout.
GLINK device-arrival GUID **{F9D15453-8335-434C-AA72-FCD925F135F3}** identical.
PMIC consumer query GUID **{DC424AEC-4D0F-4A41-8EA6-B33F4CCADF28}**, size0xc0/requested version1.
PMIC query confirmed at 0x2194–21a8. G7/G8 both export this GUID with the same 0xc0 callback layout.
Nuance: exported INTERFACE header Version is zero-initialized in BOTH binaries; consumer requests1 in BOTH.
Do not mistake that shared header detail for a new G7 version mismatch.
Other identical exports: {54415E20-5FC4-4938-8958-31966F441C63} size0x50/header version0;
{42398493-37B3-412A-B8D3-098A9ED09C84} size0x60/version1;
{4A60E393-4254-45E0-B0E4-0CCCF257C3BC} size0x70/version1.
G7 add-query sites 0x39c50/39fa0/3a0d0/3a27c; G8 corresponding sites +0x1000.
Battery miniclass contains neither GLINK arrival/query GUID: its dependency is through unchanged qcpmicglink.

ADSP table row is identical after relocating string/function pointers: `lpass`, PID2, FIFO **0x4000**,
MTU0x1000, IPCC client3/signal0, no special initializer. G7 row0x21598/G8 row0x22598, stride0x38.
Correction to WIN_BATTERY prose: **0x1000 is MTU, not table FIFO size**.
G7 replaces G8 spss/8,lpass/2,dsps/3,cdsp/5 with mpss/1,lpass/2,cdsp/5,wpss/13.
Thus this is NOT an ADSP-only binary test and also attempts inactive MPSS/CDSP edges.

## OBSERVED / INFERRED — WPSS startup and shared risks

WPSS row0x21608: PID13, FIFO0x4000, MTU0x1000, client24/signal0.
Fixed four-edge initialization loop0xcb54–cd60 runs even without a Host13 SMP2P registry tuple.
0xb850 allocates/reuses PID-scoped **478 (32-byte control), 479 (local FIFO0x4000)**.
0xc238–c27c looks up **480 (remote FIFO)**; AP does not allocate that FIFO in this path.
Alloc flag0x40000000 prevents fallback to legacy global allocation on partition lookup failure (0x11b18).
Partition allocator0x13340 accepts host13 (<16); missing partition returns failure.
New items consume AP/WPSS partition free heap plus allocation headers/alignment (~0x4040 uncached bytes).
G66 PIL success alone does not establish that partition's free space or remote FIFO contents.
Allocation takes shared SMEM hardware mutex; 0x13e40–e50 polls without timeout.
WPSS allocation failure clears that edge and advances loop; ordinary registration failure also skips edge.
0xcd14 calls IPCC registration wrapper0x6d58, then enables via0x6e50; both use row client24/signal0.
ADSP occurs before WPSS; loop returns success after all rows (0xcd64).
Remote FIFO absent: receive/init helper returns without waiting; callback retries discovery.
INFERRED: silent WPSS alone should leave WPSS unnegotiated, not fail ADSP; no remote-response wait in this init path.
**But mutex stall, shared heap corruption, malformed remote FIFO/assert, or interrupt storm can still break battery/system.**
No global safety guarantee or runtime timeout guarantee follows from per-edge failure handling.

## Installation / rollback notes — staged only

Preferred first test: **ImagePath-resolved file replacement**, like the archived `install_qcipcc_c24.ps1`, not INF rebinding.
Before mutation, export Services\qcGLINK, record ImagePath, resolved filename/hash, Parameters and existing OEM INF.
Back up exact resolved G8 file once to a unique protected directory; never overwrite that backup.
Copy staged G7 to a separate C:\drivers staging directory; sign with existing GARNET TEST SIGNING 2020 certificate;
validate signature, record post-sign hash (it differs from original hash above), then copy over resolved ImagePath target.
Preserve service name/ImagePath, IPCC binary, Parameters, bootfix task, G66 ACPI and all downstream drivers.
Use running Windows only; flush volume; coordinate next boot with parent/user. Do not bounce shared battery stack blindly.
Alternative INF install: create/sign fresh catalog first, then pnputil /add-driver /install; rank/version alone isn't proof of binding.
Rollback: restore exact backed-up G8 bytes to same target, flush, coordinate boot; verify original hash/service/battery.
If INF was rebound, additionally restore original G8 package binding and saved service configuration/Parameters.

## Observation without MMIO probing

Record QCOM0684/068E/062A problem codes/status, qcGLINK/qcpmicglink/qcbattminiclass state and live battery updates.
Bootfix only restarts failed QCOM0684 after IPCC readiness; it does not prove any edge negotiated.
WPP providers embedded in G7: **{C37A7356-C3D3-45A7-B991-01C0403E5918}** normal,
**{E98045AD-4058-444C-A751-97157605BBF8}** error, **{A77E292C-44CF-4821-907A-93AC09231A2D}** auxiliary.
Capture ETL with logman/tracelog, all flags/level5, starting before device initialization; staged INF retains donor WPP setup.
Additional ETW provider **{57E95397-C84E-4F53-9473-56207AAA5938}**, EtwRegister0x159bc; raw ETW payloads require schema validation.
WPP needs matching G7 PDB/TMF to decode reliably; none supplied. Raw ETL/Running is NOT validated WPSS evidence.
DbgPrint/DbgPrintEx paths exist; capture with an already-approved kernel debugger/DbgView, no physical-memory reads.
UNKNOWN: usable live VERSION/ACK decoding without matching symbols; no persistent per-edge negotiated-state registry key found.
Acceptance requires edge-labelled PID13 VERSION/VERSION_ACK and link-up evidence from decoded trace or a validated read-only
GLINK link-state observer using the exported API. Missing decoder/observer is a telemetry gate, not license to claim negotiation.
UNKNOWN: live G7 battery continuity, WPSS readiness/heap availability, any SSR consequences; no router/WLAN activation justified yet.
