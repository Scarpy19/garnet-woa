# PM8350B register research — incomplete, NOT APPROVED

Static research only, 2026-11-29. No device access or PMIC writes. Addresses
below are SPMI bus 0 SID 3 unless explicitly called a different chip. A
listed address is not proof it is safe to read, let alone write. Confidence
refers to identification on **Garnet**, not to accuracy of another PMIC's map.

## Evidence and limits

- **OBSERVED:** Android identifies SID3 as PM8350B:
  `collect/android_full_20261127T200050Z/spmi_full.txt:17-23`. G49 probe code
  `KernelErrataPatcherLib.c:357-363` mapped printed `t/s1/s2/s7/en/fcc/fv/je`
  to `2604/2605/2606/2607/260d/2642/2661/2670/2690` and `icl/pp/bt/wd` to
  `2707/270b/2810/2c51`. Values are in `BATTERY_POWER.md`; they are one boot,
  not physical-unit measurements. In particular `icl` labels **2707**, not
  the SMB5 USBIN current-limit configuration register.
- **OBSERVED:** Qualcomm's public
  [PM8350B v2 address list](https://softwarecenter.qualcomm.com/nexus/generic/software/chip/qualcomm_linux-spf-1-0/qualcomm-linux-spf-1-0_test_device_pb_qimpsdk/r1.0_00095.0/qcs8300-le-1-0/common/Core/tools/tools/pmic/lemans/pm8350b/v2/PMICRegisterList.txt)
  includes `2604/05, 2606-0e, 2642, 2661, 2670, 2690, 2704/05, 2706-09,
  270b-0f, 2740, 2752, 2904/05, 2970, 2b04/05, 2b06-0f, 2b44/46/48/4c/4e/50/52`.
  **It is an address-only list for a v2 reference part, not a field map,
  access-permission list, silicon revision match, or proof of read safety.**
  It omits `2753`, unlike SMB5 OTG_CFG; it lists `2707`, whereas the
  [SMB5 header](https://android.googlesource.com/kernel/msm/+/d43abf64bc9ae635a1cd77b40b04e9f240cd060f/drivers/power/supply/qcom/smb5-reg.h)
  names DCDC `+06` ICL_MAX_STATUS and `+08` AICL_ICL_STATUS.
- **OBSERVED:** `dt_base.tar` lists PM8350B apps-side PBS, BCL, thermal,
  pinctrl and display children, but no charger/Type-C node. The PMIC-GLINK
  debug node has no register-map children. No TYPEC type/subtype was found
  in the inspected local SPMI inventory. Absence of a DT node is not proof
  the hardware is absent.
- **INFERRED, low:** `2b00` is a TYPEC candidate by relative positioning
  (`2600 + 500`) and address-pattern similarity to PM8150B `1500`, including
  `2b06/08/09/0b/0d/0f/44/46/48/4c/4e/50/52`. This is **not verified**:
  there are alternative blocks and no matching subtype or PM8350B field
  definitions. `2900` is a USBIN candidate, `2800` BATIF, `2c00` MISC, also
  unverified. Do not copy their masks/roles to Garnet.
- **UNKNOWN:** authoritative mapping of type/subtype `02/80` to a named
  charger generation, and whether this is SCHG_P gen-4. Qualcomm's
  [RB5 manual](https://docs.qualcomm.com/doc/80-88500-4/topic/114_USB_Type_C.html)
  calls **PM8150B** `SCHG_P_TYPEC` at 1500; this does not establish
  PM8350B generation or subtype.

## Candidate register map, NOT VERIFIED for PM8350B

The comparisons use [SMB5 kernel header](https://android.googlesource.com/kernel/msm/+/d43abf64bc9ae635a1cd77b40b04e9f240cd060f/drivers/power/supply/qcom/smb5-reg.h)
and [SMB2 header](https://github.com/ashim-anwar/android_kernel_realme_sdm710/blob/14/drivers/power/supply/qcom/smb-reg.h).
All Garnet field/encoding confidence is **low** unless said otherwise.

| Garnet candidate | SMB5 relative analogy only | What remains unknown |
|---|---|---|
| 2604/05 | peripheral type/subtype at +04/+05 | G49 observed 02/80, exact family |
| 2606/07/0d | charger status 1/2/7 | masks differ by generation; G49 raw 83/19/34 |
| 2642 | charge enable command bit 0 | enable polarity, owner, required gating; raw 85 |
| 2661 | fast charge current cfg | range/step/mask; raw 07 |
| 2670 | float voltage cfg | range/step/mask; raw 83 |
| 2690 | JEITA config | meaning of raw 99 |
| 2707/08/0b | DCDC status | 2707 raw 0A; no basis for interpreting as programmed ICL; raw 0b E2 is not validated SMB5 power-path decode |
| 2740, 2752 | SMB5 OTG command bit 0, OTG current limit | existence in v2 list only; no field/step/board proof |
| 2753 | SMB5 OTG source select bit 1 | **not in Qualcomm PM8350B v2 list**; do not assume present or use |
| 2904/05, 2970 | potential USBIN ID, SMB5 ICL config +70 | no identification, mask, unit or access safety |
| 2b04/05, 2b06/08/09/0b | hypothetical TYPEC ID and state | all meaning and type/subtype unknown |
| 2b44/46/48/4c/4e/50/52 | hypothetical TYPEC controls | register existence on v2 list only; semantics not verified |

**OBSERVED on PM8150B only:** TYPEC +44 bits 2/1/0 are SRC-only,
SNK-only, disable; 000 is DRP in the downstream driver; try bits 4/3.
TYPEC +06 indicates detected Rp; +08 bit 3 Rd/open, bit 2 Rd/Ra;
+09 bit 5 attach; +0b bit 6 source mode, bit 5 USBIN >1 V, bit 4 VBUS
error, bit 3 debounce, bit 2 VCONN overcurrent, bits 1:0 CC orientation
and validity (RB5 manual). Bit 5 is **not** proof of regulated 5 V or
source ownership. DCDC +40 bit 0 OTG enable, +52 current limit and +53
bit 1 source selection are **SMB5**, not established for PM8350B.

## FV/FCC/ICL: do not decode G49

- **OBSERVED:** `2670=83`, `2661=07`, `2707=0a`. No independent target
  voltage/current measurement or PM8350B-specific conversion was found.
- **INFERRED:** using 3.6 V + 10 mV/code gives 4.910 V; the
  [PM8150B SMB5 parameters](https://android.googlesource.com/kernel/msm.git/+/47777af762d8406aa4d4115a17798b6fbaa93a92/drivers/power/supply/qcom/qpnp-smb5.c)
  give max 4.790 V, so code 131 is outside that part's supported range.
  A 7.5 mV/code hypothesis needs a proven intercept (e.g. 3.4875 V gives
  4.470 V); neither this intercept nor even the field mapping is verified.
  Pack 4.5-V maximum is a safety constraint, not evidence of actual encoding.
  **UNKNOWN: 4.47 V versus 4.91 V; neither can be asserted.**
- **UNKNOWN:** FCC and 2707 physical values; 2707 may not be ICL configuration
  at all. 2970 is only a displaced-SMB5 hypothesis. JEITA, input-current
  negotiation and charge-pump ownership may further change effective current.

## Read-only KEP probe design — not yet approved for implementation

Only after verifying per-address read side effects and SPMI ownership, retain
existing G49 exact reads with status/length and single-byte transactions:
`2604 2605 2606 2607 260d 2642 2661 2670 2690 2707 270b 2810 2c51`.
For B, propose first **identity only** `2704 2705 2904 2905 2b04 2b05`;
then *only if* same-generation documentation validates side-effect-free reads
and the IDs match: raw `2b06 2b08 2b09 2b0b 2b0d 2b44 2b52`,
`2706 2708 270c 270d 270e 270f 2740 2752 2970`.
All additional reads are hypotheses, not a safety clearance. Exclude interrupt
latches/clear-on-read and 2753 until documented. Print boot tag, connection,
timestamp, address, EFI status, byte count, raw byte; do not decode unknown
or combine different boots. Compare separate powered-hub / detached / passive
adapter conditions only when explicitly approved. Check protocol access and
read completion without retries or writes; stop on errors. No qfprom.

## Candidate directions — NOT APPROVED, not executable recipes

**C:** Prove ownership, fields, units, JEITA/watchdog and rollback; snapshot,
then consider *either* FV/FCC *or* charge disable, with independent electrical
and thermal measurements (all low confidence). ICL can starve the boot disk.

**B:** Prove board topology and absence of powered VBUS/backfeed; identify
role, CC/Rp, boost limit, enable, measurement and fault handling (all low).
Sequencing, delays, EBS survival, ADSP independence and rollback remain
unknown. Never connect a powered hub while sourcing.

## Next evidence

Obtain PM8350B-specific masks, units and TYPEC subtype; correlate Android
read-only configured values with independently reported physical units.

## 2026-11-29 follow-up: shipped binary disassembly

**OBSERVED:** This is a partial binary audit. RVAs use PE image base zero;
`.text` 1000–2afff and
`.data` 2b000–30fff in `PmicDxeLa.efi` (`78d6f451…`).
`llvm-objdump -d` and direct little-endian table reads were used. This is
not a complete data-flow enumeration of all indirect or dynamically computed
addresses, and static code presence is not proof it ran in G49.

- **OBSERVED:** `PmicDxeLa` RVA `81a0` is a single-byte read adapter:
  `(sid,address,out)` is rearranged for `81b8(bus=0,sid,address,out)`,
  which invokes `1b0f0` or `1eda8` with one-byte length after initialization.
  `8270`/`8288` analogously writes a byte, and `8300`/`831c` performs a
  masked-write transaction. Bus/SID provenance is dynamic in many callers.
  RVA `eb84` explicitly reads SID **0**, `1304` and `1305`, at `ebec/ec00`,
  checks type byte == 1; this is not a SID3 observation.
- **OBSERVED:** A real voltage conversion setter at `22dbc–22e38` obtains
  runtime per-PMIC context with `225c0`, then writes through `8270` to
  `context.base + table[0] + table[0x1a]`. Initializer `224ac–22584`
  selects table RVA `2c5c8`; its 16-bit entries at +00/+1a are `0000/0058`.
  The input is clamped to 3600–4790 mV; code is
  `floor((clamped_mV - 3600)/10)`, at most `0x77`. Getter `22e3c–22eb4`
  reads the same relative address and returns `3600 + 10*raw` mV. Callers
  include `188f4`, `191a0`, `19348`; `19160` reads it first.
- **INFERRED:** It is a candidate float-voltage setter given the mV range and
  charging initialization, but its exact semantic name and **runtime
  context base/SID for Garnet are not established**. If base were 2600 it
  would target `2658`, **not `2670`**. A literal `83` fed to its unrestricted
  getter computes 4910 mV, but its setter cannot emit that value. This
  does **not** decode G49's `2670=83`, nor demonstrate 4.91 V on the pack.
- **OBSERVED:** `22f44–22fc8` writes mask `07` at dynamic context base `+40`,
  with an index produced by lookup table RVA `2c704`, whose eight values are
  `2800,3000,3200,3400,4000,4200,4400,4600`. Caller `1918c` supplies a
  configuration field; its physical meaning and relationship to FCC are
  **UNKNOWN**. The nearby readback `22fcc` decodes that table. Do not call
  this a linear FCC setter. Other table-backed dynamic registers and the
  precise SID remain unresolved; no complete per-register access list or
  PM8350B FCC/ICL/OTG write path has been established.
- **OBSERVED:** PmicSchg interface table `2c420`: `+08/+10/+20/+30/+38/
  +40/+48/+50/+58/+60/+68/+88/+90/+98/+a0` target two-instruction
  unconditional-success returns (including VBUS `+60` at `20200`);
  `+70` returns unsupported. Other slots perform real operations, e.g. `+18`
  calls `22c68` to read eight table-relative bytes; `+28` calls `239a8`
  and `23a34`. An adjacent non-stub function `20190` calls `23468/233e0`,
  but is **not** the `+48` table target. No OTG/Type-C write to SID3 was
  verified; lack of proof is not proof that no indirect path exists.
- **OBSERVED:** `RawFiles/QcomChargerCfg.cfg` SHA-256
  `cf0fcc8a305822c975e499d17297b6f11dbcc1d0dc8b4be176ddf7489219ff40`,
  lines 193–197/222–226 configure MTP/QRD 4350 mV and 2000 mA; lines
  252–261 configure N16 `ChgFvMax=4550`, `ChgFccMax=1500`,
  `PlatHWCfgOverrdie=1`. `EnableChargerFW=1` line 62. The file does not
  prove the selected section, its programming, the active profile, or G49
  actual settings. If the **different-offset** setter received 4550 it
  would encode `0x5f`, not `0x83`; 4550 exceeds the documented pack max,
  so it must not be used as a safe charge target.
- **OBSERVED:** `QcomChargerDxeLA.efi` (`1eb493a9…`) contains config parser
  keys `ChgFvMax`/`ChgFccMax` and charger-FW/GLink diagnostic strings;
  strings alone do not establish register writes. `ChargerExDxe.efi`
  (`ae28e1e9…`) was not exhaustively traced. Full per-call SID/base
  resolution, the target-specific setter and an OTG fault map remain
  **UNKNOWN**. No physical-unit interpretation of `2670=83`, `2661=07`
  or `2707=0a` is supported; all write sketches remain NOT APPROVED.
