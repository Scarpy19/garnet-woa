# Native BT: SC7280 static RE

Scope: static reads only; no device access or execution of downloaded binaries.
Offsets below are **file offsets**, not RVAs. INF references are line numbers after
UTF-16LE decoding. `P` = `downloads/wifibt_infs_20261130/7280_WINDOWS_CLS_200.0.15.0/`;
`U` = `P/qcuart7280.extract/`; `B` = `P/qcbtfmuart_hsp7280.extract/`.
This is a partial RE, not a validated implementation contract.

> **Correction (2026-12-07):** WCN6750/Moselle assumptions in §BT transport and firmware, §Control-flow follow-up and §Selector, PoFx caller and resources are superseded **for garnet BT**. Android HAL reports Cherokee / WCN399x-class (Product `0x0a`, ROM `0x0302`, SOC `0x40010320`) and loads `crbtfw32.tlv`/`crnv32.bin`, not `msbtfw11.tlv`/`msnv11.bin` (`collect/2026-12-07-bt-android/SUMMARY.md`; owner `BT_HW_FACTS.md`). Donor `0x15/0x101` is not shown to select garnet firmware; Windows WCN399x package provenance: `BT_WIN_DESIGN.md` § Package search/provenance. The donor reverse engineering below remains valid as donor-only evidence.

## Controller and ACPI

**OBSERVED**
- `U/qcuart7280.inf:33-37,47-67`: `ACPI\QCOM0A16`, four BSRC files;
  DMA disabled for instances 1–9 and 11–16; no setting for instance 10.
  Absence of instance 10 is not proof DMA is enabled or required there.
- `U/qcuart7280.sys` imports `MmMapIoSpaceEx`, `IoGetDmaAdapter`,
  `PoFxRegisterDevice`, `PoFxPowerControl`, `PoFxActivateComponent`, etc.
  Import table inspection is not proof of any particular call path.
- `B/qcbtfmuart_hsp7280.inf:39-43` matches QCOM0A6B with one of
  QRD/MTP/CDP/IDP/CRD 07280 subsystems. A later donor uses a BT child
  `UartSerialBusV2` and GPIO, but is QCOM0C6B, not 7280:
  `downloads/wifibt_infs_20261130/BT_ANALYSIS.md:29-33`.
- Garnet candidate `0xa94000/0x4000`, GSIV 390 and pins 14–17 are documented at
  `docs/informes/WIFI_BT.md:42,48`; physical BT-to-UART connection remains unproven.
  GSIV 390 includes the GIC SPI +32 conversion; do not use 358 as ACPI GSIV.
- `U/qcuart7280.inf:63-67` assigns `Binary2Wire{1,2}` and `Binary4Wire{1,2}`;
  `U/BSRC_UART_4Wire_1.bin:0x14,0x1f` names DEVICE `\_SB.UAR1`.
  This is donor namespace data, not a garnet pin or clock specification.

**INFERRED**: Controller needs resource-driven MMIO and interrupt(s); likely a
UART serial connection descriptor for the BT client, plus clock, pinmux and
interconnect services. Exact resource ordering, wake IRQ, `_UID`, `_DEP`, GPIO
descriptor and mandatory DMA/GSI dependencies need 7280 DSDT or disassembly.
Serial-bus descriptor belongs to client, not the controller MMIO descriptor.

**UNKNOWN**: qcuart SE firmware loading versus preloaded UEFI state; exact
PoFx perf-state and custom-provider calls, required `_DSM` GUID/functions,
clock rate calculations and whether UART starts without GSI. INF copies no
separate SE firmware (`U/qcuart7280.inf:36-37`), but embedded code or another
provider may load it: absence of a copied blob does not resolve ownership.

## BSRC: observed partial format and power data

**OBSERVED**
- `B/BSRC_BT.bin:0x0` starts `41 65 6f 42` (`AeoB`), followed by
  little-endian `0x502` (1282, file length) and `1` at `0x4,0x8`.
  Repeated records have LE16 type and payload length: type 1 is NUL-terminated
  ASCII, type 0 has 8-byte LE payload, type 3 encloses nested records. Example:
  `0x0c` type 3/length `0x4f2`, `0x10` type 1/length 7 = `DEVICE`,
  `0x1b` type 1/length 10 = `\_SB.BTH0`. This is a structural decode;
  type semantics beyond these examples are not independently validated.
- `B/BSRC_BT.bin:0x2a-0x61` has `COMPONENT`, integer 0 and `FSTATE`,
  integer 0. `DSTATE` 0 at `0x65` contains five `PMICVREGVOTE` records,
  order SMPS7_B, SMPS1_B, SMPS8_B, LDO11_C, SMPS1_C
  (resource strings at `0x9a,0x10b,0x17c,0x1ed,0x25e`).
  Each carries five 64-bit values, respectively:
  `(2,952000,1,6,0)`, `(2,1900000,1,6,0)`,
  `(2,1256000,1,6,0)`, `(1,2800000,1,6,0)`,
  `(2,2200000,1,6,0)`.
- `B/BSRC_BT.bin:0x2b5-0x501` has DSTATE 3 and the same votes in reverse
  order, each `(type,0,0,4,0)`; type is 1 for LDO11_C, 2 for SMPS.
  No GPIO, clock, explicit delay or BT_EN string appears in this 1282-byte
  file. GPIO may be controlled elsewhere; absence here proves no such ownership.
- `U/BSRC_UART_4Wire_1.bin:0x4` length 55452, `0x8` count 16;
  `0x6a,0x1a4,0x2d0` contain BUSARB, CLOCK, TLMMGPIO;
  `0x839` starts PSTATE. UAR1 has wrap0 core/core_2x/AHB and s0 clock
  names (`0x1b2-0x2a5`), and four TLMMGPIO records (`0x2d0-0x3e7`).
  `U/BSRC_UART_2Wire_1.bin:0x4` length 49500, count 16.
  Both `*Wire_2.bin:0x0-0x19` are identical 26-byte `AeoB` Dummy.
- `B/qcbtfmuart_hsp7280.inf:62-65` calls BT BSRC “PEP ACPI configuration”.
  `U/qcuart7280.sys:0x14338` has `GCC_APCS_CLOCK_BRANCH_ENA_VOTE`.

**INFERRED**: D0/D3 vote order and nonzero/zero values suggest enable/release;
numeric values plausibly microvolts. Neither voltage unit nor the five
arguments' semantics is established. UART FSTATE/PSTATE records likely encode
clock, mux and interconnect transitions; runtime path to them is unproven.

**UNKNOWN**: mapping donor PPP resource names to garnet PMIC rails,
configuration semantics and actual ordering, delays and BT_EN sequence.
Never apply donor votes directly to garnet; Android rail names and GPIO61 at
`docs/informes/WIFI_BT.md:42` are different evidence, not equivalence.

## BT transport and firmware

**OBSERVED**
- `B/qcbtfmuart_hsp7280.sys:0x5d488-0x5d810` contains vendor HCI send/read
  diagnostic strings; `0x5d898-0x5dad0` reports HCI and SoC
  ROM/firmware/chip/SysCfg versions and reference clock; `0x5e228-0x5e2c0`
  names EDL patch-build-info and board-ID routines. These are string anchors,
  not recovered control flow or proof that a given branch runs.
- Same file `:0x65920,0x661b0` names `msnv11.bin`, `msbtfw11.tlv`;
  INF `:49-55` copies these plus `msnv11.b01/.b09/.b0a`.
  `docs/informes/WIFI_BT.md:28` documents different garnet/7280 firmware
  versions and packaging; filename equality is not byte or ABI identity.
- `B/qcbtfmuart_hsp7280.sys:0x601b0` logs `IOCTL_SERIAL_SET_WAIT_MASK`;
  `:0x607f8` contains `\Device\RESOURCE_HUB\`; `:0x60ea0` references serial
  purge flags. INF `:102-104,110-111,118-119,128` sets BaudRate=3200000,
  DefaultBaudRate=115200, ExplicitRtsWakeup=1, RadioRtD2Enabled=1,
  RadioGPIOControled=1, SWInBandSleepEnabled=1, RomeDeepSleepEnabled=0,
  DeepSleepPEPNotificationEnabled=1. Zero settings are candidate tests,
  not verified safe bypasses or proof the branches accept them.
- `downloads/wifibt_infs_20261130/BT_ANALYSIS.md:22-24,74-89` documents
  QCA_SHB UART_H4 / Microsoft BthMini integration and import libraries.
  No SerCx/SerCx2 import does not exclude use of a serial I/O contract.

**INFERRED**: BT likely opens a resource-hub serial connection and sends
standard serial IOCTLs/read/write to the ACPI-selected UART provider.
No evidence yet proves the exact target object, interface GUID or IOCTL chain.

**UNKNOWN**: chip-ID comparisons and WCN6750 ROM 0101 acceptance; actual
patch/NVM download sequence, board selection and garnet modular payload
repackaging; BT-specific PoFx/PEP custom interface or `_DSM` GUID; exact
semantics of all power knobs. Strings alone do not prove successful firmware
download or HCI operation.

## Minipep gap and verdict

**OBSERVED**: `drivers/minipep/minipep.c:1-17,57-90` publishes a custom
interface whose callback returns success without hardware action. Its DPM
plugin matches only `_SB.SP12` (`:284-289,404-455`), reports one
UEFI-configured SPI clock state, rejects custom power-control requests
(`:498-504,527-546,588-604`), and performs no rail/GPIO/clock/interconnect
operations. It cannot manage UART/BT as written; even a successful callback
does not establish that any BSRC action occurred.

**INFERRED / recommendation**: Prefer **(b)** as a bounded first experiment:
establish safe, independently verified pre-EBS rail/BT_EN/pinmux/clock and SE
handoff, then use Qualcomm UART + BT stack with only proven-required PEP
adaptations and experimentally neutralized sleep. Not yet boot-ready. Fixed
clock must support actual requested baud rates; sleep/D-state transitions must
not silently undo power. Startup handoff alone does not solve runtime PoFx.

- **(a)** Stock stack + ACPI + PEP: best long-term power behavior, but requires
  exact 7280 ACPI and provider/PoFx ABI plus garnet rail/clock sequencing;
  blind success stubs risk false state and unclocked MMIO/WHEA.
- **(b)** Avoids implementing all dynamic power transitions initially, but
  requires validated safe rail control and persistent ownership, correct SE
  firmware, serial routing, acceptable clock/perf handling, and firmware ID.
- **(c)** Own KMDF H4/download + BthMini/serial HCI: avoids Qualcomm BT
  selector but not SE firmware, clocks, safe power, serial hardware and
  Windows transport contract; substantially more implementation and testing.
  A raw H4 pipe alone is not a Windows Bluetooth miniport.

Next static work: locate qcuart resource parser, SE firmware/init and PoFx
call sites; recover both drivers' provider GUIDs and BT firmware-selection
branches; validate garnet TLV/NVM container against Windows parser. Preserve
external BT dongle as management link. No claim of working HCI yet.

## Control-flow follow-up (2026-12-07; partial)

Static `llvm-objdump -d`, PE image base `0x140000000`; addresses in this
section are **RVAs**, not file offsets. Anonymous functions are identified by
entry RVA, not invented names. Donor binaries and firmware were not executed.

**OBSERVED**
- BT anonymous NVM-selection function `0x1b408`: at `0x1bd8c-0x1bdb8`,
  field `[x22+0x1364]` = `0x15` and halfword `[x22+0x1368]` = `0x101`
  select the UTF-16 `msnv11.bin` at RVA `0x66520`; `0x100` selects a
  different name. The `.bin` branch is not proof that no later board-specific
  substitution occurs. Compare `0x1bde0-0x1be38`: another chip/version case
  additionally tests field `0x136c` before selecting among strings.
- BT anonymous patch-selection function `0x1cd28`: `0x1ce44-0x1cea4`
  tests `[x25+0x1364]` = `0x15`, then `[x25+0x1368]` = `0x101`, selecting
  `msbtfw11.tlv` at RVA `0x66db0`; `0x100` selects another name.
  At `0x1cfc4` the selected string is passed through an imported routine.
  These are internal decoded fields; their derivation from Android's
  `0x40010320` has not been recovered.
- Donor vs garnet bytes (paths: B above and
  `collect/android_full_20261127T200050Z/vendor_firmware.tar`,
  `vendor/bt_firmware/image/`): TLV headers respectively
  `01 f8 79 02 d8 79 02 00 b4 79 02 00 01 00 03 00 15 00 01 01`
  and `01 1c e8 02 fc e7 02 00 d8 e7 02 00 01 00 03 00 15 00 01 01`.
  Total sizes 162300 and 190496. NVM headers respectively
  `02 e7 16 00 01 00 40 00` and `02 c6 18 00 01 00 40 00`;
  total sizes 5867 and 6346. For all four, bytes 1–3 as LE24 equal
  file length minus four; first byte is 1 for patch, 2 for NVM.
  This is a byte comparison, not a reconstruction of the Windows parser.
- UART function `0x7dc8` calls imported `MmMapIoSpaceEx` at `0x7e24`
  with a context-sourced physical address, size `0x4000`, protection `0x204`;
  mapping failure returns false at `0x7e8c`, success true at `0x7e94`.
  It does not establish `_CRS` parsing order or address origin.
- UART function `0x112a0` calls imported `PoFxRegisterDevice` at `0x1136c`.
  `0x113a0` branches on any nonzero returned status; on zero it stores the
  handle and calls `PoFxStartDevicePowerManagement` at `0x113e4`.
  It returns the registration status at `0x113e8`. This does not show what
  Windows returns when no platform PEP claims the device, or its caller's
  response to failure.

**INFERRED**: Both garnet files have the same outer type/length convention
and matching patch version-header bytes as donor files; this supports further
parser analysis, not compatibility. `0x15/0x101` is a useful candidate selector
for Moselle ROM 0101, not a demonstrated decoding of `0x40010320`.

**UNKNOWN / minimal contract gaps**: SoC read and accepted IDs; board-ID
selection and `.b01/.b09/.b0a` fallback; Windows parser bounds/TLV semantics;
BT PEP, `_DSM`, BSRC failure paths and whether zero-valued power knobs bypass
them; connection-ID open and serial IOCTL chain; UART `_CRS` ordering,
GENI FW_REV/firmware ownership, baud clock and perf state; startup with no
PEP; serial-HCI compatibility. No complete DSDT, minipep or registry contract
can yet be claimed. Candidate only: UART `QCOM0A16`, BT `QCOM0A6B` with a
matching donor `_SUB`, UART MMIO/GSIV and BT serial connection; `_UID`,
`_DEP`, `_DSM`, wake GPIO and exact resource ordering remain unresolved.
Existing minipep does not implement BT/UART power services. Do not copy donor
rail votes or invent BT_EN: garnet power/readiness evidence is in
`BT_HW_FACTS.md`; pre-EBS and runtime power ownership remain unverified.

## Selector, PoFx caller and resources: second pass

**OBSERVED**
- BT `0x4578` constructs HCI vendor opcode `0xfc00`, one-byte parameter
  `0x19` (`0x4598-0x4608`), and invokes transaction helper `0x26f0`.
  It copies response buffer offsets `+8,+12,+14,+16` into caller output
  offsets `+0,+4,+6,+8` at `0x4728-0x4744`. The caller at `0x1d8ec-0x1d8f8`
  passes its stack `+0x20`; after successful transaction `0x1db18-0x1db3c`
  stores output `+0` as DWORD context `+0x1364` and output `+6` as WORD
  `+0x1368`. At `0x1d9c0-0x1d9e0` the same values go to the
  `Product_ID`, `Patch_Version`, `Build_Version`, `Soc_Version` log format
  at RVA `0x67258`, in that order. Thus selector fields are Product_ID and
  Build_Version, respectively; Soc_Version is the separate DWORD `+0x136c`.
  Negative transaction status triggers retry, at most three calls
  (`0x1d8ec-0x1d97c`), then exits on failure (`0x1d980-0x1d990`).
  Full product/version rejection tree and mapping from Android HAL's
  unified `0x40010320` are not established.
- UART `0xeed0` calls resource parser `0xe8d8` (`0xef78-0xef88`), then
  PoFx registration function `0x112a0` (`0xf040-0xf04c`). Any nonzero
  registration result branches to cleanup `0xf0d0` and is returned unchanged
  at `0xf10c`. This is a startup callback with raw/translated resource-list
  arguments; its precise WDF callback registration is not yet resolved, so
  do not label it conclusively PrepareHardware or D0Entry.
- UART parser `0xe8d8` loops through both lists by index rather than assuming
  memory then interrupt descriptor order. Type 2 is interrupt, type 3 memory.
  Raw list requires one interrupt whose descriptor flags bit 4 is clear;
  translated list requires one memory and one bit-4-clear interrupt;
  a bit-4-set interrupt is optional. Duplicate entries in these categories
  set an error flag; missing mandatory resources or duplicates return failure
  (`0xe994-0xeaa8`, `0xeb28-0xecbc`). Other descriptor types are skipped.
  Exact ACPI descriptor/flag encoding and optional IRQ purpose are unproven.
- BT registry-name xrefs occur in the same large initialization routine:
  `RadioGPIOControled` at `0xea30`, `SWInBandSleepEnabled` at `0x101b8`,
  `DeepSleepPEPNotificationEnabled` at `0x105f8`. The failure/default-copy
  paths target context offsets `0x308`, `0x318`, `0x2f4`, respectively;
  successful read dataflow and downstream guard relationships remain open.
- BT `0xac70` takes two 32-bit words from its second argument and formats
  the resource-hub path at `0xacc8-0xad14`; WDF indirect calls follow.
  The input's provenance, exact WDF function identity and open success path
  have not been independently established.

**INFERRED**: Both patch headers carry little-endian `0x0015,0x0101` at
offset `0x10`, matching the Windows Product_ID/Build_Version selector;
garnet firmware therefore appears to self-identify as the supported selector
case. This is not proof garnet's HCI response supplies those values, nor that
the Windows parser or firmware download accepts the file.

**UNKNOWN**: No claim that PoFx registration needs a platform PEP or that
unclaimed components stall: component-activation/perf callback and wait paths
remain to be traced. Also unresolved: PEP/_DSM guard coverage, RESOURCE_HUB
connection descriptor provenance, serial IOCTL list, GENI FW_REV/FW loading,
clock calculation, and actual serial-HCI interoperability.
