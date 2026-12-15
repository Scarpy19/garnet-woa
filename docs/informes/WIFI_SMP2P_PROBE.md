# Safe read of WPSS SMP2P items (static, 2026-12-08)

> Historical boot labels: images G42e/G43/G66–G77 and the plan A driver packages were deleted 2026-12-08; `.gNN` sources kept in `the private UEFI source history`. Rebuild an image before rebooting into a G## label.

## Correction to WHEA attribution
- OBSERVED: all qcGLINK maps use `MmMapIoSpaceEx` 0x204 (RW|NOCACHE), incl. whole SMEM (0x11e0c). Probe used 0x202: same memory type. Mismatch unlikely (INFERRED).
- 0-byte file does not locate the fault (unflushed writes). INFERRED: XPU-protected range (partition without APPS) anywhere in 2 MB. UNKNOWN.

## Plan A (preferred): qcGLINK SMEM interface; no new mapping
- Device: interface class `{F9D15453-8335-434C-AA72-FCD925F135F3}`; `IoGetDeviceInterfaces` → `IoGetDeviceObjectPointer` → `IRP_MN_QUERY_INTERFACE` to top of stack.
- Query `{54415E20-5FC4-4938-8958-31966F441C63}`, Size 0x50, Version 1 (exported header says 0). Call InterfaceDereference when done.
- Table (G7 RVA): +20 Alloc 11930, +28 11c50 (writes SMEM), +30 Get 119e0, +38 12850, +40 AllocEx 11a90, **+48 GetEx 11b60**. Call ONLY GetEx.
- `int GetEx(P*)`; P (32 B, zeroed): u32 host@0=13, u32 item@4, u32 size@8 (out), void* addr@16 (out), u32 flags@24=0x40000000 (no legacy/global fallback). 0=OK; negative=absent/error.
- PASSIVE_LEVEL. Items 0x268, 0x269. Require addr!=0, size>=340; read 340 B as aligned ULONGs, print at once.
- Risk: GetEx holds TCSR lock 3 (acquire has no timeout), as normal qcGLINK use. GetEx layout from disassembly; works at runtime (below).

## SMP2P item
`"$SMP"` u32; ver u8; features u24; local u16; remote u16; total u16; valid u16; flags u32; 16×{name[16], value u32} = 340 B.
0x268 = APPS→WPSS (expect `master-kernel`, `wlan`); 0x269 = WPSS→APPS (`slave-kernel`, `wlan`). DT: local 0, remote 13.

## Fallbacks (unused)
Raw map: only `$TOC` page 0x80AFF000 → partition {0,13} → its entries, one page at a time; needs user OK. UEFI snapshot useless (pre-START only, no host argument, not runtime-mapped).

## Result, G76 2026-12-08 (image deleted 2026-12-08; rebuild from `.g76` sources) (plan A, one boot, one sample each)
Tools: `drivers/garnet-smemprobe` (sys 3acf2083… unsigned), `tools/win/smp2p_snapshot.ps1`, `tools/pc/parse_smp2p.py`; data `collect/2026-12-08-smp2p/` (removed 2026-12-10; private removal log). Service deleted. No BSOD: GetEx path works.

| item | pre-START | ~10 s+ post-START |
|---|---|---|
| 0x268 APPS→WPSS | -4 not found | -4 not found |
| 0x269 WPSS→APPS | -4 not found | `$SMP` v1 features 0x1, local 13, remote 0, total 16, **valid 0**, flags 0 |

- OBSERVED: Windows never allocates the host outbound item for WPSS, so no `master-kernel`/`wlan` entry. WPSS created its item with no entries. WLFW 0x45 absent.
- INFERRED: SMP2P handshake never completes; firmware may block WLAN init on it. NOT proven causal.
- UNKNOWN: why qcGLINK skips host 13 (edge table, registry/ACPI SMP2P interrupt list, or init-time failure).
- Next: static RE of qcGLINK SMP2P edge/outbound setup for host 13 before any SMEM write.

## Why 0x268 is absent (static, G7 RVAs)
- OBSERVED: installed INF has `SMP2P_interrupts` count 1 (ADSP only; deliberate at GLINK bring-up). Donor 7280 INF has 4, incl. WPSS `Host=13, Processor=24, irq=2`.
- OBSERVED: tuple → 0x14f7c → 0xdc78 registers IPCC (Processor, irq) with callback 0xe170 → 0xe5d8(host), which allocates the outbound item (340 B). 0xef00 maps (0,13) → 0x268 / 0x269. Creation is lazy: peer interrupt or client create (0xd0c0), not driver start. No ACPI resource needed.
- OBSERVED: qcwlan7280 (package deleted 2026-12-08) calls create(&h, 13, "wlan") (0x14012bb20), accepts -3 (pending); it never ran far enough. qcsubsys has `master-kernel`/`slave-kernel`/`sleepstate` (Code 43 here).
- INFERRED: WPSS kicks signal 2, nobody listens, so no 0x268 and no handshake. `wlan` bits (power save/SoC wake) and `master-kernel` (stop) are not WLFW prerequisites; the negotiated item probably is. Not proven.

## Minimal change (one variable, user OK)
qcGLINK `Parameters\SMP2P_interrupts`: add `1\` Host=13, Processor=24, irq=2, Reserved=0 (DWORD); then `NumSmp2pInterrupts`=2. Reboot, before START. No DSDT/binary change; qcsubsys fix not needed first.
- Pass: after START, 0x268 `$SMP` 0→13 (valid 0 expected) and then check 0x269 entries and QRTR 0x45.
- Risk: qcGLINK also carries ADSP/battery; IPCC registration failure may fail its start. Rollback: count=1.
- If 0x268 appears but no 0x45: next variable is the client entries (qcwlan/qcsubsys start).

## G73 + SMP2P parent Code 43 (boot WPP + registry, 2026-12-08) (G73 image deleted 2026-12-08; rebuild from `.g73` sources)
- OBSERVED (`collect/2026-12-08-g73-smp2p-boot/` (archived: private `collect/ARCHIVED-20261208-wifi-traces.tar.xz`) (archived: `collect/ARCHIVED-20261208-wifi-traces.tar.xz`), msg GUID c1d4df4a 64/65 vs SYS event/state tables): IMAGE_NOTLOADED_IN_UEFI → **WLAN_PATH_FOUND, MAIN_FW_PATH_AVAILABLE** → LOAD_IMAGE_ERROR → COMP_FAILING → RPE restart → UNLOAD_IMAGE_FAILED. G70 good boot: PATH_NOTFOUND → NOT_AVAILABLE → COMP_OPERATING, child enumerated. No SMP2P thread start in the failing trace.
- OBSERVED live: `Enum\ACPI\QCOM0AE2\0\Device Parameters\WPSS\ImagePath=C:\drivers\garnet-wpss\wpss.mbn`, not in active oem33 (.4408) INF: stale from .4409 (deleting a package keeps HW values).
- INFERRED: stale path makes qcsubsys load firmware without PIL_TZ; failure cleanup stops the UEFI-loaded WPSS. SMP2P fix is not the cause (mechanism of the stop UNKNOWN).
- Next, one variable: delete that `ImagePath` value only; reboot G73 (rebuild; image deleted 2026-12-08) (SMP2P Num=2, qcwlan Start=3). Expect NOT_AVAILABLE, parent OK, child, node 13, 0x45. Rollback: restore the value.

## Static review after 3rd G73 boot
- CORRECTION: `ImagePath` was not the trigger. OBSERVED code: with DynamicallyObtainedImageConfig=1, qcsubsys 0x80660→0x7468 reads mapping `Local` values; G70 got 0xc0000034 → PATH_NOTFOUND, boot1 succeeded (oem40 entries) → load → fail. Mappings now verified empty.
- UNKNOWN: why boot 3 still fails (no trace; `C:\drivers\qcsubsys-boot.etl` absent although the autologger session reports it). Registry otherwise matches .4408; remaining delta vs G70 includes SMP2P Num=2.
- Next: Num=1 only, reboot G73 (rebuild; image deleted 2026-12-08); confirm the ETL exists and copy it before any cleanup. Healthy → SMP2P implicated; still Code 43 → decode that trace.

## Root cause of persistent parent Code 43 (Num=1 boot, `collect/2026-12-08-g73-smp2p1-boot/` (archived: private `collect/ARCHIVED-20261208-wifi-traces.tar.xz`) (archived: `collect/ARCHIVED-20261208-wifi-traces.tar.xz`))
- OBSERVED: same chain: WLAN_PATH_FOUND → LOAD_IMAGE_ERROR (0xC0000225) at ~3.3 s → unload/RPE cleanup. qcsubsys 0x7468 reads `Local` from the **device-interface** key of `{9B8EC8E5-7F1B-4970-A38D-51901FECE0A5}` (the WLAN child).
- OBSERVED live: `Control\DeviceClasses\{9b8ec8e5-…}\##?#WPSS#VEN_QCOM&DEV_0A28#…\#\Device Parameters\Local=C:\drivers\garnet-wpss\wpss.mbn`. Source: `qcwlan7280-garnet.inf:81` (oem37, .4402; package deleted 2026-12-08). Persists with the child phantom. G70 good boot: value absent (0xc0000034). Supersedes the ImagePath/Mappings explanations; SMP2P and the UEFI hook not implicated.
- INFERRED: cleanup stops WPSS. 03:19 run survived because .4409 waited for PIL_TZ and never reached load. Whether WPSS is up before 3 s: UNKNOWN (detection=1 does not probe).
- Next: delete only that `Local` value; reboot G73 (rebuild; image deleted 2026-12-08). Also remove line 81 from the repo INF before any reinstall.
