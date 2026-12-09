# Garnet Windows Bluetooth UART: candidate design

**Works on G63; recipe G65 (2026-12-07).** Supersedes the earlier "Not boot-ready"
/ no-device-access scope below. Hardware observations:
`BT_HW_FACTS.md`; packages and version selector: § "Package search/provenance" below.
RVA = image virtual address minus `0x140000000`; donor 7280 RVAs are not 7180.

## Result (2026-12-07)

**Native BT WORKS on G63 + miniPEP 0.2.6 (`oem23.inf`) at 3 Mbaud** — SE5 RCG 48 MHz via qcuart control idx 6 (`GccS5Mapped=1`, `LastIdx=6`, `LastStatus=0`, `Sets=3`); QCOM0871 + QCA_SHB OK; native BT PAN `ssh garnet` (<WIN_BT_IP>) primary, ESP32 fallback; 1 MiB SCP 35.5 s. Supersedes "Not boot-ready"/blocked scope above for connectivity. Full boot evidence and registry/config: `the per-boot image history`. BDADDR now set from patched NVM tag 2 to `<GARNET_BT_MAC>` (`RandomBTAddrEnabled=0`); previous `<random-registry MAC>` was the random-registry result (§ "Garnet BT package"). Open: Android-side address confirmation, 3.2 Mbaud blocked (51.2 MHz absent from qcuart table), clean recipe image (G63 minus DIAG prints), IBS/power soak.

## OBSERVED

- Public Qualcomm 7180 donor: [miatoll DSDT](https://raw.githubusercontent.com/Project-Silicium/Silicium-ACPI/f50bc115dccdea12e44efb550fd783d1daafc739/Platforms/Xiaomi/miatoll/Decompiled/DSDT.dsl),
  saved as `downloads/sc7180_acpi_20261207/miatoll-DSDT.dsl`, SHA256
  `8ae8f4bd30c605f2fae1f9d99f60c94ecd843fda5f90b8aac0a35395f36c0a53`.
  This is a phone donor, not a confirmed SC7180 Windows laptop.
- Donor lines 77, 37795-37865, 54196-54229: `PSUB="IDP07180"`;
  UART QCOM0818 UAR4 UID 4 with memory, interrupt, optional GPIO interrupt;
  BT QCOM0871 `_SUB` aliases PSUB, depends on PEP, PMIC, UAR4 and has
  UartSerialBusV2 115200, 8N1, hardware flow, `0xC0`, exclusive. Another
  UART UARD has UID 9. Donor addresses, pins and power providers are not garnet.
- `7180_CLS_200.0.32.0_qcuart7180.inf:30,42-47` binds QCOM0818 and
  configures `Instance\4` EnableDma=1; `Instance\9` EnableDma=0. `_UID`
  matching that registry instance is plausible, **not yet traced in binary**.
  UART provider is used by donor BT serial resource; its behavior on garnet
  has not been tested. `BT_NATIVE_RE.md:225-238` resource and PoFx RVAs
  are for **7280**, not proof of 7180 implementation.
- BT INF lines 36-45 accepts `SUBSYS_{CDP0,IDPS,CDPA,MTP0,MTPA,IDP0,
  IDPA,CLS0,CLSA,CLSB}7180`; `IDP07180` is included, so no INF edit is
  necessary for that candidate `_SUB`. INF lines 99-116 specify 3.2 Mbaud,
  default 115200, RadioGPIOControled=0, SWInBandSleepEnabled=1.
- 7180 BT binary RVA `0x1bd44-0x1bd50` compares 0x302 and selects the
  `crnv32.bin` string at RVA `0x4d968`. This does not prove product 0x0a
  acceptance, board selection or successful download.
- Android vs CAB `crnv32.bin`: 5580 vs 5407 bytes; SHA256 respectively
  `504ec3f4a953cb518329cbfe18cc4ff495e80efe75f92b7f517938582d70624a`
  and `4b6b322f18762faef5204f2cb936f7d761546b303c40b443f37fbd4fa1ce2748`.
  Android vs CAB `crnv32u.bin`: 5588 vs 5407 bytes, SHA256 respectively
  `e327be1ec476aed0c02ae6b45163918e1a7dffde914eedd22d0edd53a325f7c1`
  and `725e2f8595eaa6f2463130f0d328145e3cbf8629f2ada363e290995c280c50c0`.
  All differ; neither filename proves board calibration or address safety.
- G60d votes four LDOs and queues UART `0xFC`; SW_CTRL goes high. This is
  not proof of electrical waveform, firmware download or sustained HCI.
  Current minipep matches only SP12; it is not a UART/BT power manager
  (`drivers/minipep/minipep.c`, `BT_NATIVE_RE.md:117-125`).

## INFERRED: draft only

Candidate `UAR9` UID 9 may select DMA-disabled instance; verify exact 7180
registry mapping and serial controller support before use. `IDP07180` is
the donor's supported subsystem string, not an assertion of board identity.
No wake GPIO in initial draft: GPIO17 is also RX and Android wake is not yet
translated into a safe Windows GPIO interrupt contract. No `_PRW` claims.

```asl
Device (UAR9) {
    Name (_HID, "QCOM0818")
    Name (_UID, 9)
    Name (_CCA, Zero)
    Name (_DEP, Package () { \_SB.PEP0 })
    Name (_CRS, ResourceTemplate () {
        Memory32Fixed (ReadWrite, 0x00A94000, 0x00004000)
        Interrupt (ResourceConsumer, Level, ActiveHigh, Exclusive) { 390 }
    })
}
Device (BTH0) {
    Name (_HID, "QCOM0871")
    Name (_SUB, "IDP07180")
    Name (_UID, Zero)
    Name (_DEP, Package () { \_SB.PEP0, \_SB.UAR9 })
    Name (_CRS, ResourceTemplate () {
        UartSerialBusV2 (115200, DataBitsEight, StopBitsOne,
            0xC0, LittleEndian, ParityTypeNone, FlowControlHardware,
            0x20, 0x20, "\\_SB.UAR9", 0, ResourceConsumer, , Exclusive, )
    })
}
```

Candidate minipep: retain SP12 behavior; recognize UAR9 and possibly BTH0
only after tracing each 7180 registration and callback contract. F0-only,
no-op power is an experiment, not a real power provider. Never report success
for an unsupported clock/performance request; reject it or implement it.
UEFI clock 7.3728 MHz may not sustain 3.2 Mbaud; do not assume fixed clock
works. The preloaded SE UART firmware does not prove Windows preserves it.

Initial NVM choice: unmodified matching Windows CAB as controlled baseline,
not proof safe or correct for garnet. Do not copy Android NVM or manufacture
a BDADDR; determine source, per-device provisioning and parser behavior
before radio use. Android reports `fetch_persist_bdaddr` (`BT_HW_FACTS.md`).
Leave package IBS setting at 1 until trace proves disabling is supported.

## UNKNOWN / blockers

- 7180 binary resource parser, UID-to-Instance mapping, PoFx registration,
  result without a claiming PEP, component F/performance-state waits, and
  clock/pin ownership or reprogramming; GENI reset/reinitialization and
  firmware preservation. Donor 7280 RVAs cannot answer these for 7180.
- Whether 7180 BT sends 2400/0xFC/0xC0 pulse; whether RadioGPIOControled=0
  bypasses every PEP or `_DSM` call; IBS=0 viability; product 0x0a rejection,
  NVM/BDADDR override and calibration. None established by string presence.
- Two-radio `bthport` enumeration, radio selection and PAN persistence are
  not established here; do not promise concurrent operation. USB Bluetooth
  dongle is the SSH/PAN link: installing a second stack may break it.
  Use a separately validated non-Bluetooth management link or local control;
  stage packages first and preserve offline recovery before enabling BTH0.

## Proposed Windows sequence, only after blockers resolved and approval

1. Keep current RAM-boot image and USB BT dongle as fallback; establish an
   independent non-BT management path. Record existing published INF names,
   device instance IDs and radio state. Avoid remote-only irreversible steps.
2. With test signing enabled, sign altered minipep and any altered INF catalog
   using existing test certificate; stage UART, BT transport and QCA_SHB
   extension with `pnputil /add-driver` from running Windows over SSH.
   No INF edit needed with supported `_SUB`; any INF edit invalidates its
   vendor catalog and requires a newly generated, test-signed catalog.
3. Boot a separately reviewed RAM image, install/bind UART first, then BT,
   then verify QCA_SHB extension binding and actual radio/HCI functionality;
   driver started alone is not proof. Verify identity/address privately.
4. On failure, return to previous RAM image, use independent access to
   disable/remove only newly added device/driver packages (`pnputil` using
   recorded published names), restore prior minipep; retain dongle stack.
   Do not delete shared drivers or touch Android/UFS partitions.

## 7180 binary follow-up: partial resolution, 2026-12-07

**Scope:** static disassembly, no execution; image base `0x140000000`.
UART SHA256 `1036234402ef1641ab72540c1143dc0fba41c04e2eff1d9e78ba696cf6af39f5`;
BT SHA256 `2610f59eaff1cbe62d173d8099163d4429a62baaa31dfde645f867ec13e63a5f`.
Earlier candidate remains **blocked**; no unsupported hypothesis is resolved
merely because a string or import exists.

**OBSERVED — resolved narrowly:**
- UART `0x10fec-0x11070`: calls `PoFxRegisterDevice`; zero saves the handle
  and calls `PoFxStartDevicePowerManagement`, nonzero skips both and returns
  the status. Windows' result when no PEP claims this device is **unknown**.
- UART `0x10c88-0x10cdc`: calls `PoFxActivateComponent` or
  `PoFxIdleComponent` with component 0 and flag 1. There are calls to
  `KeWaitForSingleObject` at `0x40b0` and `0xf484`, but their relationship
  to component/performance callbacks has not been established.
- UART `0x10cf0-0x10e98`: if a PoFx handle exists, sends
  `PoFxPowerControl` GUID `3404daac-8e2c-41e4-8458-3158e5ad442b`;
  input is two DWORDs `(0, argument)`, 8 bytes; output is 12 bytes. It
  reports true only for NTSTATUS zero and output DWORDs `(3, 0, argument)`.
  Otherwise it returns false. Callers `0x7608`, `0x76e8` send 1 and 0,
  respectively, and turn false into -1. Their full runtime role is unproven.
  Existing minipep returns `STATUS_NOT_SUPPORTED` for this notification.
  A no-op success with zero output is **not** sufficient for these callers.
- UART `0xbf58-0xc110`: looks up `ClkrgmBase` and `UartInstance`, computes
  platform-specific offsets, and calls `MmMapIoSpaceEx` on the former with
  protection `0x204`. Associated labels include `GCC_BLSP_UART_APPS_*`
  and `GSBI_UART_APPS_*`. This identifies an own-MMIO clock-manager path,
  not proof that this path runs on garnet or programs SE5 rates. These are
  legacy-family labels, **not** evidence of GENI compatibility.
- UART `0xf58c-0xf7ac` constructs `Instance\` plus decimal string of its
  integer argument using `RtlIntegerToUnicodeString`; `0xf608` references
  `EnableDma`. Caller `0xee88-0xee94` supplies context field `+0x30`.
  Its derivation from ACPI `_UID` has not been traced. Thus UID 9 → instance 9
  and DMA-free operation are still hypotheses, despite donor convention.
- BT registry option `SWInBandSleepEnabled` xref `0x10550`, default/error
  copy destination context `+0x1ac` at `0x105ac-0x105bc`. At
  `0x16ff4-0x17000`, nonzero calls `0x253e0`, zero skips that call.
  This resolves one enable branch only; safe IBS=0 is not established.
- BT `RadioGPIOControled` xref `0xe9d8`, default/error copy destination
  `+0x19c` at `0xea2c-0xea44`. At `0x16fc0-0x16fe4`, nonzero calls
  `0xbda8` and sets a state byte; zero skips it. At `0x2265c-0x2268c`
  the same field guards another call to `0xbda8`. The helper's interface,
  successful-registry dataflow and other control paths are not resolved.
- BT `BdAddr` xref `0x1c2cc-0x1c2d8` invokes helper `0x32dc0`; failure
  takes another path `0x1c32c-0x1c420`, then six bytes are handed to
  helper `0x144b0` at `0x1c480-0x1c488`. Source and generated bytes are
  not yet established; the string alone is not proof of registry semantics.
- BT import table contains no direct `PoFx*` import. This does not exclude
  indirect WDF, ACPI IOCTL or PEP interaction.

**UNKNOWN — still blocking:**
- Baud-to-clock calculation, whether SE5 GENI register protocol is supported,
  actual GCC writes, parent-clock ownership and any safe fixed frequency;
  neither 7.3728 nor 102.4 MHz can yet be declared usable at both rates.
- Runtime role of the custom GUID, exact requirement to claim UART, wait
  dependencies, and registration behavior without a PEP. A proposed PEP
  must accept the relevant path and supply the exact response above **if**
  this control is required; must not pretend to change hardware clocks.
- D0/GENI reset and firmware reload; resource parsing; UID field provenance;
  DMA backend and whether instance 9 truly avoids DMA; supported serial
  IOCTL dispatch and connection compatibility.
- Pulse 2400/FC/C0, complete GPIO/PEP/`_DSM` bypass, remaining IBS behavior,
  product `0x0a` acceptance, and BDADDR provisioning. The partial version
  selector does not establish a product check or its absence.

**Verdict:** no evidence yet supports booting stock 7180 UART + BT with
UEFI pre-power and a no-op minipep. Custom power-control output is a concrete
extra contract, but satisfying it alone does not establish hardware safety.

## G61 runtime result (2026-12-07)

**OBSERVED:** G61 booted Windows 22631 with touch and ESP32 SSH. UART
`ACPI\QCOM0818\9` started (`oem18.inf`, problem 0) with expected MMIO/GSIV
and an enabled serial device interface; miniPEP `oem17.inf` 0.2.3.0 is bound.
`PepRegisterStatus=0`, `PepRegCount=2`, `PepPowerReq=0`: no custom PoFx
exchange observed; 2 registrations alone do not identify their devices.
Instance 9 registry specifies `EnableDma=0`; actual use remains unknown.
No matching qcuart warning/error found in current System log.

**OBSERVED:** PnP friendly name says COM1, but `SerialPort.GetPortNames()`,
SERIALCOMM and `Win32_SerialPort` expose only ESP32 COM3. Attempts to open
COM1 with hardware handshake and without flow control both fail as nonexistent.
No HCI bytes were sent. Detailed boot evidence: `the per-boot image history`.

**INFERRED:** PnP start and interface registration do not establish an openable
DOS COM1 link or usable UART. Next static question: why qcuart did not publish
the DOS serial name despite the enabled interface; do not repoint COM3.
**UNKNOWN:** controller transmission, HCI response, flow control, baud clock,
radio state and whether a raw device-interface path is supported.

## G62 runtime and 115200 retry

**OBSERVED:** G62 Windows boot, UART started; BT `ACPI\QCOM0871\0`, vendor
`oem19.inf`, Code 10 / `0xC00000A3` STATUS_DEVICE_NOT_READY, no QCA_SHB.
SetupAPI records A3; Kernel-PnP Configuration event 411 separately records
`0xC00000E5` STATUS_INTERNAL_ERROR. BT initial BaudRate=3200000. miniPEP
registered two devices, 78 custom power notifications; no per-device/GUID
attribution. PEP saw BTH0 ID but source matches only UAR9 and SP12.

**OBSERVED:** disable BT → change only BaudRate to 115200 → enable; same
Code 10 / A3, still no QCA_SHB. miniPEP power notifications 78→87, last ID
BTH0. Trace for EtwRegister GUID `57e95397-c84e-4f53-9473-56207aaa5938`
produced no driver events; WPP/IFR not decoded. Exact key and boot evidence:
`the per-boot image history`.

**INFERRED:** one candidate A3 path is BT RVA `0x16bdc-0x16bf4`:
helper `0xb910` performs serial initialization including SET_LINE_CONTROL;
a failing return is normalized to A3. Other A3 sites exist: not proof this
branch ran, nor that HCI, firmware selection or rate switching was reached.
**UNKNOWN:** exact failing call, causal status E5, UART connection/power and
whether BT ever exchanged HCI. No further knobs changed.

## G62 miniPEP 0.2.4 diagnostic boot

**OBSERVED:** BT remains Code 10 / `0xC00000A3`, rate registry 115200; touch
PnP OK. User reports UEFI four votes accepted and pulse completion/GPIO61
high; no HCI or electrical voltage observation. PEP trace 167 records, 0
dropped: BTH0 six PREPARE/six ABANDON, no REGISTER; 72 custom requests all
UAR9, GUID `3404daac-8e2c-41e4-8458-3158e5ad442b`, 24 per argument 0, 1, 2.
Argument 2 returned NOT_SUPPORTED; 0/1 returned `(3,0,arg)`. UAR9 idle
notification 19 had both handled and unhandled instances; requested state
was not recorded. Full log and boot-scoped details in recipe README.

**INFERRED:** UART RVA `0x11b8c-0x11bf8` maps 7.3728 MHz to control index
2 and calls `0x10cf0` at `0x11c6c`; rejection plausibly blocks clock
selection and contributes to BT failure, not proven causal. UEFI clock
readback does not establish its runtime state. One-variable miniPEP 0.2.5
allows known index 2 with `(3,0,2)`; no clock programming. Staged as
`oem22.inf`, reboot G62 pending. **UNKNOWN:** runtime clock, actual rate,
remaining idle-state/PEP requirements and HCI functionality.

## G62 miniPEP 0.2.5 and live WPP

**OBSERVED:** third G62 boot, active `oem22.inf`; BT Code 10 with changed
NTSTATUS `0xC0000001`. All three UAR9 custom controls (indices 0,2,1)
received `(3,0,index)`; trace dropped 0. BTH0 had PREPARE/ABANDON but no
REGISTER. UART and touch reported OK; not proof of data transfer.

**OBSERVED:** live BT WPP captured during one disable/enable, no knob change:
serial connection ID low/high `4/4`; `FdoOpenDevice` logs WDF I/O target
open failing `0xC0000001`, propagated by prepare-hardware. Driver code
`0x15d30-0x15d54` calls WdfIoTargetOpen (WDF index 168) and logs at
`0x15d70`; this identifies the failing stage for this retry. HCI or
firmware success is not established. Full logs and SHA256: recipe README.

**UNKNOWN:** why qcuart fails the connection open. Capture its identified
WPP control GUID during another live BT retry, without knob changes.
ESP32 link was lost after the successful BT capture; no UART trace taken.

## G63 first native Windows BT stack

> Superseded for connectivity: user subsequently observed native PAN/SSH
> and bidirectional SCP working on this G63 boot; see recipe README.

**OBSERVED:** G63 started QCOM0871 transport, QCA_SHB UART_H4 radio and
Windows BT services. WinRT reports radio On with LE and Classic support;
10-second LE watcher received 21 advertisements from 7 unique addresses.
This proves LE receive activity, not pairing or Classic/PAN connectivity.
Radio address `<random-registry MAC>` had unproven provenance; neither CAB nor
Android `crnv32{,u}.bin` contains its six bytes in either order. Superseded by
the random-registry RE and patched-NVM address `<GARNET_BT_MAC>`
(`BT_HW_FACTS.md` §9; § "Garnet BT package" below).

**OBSERVED:** BT registry requests 115200; actual wire rate and running patch
version are unknown. Radio LMP subversion `0x4CCD` is not a patch version.
Windows BR/EDR inquiry was issued but fresh PC discovery is unproven; PC
scan and explicit pairing failed to find the native address. No PAN tested.
ESP32 remains management fallback. Exact sequence: recipe README.

## G62 dual WPP: descriptor revision mismatch

**OBSERVED:** after ESP32 reconnection, one BT disable/enable under UART
and BT WPP yielded Code 10 / `0xC0000001`. UART WPP message GUID
`fcce8dc5-f625-3eed-1ea6-065f43572929` emits IDs 17–35. Static UART RVA
`0x11444-0x11738` logs descriptor fields, `0x11754-0x1175c` demands
resource revision 1, and invalid-header path `0x11948-0x11970` emits ID 35
and returns `0xC0000001`. G62 AML serial resource begins `8e 1d 00 02`;
revision byte 02 cannot satisfy that check. WPP ID 35 is a common failure
path for several fields, not by itself proof of which check failed.

**INFERRED:** V2 vs V1 resource revision is a concrete cause of this open
failure; correcting it may expose later independent failures. G63 candidate
changes only descriptor revision to 1 (plus ACPI checksum); unbooted.
Runtime serial, pulse delivery, HCI, firmware and clock remain **UNKNOWN**.
Capture path, hashes, G63 image and exact boot evidence: recipe README.

## G63 native PAN and 3.2-Mbaud static blocker

**OBSERVED:** user reports PC paired, PAN/SSH and 1 MiB SCP each direction
working, 202.7 s total; agent verified interface 18 Up and `<WIN_BT_IP>/24`
via `ssh garnet`. ESP32 remains fallback. Details: recipe README.

**OBSERVED:** stock qcuart7180 baud table RVA `0x144bc` specifies
`(3200000, 51200000, 32)`. Its caller RVA `0x9d60-0x9d90` passes the
51.2 MHz clock to `0x11b20` before applying the table's divisor. That
function maps only 7.3728,14.7456,29.4912,32,48,64,80,96,102.4,112,
117.9648,128 MHz to indexes 2–13; 51.2 MHz returns failure at `0x11c40`
without a PoFx control. Index 10 is 102.4 MHz, not the 3.2-Mbaud request.
G63 at 115200 generated only control args 0,1,2.

**INFERRED:** miniPEP-only clock programming cannot enable stock 3.2-Mbaud
path. Mapping 51.2→102.4 would require UART driver changes and an independently
verified divisor/clock scheme, beyond the requested miniPEP change. Vendor
parrot source identifies candidate RCG registers and values; exact addresses,
source hashes and DFS/voltage/MMIO uncertainties in recipe README.
**UNKNOWN:** safe Windows clock access and a validated 3.2-Mbaud path.
No driver, baud setting or runtime clock was changed for this investigation.

## Throughput and stability checks (2026-12-07)

**OBSERVED G63 + miniPEP 0.2.6:** repeat SCP over `ssh garnet`, same
1-MiB test payload (SHA256 matched): baseline 13.84 s up / 15.00 s down;
5-MiB up 64.52 s (~79 KiB/s). Timings vary: prior user run was 35.5 s
for 1 MiB each direction. Default SSH negotiated
`chacha20-poly1305` (OpenSSH cipher name), compression none. Forced cipher comparison:
AES-GCM 21.87/14.59 s up/down and 65.59 s 5-MiB up; forced ChaCha
15.30/10.44 s and 69.97 s. No repeatable win; default already uses ChaCha.

**OBSERVED:** Linux `br-bt` and Windows PAN MTU both 1500; Windows TCP
receive autotuning `normal`, congestion provider `default`, pacing off.
Bridge counters showed 0 errors and 163 TX drops at one read; no before/after
delta, so drops are not attributable to this transfer. Windows PAN adapter
reports selective-suspend/device-sleep/turn-off controls unsupported;
UAR9/BTH0 power-data properties exist, but no idle-state conclusion follows.
BT System log query found only informational BthMini event 18; Bluetooth
operational/Bthmini logs are disabled or empty. No TCP, MTU, registry, IBS,
or power setting was changed.

**INFERRED:** 5-MiB sustained rate near 0.65 Mbit/s makes SSH cipher unlikely
to be the main bottleneck. Candidate next tests: capture negotiated BR/EDR
ACL mode/link quality; measure UART CPU/IRQ or flow stalls; then test IBS
with explicit rollback and the ESP32 management path. Do not infer ACL EDR
rate from the PAN adapter's displayed 3 Mbps.

**OBSERVED:** six periodic SSH probes over ~5 min returned Windows output;
`bthserv` stayed Running. `Get-NetAdapterStatistics` returned no statistics
objects on every probe, so no adapter counter delta was available. No drop
was reported during this short active-SSH soak.

**UNKNOWN:** BT idle behavior, sleep resume/reconnect, and whether PAN drops
recur. `tools/pc/bt_nap.py` retries every 10 s, re-arms after link-up, and
reattaches surviving BNEP interfaces; this does not prove Windows sleep
recovery.

## Idle/standby stability (2026-12-07)

**OBSERVED (G63 + miniPEP 0.2.6 + pkg 1.0.1030.1, native BT PAN; per-boot evidence in recipe README):**
`powercfg /a` lists only S0 Low Power Idle (Modern Standby), Network Connected;
display + standby idle timeout 30 min. Screen-on idle 5 min: SSH 0.87 s, first
after idle 3.2 s, then 1.2 s; link kept. Screen off (power button) ~5 min:
Kernel-Power 506 entering Modern Standby; 6/6 SSH OK 0.8–1.3 s, `hcitool lq`
128; wake → 507, QCA_SHB radio + touch OK. Screen off ~20 min: no link drop,
no redial, no BT/NDIS errors; SSH latencies (s) 1.2, 35, 35, 35, 5, 5, 55,
5.8, timeout (60 s), 10; `lq` 14–248.

**INFERRED:** long latencies = deep-standby sniff/IBS wake delay plus TCP
backoff, not a PAN failure. **User decision:** no change — development stays
screen-on; standby behaviour accepted. Idle/standby DONE; remaining BT item =
clean recipe image (G63 minus DIAG prints), deferred to the very end per user;
next = Wi-Fi.

## Garnet BT package (2026-12-07)

**OBSERVED (static + device):** `drivers/qcbt7180_garnet` (install README there)
holds CAB 7180 `qcbtfmuart7180` 1.0.1030.0; SYS sha `2610f59e…` unmodified.
INF sha `01b25a0d…`: DriverVer `12/07/2026,1.0.1030.0001`,
`RandomBTAddrEnabled=0`, `BaudRate=3000000` (48 MHz SE5),
`DefaultBaudRate=115200`. NVM tag 2 = `<NVM BT address LE>` in both `crnv32.bin`
(`a2a76ad3…`) and `crnv32u.bin` (`7b59d130…`), replacing placeholder
`ad5a00009839`; `crbtfw32.tlv` sha `002e9858…`. Address-order RE:
`BT_HW_FACTS.md` §9.

**OBSERVED:** new catalog generated and test-signed on device (`CN=GARNET TEST
SIGNING 2020`); via garnet-esp SSH `pnputil /delete-driver oem19 /uninstall
/force`, then `/add-driver … /install` → `oem19.inf` published again. Radio OK;
adapter MAC `<GARNET_BT_MAC>`; 3 Mbaud; `RandomBTAddrEnabled 0`. User
re-paired PC; `bt_nap.py --dial <GARNET_BT_MAC>` link UP 17:27:39;
`ssh garnet` OK (<WIN_BT_IP>). AGENTS.md remote link line already updated.

**INFERRED:** address `<GARNET_BT_MAC>` (Wi-Fi MAC − 1; Android HAL LSB-first,
`BT_HW_FACTS.md` §9). **UNKNOWN:** Android persisted value; confirm read-only on
next Android boot. Earlier `<random-registry MAC>` is superseded: it came from the
random-registry path, not CAB NVM.

## Package search/provenance (2026-12-07)

Target: Garnet SM7435, BT product ID `0x0a`, ROM `0x0302`, SOC ID `0x40010320`. Static analysis only; no driver executed, no device used.

- Android payload (`collect/android_full_20261127T200050Z/vendor_firmware.tar`): `vendor/bt_firmware/image/` contains `crbtfw32.tlv` (124928 B, sha256 `c18798d3…cd827`), `crnv32.bin` (5580 B, `504ec3f4…0624a`), `crnv32u.bin` (5588 B, `e327be1e…5f7c1`), plus older crbtfw11/20/21 and crnv11/20/21. TLV header bytes `0x12`-`0x15` are `0a 00 02 03`: product ID `0x000a`, ROM `0x0302`.
- Local packages (`downloads/wifibt_infs_20261130`, `qcom_drivers_2026-11-25`): none ships `crbtfw32.tlv`/`crnv32.bin`, but their `.sys` files reference them: `qcbtfmuart_hsp7280.sys` (7280; HW `ACPI\VEN_QCOM&DEV_0A6B&SUBSYS_*07280`; ships msbtfw11.tlv, msnv11.b*, BSRC_BT.bin), `qcbtfmuart_hsp8280.sys` (8280; `DEV_066B`; hp*/hpnv*), `qcbluetooth8380.sys` (8380; `DEV_0C6B`; hmt*/hp*). All three string tables list crbtfw10/11/20/21/30/32 and crnv*/crbtnv*.
- Remote (WOA-Project/Qualcomm-Reference-Drivers, commit `ad6e4728`): fetched CABs, SHA256s and URLs in `downloads/wcn399x_bt_20261207/SOURCES.txt`. BT UART CABs exist for 7180, 8180, 850 (Lenovo YogaC630, Samsung GalaxyBook2) and 8998 (Asus NovaGo, HP EnvyX2, Lenovo Miix630); 1000_CLS too. `7180_CLS/200.0.32.0/qcbtfmuart7180.cab` (DriverVer 11/19/2024, 1.0.1030.0) ships `crbtfw32.tlv`, `crnv32.bin`, `crnv32u.bin`; its INF copies all three. HW ID: `ACPI\VEN_QCOM&DEV_0871&SUBSYS_*7180`. Companion `qcuart7180.inf` binds controller `ACPI\QCOM0818`; `qcbtaddvscregistry7180.inf` binds `QCA_SHB\UART_H4` and includes Microsoft `bth.inf` (BthMini.NT{,.HW,.Services}), VsMsftOpCode `0xFD70`.
- `8180_CLS/200.0.117.0/qcbtfmuart8180.cab`: HW `DEV_0471`, ships crbtfw21.tlv + crnv21.* only. `Lenovo/YogaC630/200.0.19.0/qcbtfmuart850.cab`: HW `ACPI\QCOM02B5` (2019), ships crbtfw21.tlv + crnv21.* only.
- Header proof: Windows `crbtfw32.tlv` (126492 B, `002e9858…fd0af`) has the same header `0a 00 02 03`; 8180/850 `crbtfw21.tlv` header is `0a 00 01 02` (ROM `0x0201`).
- Binary check `qcbtfmuart7180.sys` (llvm-objdump): firmware/NVM selector branches on ROM version: compares `0x200`, `0x201`, `0x1001`, `0x300`, `0x302`. The `0x302` branch loads `0x14004d968` = UTF-16 "crnv32.bin"; the NVM path branch loads `0x14004d5c8` = "nvm_tlv_3.2.bin" (else nvm_tlv_3.0.bin). `0x300` maps to crnv30.bin.
- Registry knobs (`qcbtfmuart7180.inf`): BaudRate 3200000, DefaultBaudRate 115200, ExplicitRtsWakeup 1, IsRome 1, SWInBandSleepEnabled 1, RomeDeepSleepEnabled 0, RadioGPIOControled 0, RadioRtD2Enabled 1, SSREnabled 1, WlanCoexEnabled 0, AFHEnabled 1.
- INFERRED: the 7180 package is the best candidate: only fetched package that both ships and selects the ROM-3.2 payload (crbtfw32/crnv32/crnv32u), matching Garnet's ROM `0x0302` and product `0x0a` TLV header. Firmware choice is ROM-version-keyed and `0x302` is an explicit case, so Garnet should reach the crbtfw32/crnv32 path if the chip reports `0x0302`. Garnet DSDT has no BT child yet (`G59` QUP node is SPI); an ACPI controller (`QCOM0818`-style) and BT child (`DEV_0871`-style) would have to be authored. The Windows payload is a different build from Android's (size, hash) but the same TLV family and header fields.
- UNKNOWN: whether `.sys` validates product ID `0x0a` (quick scan found no compare against `0xa` in the version-selection code); NVM board-variant selection (7180 CAB ships only generic crnv32.bin/crnv32u.bin, no crnv32.bXX files; board-ID path unproven); Garnet UART instance, flow control, wake IRQ, GPIO61 and rail/PEP sequencing (7180 CAB has no BSRC binary, unlike 7280/8280/8380, so the SM7435 PEP power contract is unresolved). No SDM845 BT package was present in the searched repo snapshot; 850, 8180 and 7180 are the closest WCN399x-era packages.
