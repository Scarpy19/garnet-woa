# Windows battery (`WIN_BATTERY.md`) — owner (working, G57, 2026-11-29)

**OBSERVED:** Windows battery works. Boot evidence: `the per-boot image history`
(G57 entries). Firmware path: [ADSP_LOAD_PLAN.md](ADSP_LOAD_PLAN.md). All claims below are
boot-separated: do not mix g57dpc, g57boot and the working G57 session.

## BattMngr wire compatibility (static research)

**OBSERVED:** PMIC GLINK uses a 12-byte little-endian `{owner,type,opcode}`
header; BattMngr owner is `0x800A`, request/response type 1, notification
type 2. Linux reference tables describe status `0x01`, notification request
`0x04`, notification `0x07`, info `0x09`, property get/set `0x30`/`0x31`,
and charge-control limit `0x48`. Status is 40 bytes total; property request
is 24 bytes. Static examination of `adsp.b15` and `adsp2.b15` found matching
owner/opcode dispatch; accepted bounds do not prove platform support. Windows
8280 PMIC GLINK constructs `0x01`, `0x09`, and `0x04` requests. Protocol
similarity alone does not prove interoperability; G57 runtime battery result
below is separate evidence.

## 1. Verdict and working configuration

G57 `9de825a2c1d2d4f48204cf0dd780140e0100d685ecf0c14042fb21031898286b`
(image deleted 2026-11-29; recipe now G59 `27f02bc5…` = G57 minus DIAG) = G56f +
five DSDT battery nodes. UEFI has ADSP already running (PIL from UFS modem_a).
Windows side, installed from the **running** Windows over SSH:

| # | ACPI node / INF (OEM instance) | Service | `.sys` sha256 prefix | Role |
|---|---|---|---|---|
| 1 | `QCOM06C2` / `qcipcc8280.inf` (**oem15**, ver 1.0.4195.6501) | `qcipcc` (Boot) | original `bce9d92d`, patched+signed `c7227650` | IPCC transport; **must be the patched binary** |
| 2 | `QCOM06E1` / `qcrpen.inf` (**oem13**) | `QCRPEN` | `eb8daa7d` | reset/power/error notifier |
| 3 | `QCOM0684` / `qcglink7280.inf` (**oem6**; see §7) | `qcGLINK` | `42d59dc4` (signed) | GLINK/SMEM transport |
| 4 | `QCOM068E` / `QcPmicGlink8280.inf` (**oem10**) | `qcpmicglink` | `b6ca4a48` | `PMIC_RTR_ADSP_APPS@lpass` channel |
| 5 | `QCOM062A` (device `BAT0`) / `qcbattminiclass8280.inf` (**oem16**) | `qcbattminiclass` | `11c651ea` | Battery class miniclass |

Full binaries: `qcipcc8280.sys` (orig `bce9d92d…`), `qcrpen.sys`,
`qcglink8280.sys`, `qcpmicglink8280.sys`, `qcbattminiclass8280.sys`;
`qcglink8280.inf` uses `Include=wdmaudio.inf` (inbox, not copied).
`QCOM061B`, `QCOM06E0`, `QCOM060D`, `QCOM0696` are intentionally absent;
`qcsubsys8280.inf`, `qcpilext8280.inf`, `qcsubsys_ext_adsp8280.inf` are **not
installed** — their `SubsysUefiLoadedImageAction=2`, `ADSPRestartEnabled=1` and
`FreeReservedMemory=1` would restart the UEFI-loaded ADSP. Original Qualcat
catalogs stay byte-identical (MS WHQL); test-signing applies only to the patched
qcipcc (`drivers/qcipcc-patch/README.md`: signed sys `c7227650532845d05…`,
staged INF `3366cf49…`, catalog `a5c1dc22…`).

Per-boot log result: all five devices OK, Battery class
`Qualcomm(R) Power Management Battery Miniclass Device` OK;
`Get-CimInstance Win32_Battery` → Name `N16_5100mah`, 88 %, BatteryStatus `2`
(AC), DesignVoltage `4285`; `%Interrupt=0`, `%DPC=1.2 %`. Session report not
transcribed in the log: 4273 mV, 16613/18878 mWh (verify before reuse).

## 2. ACPI nodes (G57 DSDT = G59 DSDT)

`Silicium-ACPI/Platforms/Xiaomi/garnet/DSDT.usb5.g57.dsl`, source copy
`DSDT.usb5.g57.src`; AML 2230 B sha256
`394e8a801dfe60ea431128e311163e855ee2df7748013132c98d791e2e2b55a7`.
Five plain `ACPI\QCOMxxxx` devices under `\_SB`: **IPCC** `QCOM06C2`
(`Memory32Fixed 0x0ED18000/0x1000`, one level/high/exclusive GSIV **261** =
SPI 229+32), **RPEN** `QCOM06E1`, **GLNK** `QCOM0684`, **PMGK** `QCOM068E`
(`_STA=0x0B`, empty `_CRS`), **BAT0** `QCOM062A` (`_STA=0x0F`, empty `_CRS`);
`_DEP` chain IPCC→RPEN→GLNK→PMGK→BAT0. No `_SUB` alias (plain HIDs do not
select on it), no donor `ABD`/UCSI methods, no invented SMEM `_CRS`, no
`QCOM061B`/`QCOM06E0`/`QCOM060D`.

DT-backed values (OBSERVED `garnet.dts`): SMEM `0x80900000/0x200000`;
ADSP GLINK remote PID 2, label `lpass`, mbox client 3/signal 0; SMP2P host 2,
IPCC client 3, signal 2; PMIC channel `PMIC_RTR_ADSP_APPS`. X13s donor
(`misc_lenovo-thinkpad-x13s_dsdt.dsl:36096`) has GLNK `_DEP{IPCC,RPEN}`, no
`_CRS`/IRQ — do not copy its `0x105/0x106/0x107/0x384` IRQs or `0x17C0000C`.

## 3. GLINK registry profile (qcGLINK service key)

`HKLM\SYSTEM\CurrentControlSet\Services\qcGLINK\Parameters`:
`Version=1`; `HWMutexReg_PA=0x01F40000`, `HWMutexReg_Size=0x20000`;
`TZ_WONCE_PA=0x01FD4000`, `TZ_WONCE_Size=8`;
`IPC_REGISTER_PA=0x0ED1800C`, `IPC_REGISTER_Size=4`;
subkey `SMP2P_interrupts`: `NumSmp2pInterrupts=1`, entry `\0` =
`Host=2`, `Processor=3`, `irq=2`. Donor `RPM_MSG_RAM_PA=0x00778000/0x7000` is
removed (stale INF pair; not queried by the binary). IMEM `0x146AA000` and AOP
`0x0C300000` are unverified substitutes — rejected. Script:
`tools/win/Set-GarnetGlinkStage1.ps1 -Apply -AllowInferredTzOnce` (from
`C:\drivers\stage1\`, elevated; `-WhatIf` first). Wrong MMIO values can WHEA.

Mandatory init path (OBSERVED static RE of `qcglink8280.sys`, VA base
`0x140000000`, version 1.0.4195.6500): service `Parameters` open → `Version=1`
→ HW init `0x140012550` queries the six registry values above (each missing →
`0xC0000034` `STATUS_OBJECT_NAME_NOT_FOUND`) → `SMP2P_interrupts` subkey,
`NumSmp2pInterrupts`, `\0\{Host,Processor,irq}` → `WdfIoTargetOpen` by name
`\Device\IPCC` → `WdfIoTargetQueryForInterface`. `\Device\RPEN` is opened only
by the LB server; `Smp2pClientLbEnable` is non-fatal. On G57 with TZ_WONCE set,
code 31 / `0xC0000034` remained a **boot-order race** (one boot, 15:22:11 RTC):
qcGLINK started before `\Device\IPCC` existed. Manual disable/enable of
`QCOM0684` → Running, device OK, no storm.

**TZ-once evidence (boot-separated):** G57 dump has `SIII` header at RAM
`0x80AFF320` = `53494949 00002000 00009080 00000000 85020000` (size
`0x200000`, SMEM base `0x80900000`, max items `0x285`; also at
`0x80246250/0x80246258`, owner UNKNOWN; not in OCIMEM `0x14680000`). G58
`478ab646` (no battery nodes) read-only `KEP: tz=0000000080AFF320` from TCSR
`0x01FD4000` (TCSR base `0x01FC0000+0x30000`) → **TZ_WONCE_PA CONFIRMED**; it is an 8-byte pointer register, not
SMEM itself. qcGLINK `0x1400128b8` maps PA, reads the first UINT64, checks
magic `0x49494953`, then maps the header's 64-bit PA + 32-bit size as SMEM.

## 4. Why the original qcipcc stormed — root cause and patch

OBSERVED static RE (full RVA inventory in `_qcipcc_re.md`, ready to archive / snapshot #7):
`qcipcc8280.sys` hard-codes `MmMapIoSpaceEx(0x400000, 0xfd000, 0x204)` and a
4-entry GSIV table `0x105/0x106/0x107/0x384`; it ignores `_CRS` MMIO
`0x0ED18000/0x1000`. Client blocks are `mapped_va + ((8+client*0x40)<<12) +
reg`: client 0 at `+0x8000`. ISR reads `+8`, writes `value|0x80000000`, and
returns TRUE unconditionally; DPC reads RECV_ID `+0x10`
(`client=id>>16`, `signal=id&0xffff`), writes `+0x1c` only when a callback is
registered, then unmasks. On garnet the real level source was never acked and
`+0x1c` was not written on the no-callback path → reassert. The query
interface GUID `{21E230EE-F762-4E86-AF75-0AA920EF6422}` (same bytes as
`2130e2ee-62f7-4e86-af75-0aa920ef6422`), size `0x50`, version 1, is used by
qcGLINK via `WdfIoTargetQueryForInterface`; magic `IPC2` = `0x50494332`.

**Patch (verified live):** map `0x0ED10000/0x9000` so client 0 lands at
`0x0ED18000`; skip the out-of-page probe at `+0xfc000`. Exact patch bytes,
hashes, signing and rollback: [drivers/qcipcc-patch/README.md](../../drivers/qcipcc-patch/README.md). G57 3rd boot with oem15: no storm
(`%Interrupt=0`, `%DPC=0`), qcipcc Running, RPEN OK.

qcGLINK TX doorbell: `IPC_REGISTER_PA` is mapped but no `str` to that VA occurs
in the TX path; INFERRED: doorbell is sent through the qcipcc interface with
client 3 / signal 2 (SMP2P entry). Edge `lpass` hard-codes remote PID 2 and
FIFO size `0x1000`; items 478 control, 480 ADSP FIFO (479 = local edge).
Hardware mutex at `0x01F40000` polls 32 dwords with no timeout → misconfigured
signalling is a **silent stall**, not a bugcheck.

## 5. Dumps (boot-separated, conclusions now superseded by the fix)

- `dumps/ramdump_g57dpc_9de825a2_20261129_190106` (archived 2026-12-08: `dumps/ARCHIVED-20261208-closed-dumps.tar.xz`) — 50/50 regions, no
  `.partial`, `RST_STAT=0x42` (forced). Kernel PA `0x800000000`, VA
  `0xfffff80151a00000`, PDB `7A245C55-B380-53FE-370F-D9643AD7FE5A` age 1,
  root `0x806ea000`. `KiBugCheckData` `0x133`, P1=`0` (single DPC/ISR timeout),
  P2=`0x501`, P3=`0x500`; CPU0 `DpcRoutineActive=1`; stack word
  `qcipcc+0x2ee8` (after `KeReleaseSemaphore`), not a validated PC
  (PRCB/thread/triage detail in snapshot #9). Loaded: qcipcc
  `0xfffff8014f120000/0xd000`, qcrpen `0xfffff8014f130000/0x47000`, qcGLINK
  absent (178 modules). IPCC MMIO not in dump. **Then:** culprit UNKNOWN,
  storm not proven. **Now:** explained by the hard-coded `0x400000` mapping.
- `dumps/ramdump_g57boot_9de825a2_20261129_192146` (archived 2026-12-08: `dumps/ARCHIVED-20261208-closed-dumps.tar.xz`) — **separate boot**, no
  bugcheck (`KiBugCheckActive=0`, five zero qwords), 50/50, `RST_STAT=0x42`;
  kernel VA `0xfffff80110400000`, build field `0xf000585d` (22621; WinRE vs
  normal unknown). 126 modules: qcipcc `0xfffff80576450000/0xd000`, qcrpen
  `0xfffff80576460000/0x47000`, qcGLINK `0xfffff805765c0000/0x3f000`. CPUs 0/1
  `DpcRoutineActive=1` with cumulative IRQ counts 14130338/8108229 (not
  IRQ-specific); routines `Wdf01000+0x83250`, `nt+0x2f1ff0`.
  SMEM `$TOC` `0x80acf000/0x30000`: item 478 descriptor `0x80acf030/0x20`,
  479 AP FIFO `0x80acf060/0x4000`, 480 ADSP FIFO `0x80ad31d8/0x4000`;
  descriptor words `0,8,0,8` (tail/head 0/8 both); both queues start with
  GLINK `VERSION`, version 1, features 7, **unconsumed**; SMP2P item 443
  present, 429 not found. **Then:** no bugcheck, source unidentified;
  **now:** consistent with wrong client/signal, not proof of GLINK success.
- Both dumps trimmed to metadata after analysis (parent, 2026-11-29); never
  upload. Dump contents are cited, not copied.

## 6. Install, verify, rollback

From running Windows only: copy the five unchanged Qualcomm folders to
`C:\drivers\<name>`, then `pnputil /add-driver … /install` in the order of §1,
`pnputil /scan-devices`. For GLINK (row 3) use the kit package instead:
`tools/win/install-drivers.ps1 -Package qcglink7280` ([driver kit](../DRIVER_KIT.md)). Keep catalogs valid; only the patched qcipcc uses the
test cert (`CN=GARNET TEST SIGNING 2020`, `New-FileCatalog` + `Set-AuthenticodeSignature`,
`Write-VolumeCache C` after staging). Check `pnputil /enum-devices` Started/no
problem code; `Get-Service qcipcc,QCRPEN,qcGLINK,qcpmicglink,qcbattminiclass`;
then `Get-PnpDevice -Class Battery`, `Win32_Battery`,
`powercfg /batteryreport /output C:\battery-report.html`. Loaded driver ≠
working channel: `QCOMBATTMGR` + non-zero battery data is the proxy.

Rollback: boot G48 `d54d3751…` (no ADSP; G58 deleted 2026-11-29) and remove the five driver
packages/registry profile from running Windows; restore the saved `.orig`
qcipcc image or `pnputil /delete-driver oem15.inf /uninstall /force`. Never use
qcsubsys/qcpil as recovery (restarts ADSP). No offline DISM, no restore points.

## 7. Open items

- **GLINK boot-order race (workaround retired):**
  - OBSERVED (static): qcipcc creates `\Device\IPCC` in EvtDeviceAdd
    `0x1400015c8` (AssignName `0x140001768`); qcGLINK EvtDeviceAdd `0x14003a5c0`
    → `0x14000ff48` opens it by name (`WdfIoTargetOpen` `0x14001011c`), no retry
    → `0xC0000034` = code 31. `\Device\RPEN` is opened later via interface
    arrival `{59752ED7-B9D5-4121-818D-C69F1E667015}` (has retry).
  - OBSERVED (live): qcipcc `Start=0` group Filter (boot start); qcGLINK/qcrpen
    `Start=3`. Race seen once (boot 15:22:11 RTC = first G57 boot after qcipcc
    oem10→oem15; Kernel-PnP 400/430/410 reconfigured `ACPI\QCOM06C2\0` then).
    3/3 later clean boots (15:57:45, 16:01:03, 16:04:04) OK without action.
  - INFERRED: risk only on the first boot after qcipcc (re)install. `_DEP` does
    not order AddDevice; donors (X13s, SP12, devkit, X1E) use the same `_DEP`.
  - Former workaround `GarnetGlinkBootFix` startup task: RETIRED 2026-12-10.
    If QCOM0684 shows code 31 after (re)installing qcipcc, reboot once more or
    run `pnputil /restart-device "ACPI\QCOM0684\0"`.
- **GLINK package (current, OBSERVED 2026-12-10):** kit `qcglink7280`
  (mutex-patched G7, DriverVer 1.0.4195.6501, signed SYS `42D59DC4…`) is a
  normal PnP package (oem6); old oem14 and both Garnet GLINK tasks were removed.
  Two G82 boots verified GLINK, battery, Wi-Fi and BT without bugchecks. Current
  driver inventory: [`WIN_CLEANUP.md`](WIN_CLEANUP.md); evidence: per-boot log
  entries 202–203. Install: [driver kit](../DRIVER_KIT.md).
- Clean recipe G59 `27f02bc5…` DONE (G57 minus DIAG; 3 boots + 10.9-min standby,
  chain OK, ADSP charging through standby). Longer soak optional; publish pending user OK.
- VBUS/OTG source option B parked after G53/G55.
- Superseded ChargerEx gauge design: archived (snapshot #7).
- **G50 / `fv=0x83` charge-voltage investigation: DISCARDED.** G50 was built to
  read charger register +0x58 and determine whether `fv=0x83` meant ~4.47 V
  (safe) or ~4.91 V (overcharge). With ADSP stock firmware running via PMIC
  GLINK, the ADSP controls the charger IC directly — identical to Android. No
  Windows code path overrides it. Investigation moot; `fv=0x83` left as-observed.
