# UEFI VBUS study

Register research and unresolved write-safety gates: [PM8350B_REGMAP.md](PM8350B_REGMAP.md).
Active option-B map, hook, G52 readback and G53 test: [VBUS_OTG.md](VBUS_OTG.md).

**Status: HISTORICAL study — option A ruled out; option B test image G53
`b0aee62a…` was never booted. VBUS works on G59 (owner `VBUS_OTG.md`).**

Scope: static research for sourcing phone VBUS to an unpowered four-port Type-A
hub carrying the Windows USB drive (SanDisk `0781:5591`) and BT PAN dongle.
No build, device access, dump, binary edit, or VBUS write is authorized here.

## Safety and target

- **OBSERVED:** the powered-hub path works but charges the phone; an unpowered
  hub needs the phone to source VBUS before Boot Manager reads the drive.
- **INFERRED:** a C-to-A adapter presents Rd, so the phone must be SRC/DFP
  (forced SRC or successful DRP resolution), and source power must survive
  ExitBootServices (EBS). A Windows driver is too late for the boot disk.
- **UNKNOWN:** ADSP survival in the UEFI/Windows path, CC/role policy, VBUS FET
  owner, source-current choices, and EBS/deinit effect on a real OTG path.
- Never back-power a powered hub. Stop on OTG overcurrent/thermal evidence.

## Android ownership and PM8350B

- **OBSERVED:** PM8350B is SPMI bus 0, SID 3, `qcom,pm8350b`; its charger/OTG
  blocks identify as `CHGR=0x2600`, `DCDC=0x2700` (`BATTERY_POWER.md`, PM8350B section).
- **OBSERVED (G49, read-only):** CHGR type/subtype `02/80`; fast-charge state
  `s1`, FCC `0x07`, FV `0x83`, ICL `0x0A`. FV decoding is unresolved
  (`BATTERY_POWER.md`, G49 section).
- **OBSERVED:** Android charger ownership is ADSP
  `msm/adsp/charger_pd` through `qcom,pmic_glink`; children include
  `qcom,battery-charger`, `qcom,ucsi-glink`, and `qcom,altmode-glink`.
  SMB1394 charge pumps are bus-1 SIDs `9/B/C`, ADSP-accessed (`BATTERY_POWER.md`, Android charging architecture).
- **INFERRED:** PMIC defaults may continue charging without ADSP in Windows,
  but no OTG policy/fault handling is thereby established. PM8350B is newer
  than the SMB5 map; SMB5 bitfields and formulas are not transferable.
- **RESOLVED 2026-11-29 (G52 readback):** block identity and G52 raw status in
  [VBUS_OTG.md](VBUS_OTG.md). Earlier "offsets UNKNOWN" and SMB5 names below
  are superseded for identification; field confidence remains mixed.

## Android DT facts

- **OBSERVED:** `collect/collect_android_20261127T011645Z/dt_base.tar` has
  `ssusb@a600000/dwc3@a600000/dr_mode="otg"` and `usb-role-switch` on DWC3
  and wrapper; its endpoint links through
  `qcom,pmic_glink/qcom,ucsi/connector/port/endpoint`.
  `sources/Mu-Silicium-v4.1/Resources/DTBs/garnet.dts:757,779,781`
  corroborates this.
- **OBSERVED:** `qcom,ucsi-glink` and `qcom,altmode-glink` are enabled.
  `FSA4480@42` is audio/DP-AUX switching, not a TCPC/PD controller. No
  apps-side `typec`, `tcpc`, `vbus`, OTG-regulator, `*-supply`, or external
  PD-controller node was found.
- **OBSERVED:** PM8350B has no apps-side charger/TYPEC/OTG DT child; it occurs
  through `pmic_glink_log/.../pm8350b-debug@3`. This strongly supports ADSP
  Type-C policy, not a Windows/UEFI owner.

## UEFI binary evidence

**OBSERVED (FDF-selected):**
`Platforms/Xiaomi/garnetPkg/garnet.fdf` includes `Include/DXE.inc`
(lines 37, 76–79, 92), selecting:

| Binary path under `Binaries/garnet/QcomPkg/Drivers/` | SHA-256 |
|---|---|
| `UsbPwrCtrlDxe.efi` | `1ce07a84d4dea794c221a164e86790930d728aedeb114a283d72fa1fd97ae519` |
| `UsbConfigDxe.efi` (current forced-host) | `f6f50a35e7a321db171f4e5cade43a862667cde0878addf0e1dd341c6b4c1357` |
| `PmicDxeLa.efi` | `78d6f4519dbdb7fae2280421a2d0add6426e6ffbb884d08359e0947f406659df` |
| `PmicGlinkDxe.efi` | `fa55398550132b41670607e64434b8870185ce65db2beb204970a323ac677c04` |
| `QcomChargerDxeLA.efi` | `1eb493a9f2c5134607d12b9fb3124e5852263b58268d2bddfe3cb6f24fac4089` |
| `ChargerExDxe.efi` | `ae28e1e91e5947d17f30c048ffaea8610f91e3cfe48fa2d4d86d8d8346952138` |

- **OBSERVED:** historical `UsbConfigDxe.efi.recipe-9382.bak` is
  `9382f7f2292d1bafaade2c4fdac0abef8bfbe44a250be064789919f9e4331222`;
  it has a NOP at `0x1744` (`1f2003d5`). It is not the selected file.
  `UsbConfigDxe.efi.orig` is `4504cda7…`; `.forcedhost.bak` equals current.
- **OBSERVED:** current `f6f50a35…` has EBS callback `0x1738`; at `0x1744`,
  `bl 0x51e8` is present (verified parent bytes `a90e0094`). Thus EBS deinit
  runs. Its direct/transitive VBUS effect is **UNKNOWN**. The prior “now
  NOP'd” statement applied only to historical `9382f7f2…`.
- **OBSERVED:** UsbConfig DEPEX is
  `b0760469-970c-487a-a4b5-28db7b45cef1`,
  `f4e5c7d0-d239-47cb-aacd-7f66ef763238`,
  `157a5c45-21b2-43c5-ba7c-822fee5fe599`,
  `eb97088e-cfdf-49c6-be4b-d906a5b20e86`, then `AND AND AND END`.
  UsbPwrCtrl, PmicGlink, QcomCharger, and ChargerEx DEPEX are `TRUE/END`.

## UsbPwrCtrl / PmicSchg result

- **OBSERVED:** UsbPwrCtrl installs GUID
  `e07df17e-e79e-4150-9378-50623a14994a` (interface base `0x70a8`).
  `SetVbusEn` is slot `+0x50`, inferred ABI
  `EFI_STATUS SetVbusEn(UINT8 Port, BOOLEAN En)`, **without `This`**.
  Wrapper RVAs include `0x4b70` (SetVbusEn), `0x422c`/`0x472c` (read calls).
- **OBSERVED:** its selected backend is PmicSchg GUID
  `ae6ae96e-483f-42ae-9cc1-9fac1b584728`, slot `+0x60`, no `This`.
  PmicDxeLa (`78d6f451…`) table `0x2c420 + 0x60` points to `0x20200`:
  unconditional `mov x0,xzr; ret`. It performs no SPMI/MMIO/register access
  and returns success. Neighbor slots `+0x50`, `+0x58`, `+0x68` are likewise
  success stubs; `+0x70` returns unsupported.
- **OBSERVED:** static candidate 0 (`0x8190`; selectors `0x81e0/0x81e4=2/0`)
  dispatches to that stub. The `UsbConfig` call to slot `+0x50` is therefore
  code presence, not a physical OTG operation.
- **CONCLUSION:** **option A is ruled out** for the shipped Garnet binaries:
  calling `SetVbusEn` cannot source or disable VBUS.
- **OBSERVED:** `GetVbusDetect(port,&UINT8)` and
  `GetTypeCPortStatus(port,&status)` have no `This`. Type-C writers evidence
  a minimum **24-byte** output: byte `+0`, padding `+1..3`, `UINT32` fields
  `+4,+8,+0xc,+0x10,+0x14`. Enum meanings, live-backend provenance, and
  side-effect freedom remain **UNKNOWN**.

## Options and next step

1. **A — RULED OUT:** shipped `SetVbusEn` reaches the unconditional-success
   PmicSchg `+0x60` stub.
2. **B — direct PM8350B OTG/Type-C writes:** only possible source direction
   identified; G52 read-only probe ran, G53 test image built but not booted.
   EBS NOP mandatory. Risks unchanged: source/sink conflict, no ADSP fault
   policy, overcurrent, battery drain, backfeed. Owner: `VBUS_OTG.md`.
3. **C — retain powered hub and limit charging:** current safe path; investigate
   charge-disable/FV-cap/power-path policy only after ownership is proven.

**Superseded next step:** the read-only probe was built and booted as G52;
follow-up is the G53 unpowered-hub test (procedure in `VBUS_OTG.md`).

## Power budget

- **OBSERVED:** `N16_5100mah` is 5100 mAh / 4.5-V maximum; reported full
  capacity is 4968 mAh (`BATTERY_POWER.md`).
- **INFERRED:** allow hub 50–150 mA, BT 30–100 mA, SanDisk 100–300 mA,
  0.5–1.0 A inrush; planning envelope 0.3–0.55 A steady and 0.8–1.3 A peak
  at 5 V. At 0.55 A/5 V, assumed 85% boost efficiency and assumed 3.8-V
  nominal cell voltage, VBUS is ~3.2 W/~6 h from ~19 Wh; Windows/display/base
  load reduces it.
- **UNKNOWN:** exact device demand, hub capacitance, cable drop, and supported
  PM8350B current limit. Select none until measured.
