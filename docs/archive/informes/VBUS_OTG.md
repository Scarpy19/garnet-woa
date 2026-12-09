# VBUS / OTG source (option B) — register map, hook, G53 test

2026-11-29. Historical option-A study: [UEFI_VBUS_STUDY.md](UEFI_VBUS_STUDY.md).
Register research/safety: [PM8350B_REGMAP.md](PM8350B_REGMAP.md). No write is
approved except the built G53 test image (booted only with an **unpowered** hub).
Sources: **ML** mainline `qcom_pmic_typec_port.c`, `qcom_pmic_typec_pdphy.c`,
`qcom_pmic_typec.c`; **S5** `kernel/msm` `d43abf64`/`98fde434` `smb5-reg.h`,
`smb5-lib.c`,`qpnp-smb5.c`; **RB5** manual 80-88500-4 (`SCHG_P_TYPEC_*` at
`0x150B`); **P55** patch `cf2d4fe5` (pm8550b `typec@2b00`
`reg=<0x2b00>,<0x2d00>`, VBUS `0x2700`); **V** `qcom_usb_vbus-regulator.c`
+ PM8550B patch `bbda7b708359`; **Q2** Qualcomm PM8350B v2 address list.
Confidence: M = exact PM8150B-class field at matching address, L = SMB5 analogy,
U = undefined/absent. No public PM8350B header; do not copy SMB5 units blindly.

## Verdict (2026-11-29): VBUS works via ADSP

Everything below is **superseded history** (PMIC-write / UEFI-hook path); the working route needs none of it.

- **OBSERVED:** G59 `27f02bc5…` (unchanged) + PC cable; user swapped in an **unpowered plain 4×A hub** (`214b:7250`) at the boot menu → Windows booted from SanDisk on the hub (`the per-boot image history:332`). Windows: `PowerOnline=False`, `Charging=False`, hub + disk OK. Android (`collect/2026-11-29-otg-probe-nohub.txt` / `-hub.txt`): ADSP (`ucsi_glink` / `qti_battery_charger` via PMIC GLINK) sources VBUS 5.2 V, 1.5 A; no apps-side vbus/otg regulator.
- **INFERRED:** ADSP charger FW sources VBUS autonomously on Rd attach once loaded by UEFI PIL (as in Android); G53/G55 PMIC writes unnecessary.
- **UNKNOWN / OPEN:**
  - SUTOUG 12-in-1 WORKS on G59 unpowered (boot 17:29:18 RTC 2026-11-27 Windows clock, user 2026-11-29); with PD charger in its PD-in the phone charges (PowerOnline/Charging True). **Unplugging the PD charger while Windows runs = unsafe:** freezes (probe `tools/win/pdswapprobe.ps1`), 2nd unplug → BSOD `0x7B` INACCESSIBLE_BOOT_DEVICE (dump `dumps/ramdump_g59pdswap_27f02bc5_20261129_234506`, summary the G59 PD-swap analysis): SUTOUG internal hub `1A40:0101` devnodes queued for deletion; no validated culprit driver. INFERRED: PD power-role handover glitches the hub → boot-device path lost; not fixable in UEFI/PMIC. Mitigation: USB selective suspend OFF (2026-11-30, `garnet_settings_20261128.md`) → 4 unplugs, no BSOD; still ~1 s freeze, disk stalls ≤4.8 s, BT dongle reconnects (n=4, not proven). Safest: change charger with Windows off or use the 4×A hub.
  - **Drain (10-min soak, screen on, hub + SanDisk):** OBSERVED 16990→16801 mWh (one 189-mWh step) and 4234→4207 mV in 9.4 min; est 89→88 %; WMI `ChargeRate` 2879→3517 while `Charging=False`. INFERRED: ~1.2–3.5 W (ChargeRate likely = discharge mW; mWh quantized) → roughly 5–15 h. UNKNOWN: exact figure.
  - Modern Standby with hub-powered disk: **OK** (boot 16:53:55 RTC: 75 s, 9.7, 1.9 min; disk+hub up, no removal events; `tools/win/standbyprobe.ps1`).
  - Current limit beyond 1.5 A.
- **Procedure:** `fastboot boot` G59 with PC cable → at boot menu swap to unpowered hub → wait ~10 s → USB Storage. Never unplug the hub while Windows runs. Soak powercfg change restored (log).

## Map: +0x1600 displacement (OBSERVED static / INFERRED identity)

Garnet (SID 3, SPMI bus 0) = SMB5 base + `0x1600`: CHGR `0x2600`, DCDC `0x2700`,
BATIF `0x2800`, USBIN `0x2900`, TYPEC `0x2b00`, MISC `0x2c00`. Q2 lists
`2b04/05`, `2b06–0f`, `2b44/46/48/4c/4e/50/52` (PM8150B offsets) and
`2704/05`, `2706–09`, `270b–0f`; G52 confirmed identity (below).

| Variant | Port | PDPHY | DCDC/VBUS | Conf |
|---|---|---|---|---|
| PM8150B | 1500 | 1700 | 1100 / 1100 | M (16 IRQs) |
| PMI632 | 1500 | none | — | M (8 IRQs, extra +72/+73) |
| PM8550B | **2b00** | **2d00** | **2700** | M (PM8150B fallback) |
| PM8350B Garnet | **2b00** | U (2d00?) | **2700** | M addr / L fields |

### TYPEC (base 0x2b00)

| Abs | Fields | Conf |
|---|---|---|
| 2b04/05 | PERPH_TYPE/SUBTYPE; read first | M |
| 2b06 | SNK Rp: b0 short, b1 3P0, b2 1P5, b3 std; DAM b4/b5/b6 = 500/1500/3000 mA (ML) | M |
| 2b08 | SRC: b0 Ra/Ra audio, b1 Ra open, b2 Rd/Ra+VCONN, b3 Rd/open, b4 debug, b5 hi-batt | M |
| 2b09 | b5 attach/detach | M |
| 2b0a | b5 VSAFE5V, b6 VSAFE0V, b7 USBIN<LV — VBUS poll target | M |
| 2b0b | b7 water, b6 SNK(0)/SRC(1), b5 VBUS_DETECT, b4 err, b3 debounce, b1 orientation, b0 attach; b2 undefined (RB5 CCOUT/VCONN-OC conflict) | M b0–1,b3–7 / L b2 |
| 2b0d | b1 legacy, b0 non-compliant | M |
| 2b0f | micro-USB/U_USB status | L |
| 2b44 | b4 try-snk, b3 try-src, b2 EN_SRC_ONLY, b1 EN_SNK_ONLY, b0 disable (cmd bits b2:0; read = current command) | M |
| 2b46 / 2b48 | VCONN (b2 orient,b1 value,b0 src) / CCOUT (buffer,value,src) | M / L |
| 2b4c / 2b4e / 2b50 / 2b52 | debug src / crude sensor / exit-state / **Rp advertise b1=330 µA,b0=180 µA,00=80 µA** (not OTG current) | L / L / L / M |
| 2b5e / 2b60 / 2b62 / 2b6a / 2b70 | INT_EN_1/2, DEBOUNCE, SBU, U_USB_CFG — not probed | L |

PDPHY base `0x2d00` unproven: +40 MSG_CFG, +42 TX_SIZE, +44 TX_CTRL,
+46 EN_CTRL, +48/4A RX_SIZE/STATUS, +4B RX_ACK(clear), +4C FRAME_FILTER,
+4E BIST, +60/62 TX buf, +80 RX buf. `0x4A` undefined. S5 `TYPE_C_CFG_REG` is
USBIN+0x58 = `0x2958` (BC1P2_START_ON_CC b7), **not** `0x2b58`.

### DCDC / OTG (base 0x2700)

| Abs | Fields | Conf |
|---|---|---|
| 2704/05 | PERPH_TYPE/SUBTYPE; read first | M |
| 2706/07 | ICL_MAX/ICL status — not OTG state (G49 `2707=0A`) | L |
| 2708 / 270a | AICL ICL b6 soft limit / AICL b0 done | L |
| 270b | b6 USBIN suspend, b4 use USBIN, b3 use DCIN, b2:1 path, b0 valid source; **no OTG_STATE/OTG_OC bits** | L |
| 2740 | **CMD_OTG b0 OTG_EN** (write cmd; read = latch) | M |
| 2750 | FSW_SEL | L |
| 2752 | OTG_CURRENT_LIMIT_CFG mask b2:0: PM8150B `02`=1.5 A (min 0.5, step 0.5); generic SMB5 0.5–1.0 A/250 mA; PM8550B `0x53` 1.0–3.5 A | M enc / L silicon |
| 2753 | OTG_CFG b1: 0=SW/register control, 1=Type-C HW; PM8550B uses `0x56` b0 instead; **absent from Q2** | U |
| 2756 | b5 USBIN mid-comp fault, b4 collapse fault | L |
| 278c / 27c4 | boost threshold b7:6 (3.3/3.4/3.5/3.6 V) | L |

`DCDC_OTG_STATUS`, `BOOST_SOFTSTART_DONE`, `OTG_OC/FAULT`, `OTG_STATE` are
undefined in S5/ML/V; DCDC `0x0D` has no OTG meaning. Poll `2b0a` b5/b6 and
`2b0b` b5/b6/b0 instead (U).

## Linux enable order (static, no delay in either tree; SUPERSEDED)

S5: `smblib_set_charge_param(otg_cl)` → `2752=(uA-500k)/500k` (`smb5-lib.c:708`), `smblib_masked_write(2753,b1,0)` SW control (`qpnp-smb5.c:2805`), `smblib_vbus_regulator_enable()` → `2740` b0 (`smb5-lib.c:1866`).
Mainline: `base+0x53` b1=0, `base+0x40` b0=1, `base+0x52` limit; `qcom_pmic_typec_port_set_vbus()` polls `base+0x0A` b5 (100 µs / 250 ms); `set_cc()` writes `0x52` + 2 ms debounce; `start_toggling(SRC)` `0x44=0` then `=0x04`; `set_vconn()` masked-update `0x46` (reads `2b0b`, writes `2b46` with `EN_VALUE|orientation`). No explicit write delays.

## G52 readback (OBSERVED, one boot, powered hub → sink/UFP, 2026-11-29)

`tc1 2b04=02 2b05=85 2704=02 2705=81 2b06=02 2b08=00 2b09=63 2b0a=19`
`tc2 2b0b=A9 2b0d=04 2b0f=00 2b44=02 2707=0C 270b=E2 2740=C3 2752=02`
CHGR `2600=02/80`. Android (other boot) = device/sink, SDP 500 mA. Never mix boots.

- Identity HIGH: type `02` on all three; subtype `=(base>>8)+0x70` (2600→80,
  2700→81, 2b00→85) mirrors the +0x1600 shift. `0x2700=DCDC`, `0x2b00=TYPEC`.
- `2b06=02` b1 Rp_3P0 (L vs Android SDP); `2b08=00` no Rd/Ra (M, agrees sink);
  `2b09=63` b5 attach=1 (L); `2b0a=19` b5/b6/b7=0 (L, not VBUS evidence).
- `2b0b=A9`: b5 VBUS=1, b6=0 SNK, b4=0 err, b3 debounce, b2=0 VCONN OC
  (M b3–7; b0–1 conflict L). `2b44=02` ⇒ forced sink (HIGH field/M silicon).
- `2707=0C` dynamic vs G49 `0A` (L); `270b=E2` suspend=1, b4/b3/b0=0,
  path[b2:1]=01 — conflicts with VBUS detect/charging: stale/mismatched, not
  OTG evidence (L). `2740=C3` OTG_EN latch=1 despite sink role — do not decode
  b1/b6/b7; repeat 1-write is a `regmap_update_bits` no-op, force 0→1 only if
  an edge is needed (unproven). `2752=02` = 1.5 A under PM8150B params, 1.0 A
  under generic SMB5; no measurement.

## Early hook placement (OBSERVED static; SUPERSEDED — no hook needed on G59)

KEP `NULL|SiliciumPkg/Library/KernelErrataPatcherLib/KernelErrataPatcherLib.inf` → BdsDxe (`SiliciumPkg.dsc.inc:470-473`, `BdsDxe.inf:104-105`, depex TRUE). Ctor `:848-865` creates ReadyToBoot event; `ReadyToBootHandler :824-846` installs gBS hooks + `KepTouchAvddVote`; SPMI (`KepTouchClocks :628-685`, `KepTypeCProbe :496-533`, `mKepSpmi :294`) runs at EBS in `KepExitBootServicesHook :769-820` (`:817`). `BmBoot.c:2018` signals ReadyToBoot before `ConnectDevicePath :2057` / `BmGetNextLoadOptionBuffer :2058` (`ConnectAll :703/:780`); `MsBootPolicy.c:636` ConnectAll, `:681` USB SFS scan, `:687` 6 s retry (`:563`); `BdsEntry.c:927/:955/:972/:1119/:1143`. EBS too late; ReadyToBoot early enough.
Candidates (none approved): (a) `BootManagerLib/BootManager.c:39-58` hook `:42-48` (add KEP to `BootManagerLib.inf`); (b) KEP ctor protocol notify on SPMI GUID `FA5F306B-F47D-4AC4-A47D-882F8204EC30` (`:226-228`, ABI `:230-250`) + `LocateProtocol` fallback (race: KEP loads before UsbConfigDxe); (c) `VbusSrcDxe` in `garnetPkg/Include/DXE.inc:94` (after `UsbInitDxe :93`). UsbConfigDxe EBS cb `0x1738`, `bl 0x51e8` at `0x1744` (`a9 0e 00 94`); `9382f7f2…31222` = same binary with `1f 20 03 d5` (NOP), exactly 4 bytes. Other `SetVbusEn` sites `0x45fc`, `0x7af4` (`w1=0`), `0x8188` (`w1=1`); EBS deinit `+0x60` at `0x52c8`. All reach PmicDxeLa `78d6f451…` PmicSchg `+0x60` → `0x20200` `mov x0,xzr; ret` — no HW effect (UEFI_VBUS_STUDY.md). Windows INFERRED: no PM8350B OTG driver → VBUS stays as left by UEFI (EBS NOP required).

## G53 result / G55 plan (SUPERSEDED — ADSP sources VBUS on G59; PMIC writes unnecessary)

**OBSERVED, G53 single boot** (`b0aee62a…`, unpowered SUTOUG ST-HB029,
static <=450 mA): `pre 44=02 52=02 40=C3 0b=02`; `post 40=C3 52=02
44=04 08=08 0A=D9 0B=CB`. Hub LED stayed off and no SimpleFileSystem handle
appeared. G53 kept its guards and writes: OTG command forced 0->1 at `2740`,
then `2b44=04`; it does not write `2753`. The PM8350B v2 address list contains
`2740/2752`, not `2753`.

**INFERRED (PM8150B-class analogy, not PM8350B proof):** `2b08=08` Rd/open, `2b0b=CB` attach/SRC/water, `2b0a=D9` vSafe0V/no VBUS; `2740=C3` matches the G52 sink latch → no boost. No usable VBUS; gate unknown.

**UNKNOWN:** PM8350B SMB5 `DCDC_CMD_OTG` semantics, `2753` access, boost/FET topology, charger/ENG/secure gate, ADSP ownership. SMB5 analogies only: `+0x40` cmd, `+0x53.b1` SW-control clear, `qcom,otg-cl-ua`, 0.5--3.0 A; `SEC_ACCESS +0xD0=0xA5` unlock exists on older SCHG but is neither evidence G53 needs it nor authorized.

### G55 `3233cc42…` — booted 2026-11-29 (image deleted), read-only diagnostic (pre-ADSP, G52 base)

One variable vs G53: 48 extra bounded 1-byte reads after the SRC/attach/post sequence (no writes/delay/role change); keep G53 guards/EBS NOP/rollback (`Rollback` on read failure). Four lines: `2706-0D` (8), `2741-4F` (15), `2750-5F` (16, `2753` read-only), `2B0C-0F,2B40-44` (9). Candidate patch: the G55 candidate patch.

**Recovery / backfeed:** G53 may retain `EN_SRC_ONLY` across warm reset → full power-off, then Android boot no hub so ADSP reinitializes Type-C (warm boot unproven). Post-G53 (`collect/2026-11-29-post-g53-android.txt`): port0 sink, Charging 76 %, SDP 500 mA. Do not boot G52 with a powered hub (backfeed); unplug first.

### G55 result (2026-11-29; SUPERSEDED)

OBSERVED (boot B, plain 4xA hub): SRC+Rd attach, `2b0a=D9` vSafe0V → no VBUS; SUTOUG (boot A) missed Rd within 2 s (G53 saw it; see verdict). Android powers the same 4xA hub + sticks (user, 2026-11-29) → hardware can source VBUS. Static decode (GPT): the G55 decode analysis — no read byte is a known OTG status/fault; `2b0b.b7` = water-detect (analogy). Top hypothesis: ADSP/PMIC GLINK owns boost (High). Android comparison (`tools/android/otg_probe.sh`) done → verdict above.
