# ADSP on Windows — firmware and BattMngr compatibility facts

2026-11-29. Static + read-only Android evidence; no phone writes/builds here.
Load routes, ACPI/PIL prereqs and the built G54 image:
[ADSP_LOAD_PLAN.md](../../informes/ADSP_LOAD_PLAN.md). Charging evidence:
[BATTERY_POWER.md](BATTERY_POWER.md); gauge design:
[WIN_BATTERY.md](../../informes/WIN_BATTERY.md).

**Verdict (INFERRED):** partially feasible, unproven on garnet. Authentication,
DSP-ready, channel open and accurate readings are separate milestones. No
runtime success is claimed anywhere in this document.

## Reference drivers and binding (OBSERVED)

[WOA reference drivers](https://github.com/WOA-Project/Qualcomm-Reference-Drivers)
tree `ad6e4728`: 7280 ADSP `QCOM0A1B`, GLINK `QCOM0A84`, PMIC GLINK `QCOM0A8E`;
8280 ADSP `QCOM061B`, PMIC GLINK `QCOM068E`, battery `QCOM062A`. Extension INF
binds board SUBSYS, firmware `%13%\qcadsp7280.mbn`/`qcadsp8280.mbn`. Garnet
minipep is touch-specific ([PEP_MINIPEP.md](../../informes/PEP_MINIPEP.md)). [Topaz](https://github.com/MakrSas/topaz-woa/blob/main/docs/P9_audio.md)
boots stock ADSP; stale-SMEM restart reset the phone (battery differs).

## Garnet memory and firmware (OBSERVED)

- `MemoryMapLib.c:18`: PIL Reserved `0x84B00000+0x1C900000` (`Reserv`) contains
  ADSP `0x9F500000+0x03100000` through `0xA25FFFFF`; overlaps other named
  reservations. Reservation ≠ TZ access; audit HOBs/final map/attributes.
- `uefipil.cfg:23-55`: proxy GUID `36FE27E1-33E9-45AD-98DA-C88438CA8816`.
  `garnet.fdf:83-84` includes PIL/PILProxy + config (module GUID
  `1D317734-4083-47C6-83EA-E3A42F2A6BFF`); dispatch unproven. UEFI charger
  dependence on ADSP UNKNOWN. No dedicated `AdspLoaderDxe`/`SubsysDxe` found.
- `PILDxe.efi` SHA-256 `eff625be865ccfe84c9cbd8de2dc715ccd1421c936d77b5f5129af33ac59d3ee`.
- Dump `dumps/ramdump_dsm32bsod_a8371317_20261126_001233`: ADSP carveout held
  decayed Android residue (`QURT`, `lpass_audio`, `ADSP:DOG`, `BattMngr`); SMEM
  `0x80900000+0x200000` had no FIFO/zero GLINK indices → ADSP not running under
  Windows. Boot-separated evidence; charging still continued.
- Historical `collect/android_full_20261127T200050Z/mounts.txt`: `modem_a`
  `/dev/block/sde7` read-only `/vendor/firmware_mnt`; private
  `vendor_firmware.tar` has split images + `battmgr.jsn`; `garnet.dts:22437-22446`
  conditionally selects `adsp2.mdt`. Actual companion DTB/selection UNKNOWN.
  Never read qfprom.
- Offline (scratch `/tmp/opencode/garnet-adsp-offline-20261129`, 0700): ELF32
  MDT LOAD `0x87300000..0x8A400000`, outside the carveout; flags `0x08000000`
  suggest relocation. b00..b39 match b41 SHA-384 slots; b40 filesz 0. b41 has
  a Xiaomi-named cert chain verifying against its embedded root; fused-root
  match/signature acceptance UNKNOWN (carveout end `0xA2600000` exclusive).
  Hash consistency ≠ authentication.
- `qcsubsys7280.sys` has `\\Device\\PIL`/`DEVICE_STATE_AUTH_IMAGE`; 8280
  miniclass imports `BATTC.SYS`; 7280/8280 PMIC GLINK contain `QCOMBATT01`.
  Strings do not prove functionality.
- b15 and 8380 GLINK contain `PMIC_RTR_ADSP_APPS`; b15 also
  `msm/adsp/charger_pd` and power-supply property strings.
- Separate qebspil (stephan-gh) documents ESP/PAS on SC7180/SC8280XP/X1E:
  not proof for SM7435 split ELF or Windows.

## Android live facts (OBSERVED, 2026-11-29)

Source `collect/2026-11-29-android-adsp-info/info.txt` (read-only,
2026-11-29T13:23:38Z, serial `<GARNET_ADB_SERIAL>`, previous boot G52 Windows).
- `remoteproc0 3000000.remoteproc-adsp` running `adsp.mdt`; also cdsp
  `32300000`/`cdsp.mdt`, mss `4080000`/`modem.mdt`, wpss `8a00000`/
  `adrastea/wpss.mdt`.
- `/vendor/firmware_mnt/image`: `adsp.mdt` 7164 B + `adsp.b00..b39`,`b41`
  (no `b40`); same for `adsp2.*` — 42 files each. JSON: `adspr.jsn` 513,
  `adsps.jsn` 515, `adspua.jsn` 703, `battmgr.jsn` 516 B. All 87 names/sizes
  match archived `vendor_firmware.tar` (87/87, no extras); nothing copied.
- GLINK/rpmsg: `IPCRTR`, `PMIC_LOGS_ADSP_APPS`, `PMIC_RTR_ADSP_APPS`,
  `adsp_apps`, `fastrpcglink-apps-dsp`, `rpmsg_ctrl`. IPCC
  `0x0ED18000-0x0ED18FFF` (`ed18000.qcom,ipcc`) in `/proc/iomem`.
- power_supply: `battery`, `usb`, `wireless`,
  `ucsi-source-psy-soc:qcom,pmic_glink:qcom,ucsi1`. Type-C port0 data_role
  device, power_role sink; USB 4.833 V, current_max 0.5 A. INFERRED: powered
  hub = SDP 500 mA → slow charging under Windows.
- Battery 4.208 V, 90 %, Charging/Fast, 28.9 C, 1.576 A, counter 4.327 Ah
  (−8 mAh vs 13:11:54Z over G52). `pureason=0x80001`, `pdreason=0x2`.
- UNKNOWN: filtered `dmesg` empty (log restriction, not proof of no logs).

## BattMngr wire compatibility (OBSERVED tables; INFERRED conclusion)

Sources (sha256 prefixes; public files, local copy `downloads/battmgr_tables_20261129/` deleted 2026-11-30 after battery DONE — re-fetch by name):
`torvalds_qcom_battmgr.c` `4b7bf471…78ee8c51`, `pmic_glink.h` `52d177a6…f779f75c`,
v6.6/v6.12 `35c2c5b9…da13f`/`7033b4dd…b3490`; CAB `.sys` 8280-batt/glink
`11c651ea…b366`/`b6ca4a48…af0aa2`, 8380 `096c8a8d…5c81a`/`7c7fae24…f748b`.
Other prefixes: downstream crdroid/xtended/xiaomi `7d83be03…4cd1`/
`0ed167b4…fa5e9`/`3acc8687…0e813`; CAB 8280-batt/glink
`37ddd0cf…f72f9`/`b6d456ae…608908`, 8380 `ca80408d…47619`/`005e9a64…a14a`.

Header: `struct pmic_glink_hdr` **12 B** `{__le32 owner,type,opcode}`;
`OWNER_BATTMGR=32778=0x800A`, USBC `0x800B`, USBC_PAN `0x800C`;
REQ_RESP=1, NOTIFY=2.

| Opcode | Name | Request after hdr | Variant |
|---|---|---|---|
| 0x01 | BAT_STATUS | battery_id (16 B total) | SC8280XP/X1E |
| 0x04 | REQUEST_NOTIFICATION | battery_id,power_state,lo,hi (28 B; type 2) | all |
| 0x07 | NOTIFICATION | notification (16 B) | all |
| 0x09 | BAT_INFO | battery_id (16 B) | SC8280XP/X1E |
| 0x0c/0x0d | DISCHARGE/CHARGE_TIME | id,rate/percent,reserved (24 B) | SC8280XP/X1E |
| 0x30/0x31 | BAT_PROPERTY_GET/SET | battery,property,value (24 B) | SM8350/SM8550 |
| 0x32/33, 0x34/35 | USB/WLS_PROP_GET/SET | same 24 B | SM8350/SM8550 |
| 0x48 | CHG_CTRL_LIMIT_EN | enable,target_soc,delta_soc (24 B) | all |

Xiaomi downstream: `XM_PROP_POWER_MAX` ID **51** via `BC_XM_STATUS_GET 0x50` /
`SET 0x51`; also `0x05` DISABLE_NOTIFY, `0x36` SHIP_MODE, `0x40..0x44` WLS FW,
`0x48..0x4a` crdroid extras, `0x79` HBOOST clamp, `0x37/0x47` shutdown;
`BAT_MAX_POWER`/`BAT_SPEC` absent upstream. BAT property IDs
`0..26`: STATUS, HEALTH, PRESENT, CHG_TYPE, CAPACITY, SOH, VOLT_OCV, VOLT_NOW(7),
VOLT_MAX(8), CURR_NOW(9), CHG_CTRL_LIM(10), CHG_CTRL_LIM_MAX, TEMP(12),
TECHNOLOGY, CHG_COUNTER, CYCLE_COUNT, CHG_FULL_DESIGN, CHG_FULL, MODEL_NAME(18,
string), TTF_AVG(19, special 144 B path), TTE_AVG, RESISTANCE, POWER_NOW,
POWER_AVG, CHG_CTRL_EN(24), START_THR, END_THR. USB IDs 0..9 (ONLINE,VOLT_NOW,
VOLT_MAX,CURR_NOW,CURR_MAX,INPUT_CURR_LIMIT,TYPE,ADAP_TYPE,MOISTURE_DET_EN/STS);
WLS 0..6; source 1 AC/2 USB/3 Wireless. Notification codes (opcode 7, `&0xff`):
`0x30/32/34` property, `0x80` status, `0x81` info, `0x83` charging state; also
`BC_SHUTDOWN_NOTIFY 0x47`.

Sizes: property request 24 B, status **40 B total / 28 B payload** (seven
u32s — the scratch tables' 36/24 B claim is wrong; Linux `:207-232`), info
724 or 728 B payload / 736 B union max, strval 144 B, time/notify 16 B.
SC8280XP uses `status.charging_source` for AC/USB/WLS instead of 0x32/0x34.
Windows `qcpmicglink8280.sys :0x4f74/0x4f44/0x4ef4` builds type-1 16 B `01`/
`09` and 28 B `04`; 8380 `:0x5358/0x551c/0x54cc` equivalent 16/20/28 B (extra
word may matter). INF ClassGuids: battery `{72631e54-…}`, PMIC GLINK
`{4d36e97d-…}` (truncated in source). `qcpmicglink8380.sys` owner check `mov w8,#0x800a` at
`0x14000208c`; `0x800b`, `0x800c`, `0x800e`, `0x8010` at
`0x14000223c`, `0x140002400`, `0x140002848`, `0x1400029e8`
(first two high-confidence); 8280 owner check at `0x1400027b0/80c/868`;
literals `0x800A2008`/`0x800A0FB0` at `0x140002104`/`0x1400021d4` are tag/ETW,
not opcodes; `cmp #0x0d` at `0x14000451c`/`0x140005274` (low conf).
`cmp #0x48/80/81/83/35/09` around `0x14000449c..0x14000417c`. INF HW IDs: `qcbattminiclass8280.inf` `ACPI\QCOM062A` (DriverVer
12/16/2024,1.0.4195.6500), `QcPmicGlink8280.inf` `QCOM068E`; 8380
`QCOM0C2A`/`QCOM0C8E` (10/16/2025,1.0.4458.2600). **Parrot SM7435 HW IDs are
not among them.** 8380 checks notification `0x83`; DSP tolerance UNKNOWN.

Hexagon `adsp.b15`/`adsp2.b15` identical: `0x60171578..0x601715ac` checks
owner `0x800a`, opcode +8, indexes `0x6029ecb4`; handlers passed to
`0x60174250`. Branches: `01`→`0x60171668` (40 B), `09`→`0x60171a58` (736 B),
`04`→`0x601718a0` (16 B), `30`→`0x60171d00` (24/144 B), `31`→`0x60171e50`
(24 B), `32..35`→`0x601720e0`, `0x601721f0`, `0x601722e8`, `0x601723f8`
(24 B each), `07`→`0x60175240` (type 2, 16 B). `0x6017153c..0x601715ac`
dispatches on owner/opcode without reading type; enable ignores type (queue
UNKNOWN). `0x60171d20→0x600a5310` via pointer `0x60325044` accepts property
0..26 (19 → 144 B string path),
USB `0x60172104→0x600a5850` checks 0..15, WLS `0x6017230c→0x600a5c20` 0..7;
bounds ≠ platform support. Enable copies 3 fields at `0x6017190c`;
`0x600a4f50` sets a flag; `0x60175240` builds `{0x800a,2,7,value}`.

**INFERRED:** 8280 is the better first static candidate (exact 16-B info
request, matching response sizes); both need qcglink/qcsubsys/PEP/PoFx and
resources. Matching sizes ≠ runtime proof.

## Ranked plan (INFERRED; approval gates)

1. Static: map platform property backend/queue type checks, 8380 response
   layout, storage filters, signature/relocation.
2. First phone step only with approval: read-only Android listing/copy, or an
   approved UEFI DIAG image that only locates PIL and prints status/revision
   (no method calls, no UFS, no unapproved pauses).
3. ESP edits, loader invocation, DSP start, Windows drivers and charger-policy
   changes each need explicit approval + NOUFS audit. One variable per boot;
   avoid stale-SMEM restarts; monitor independently; keep NOUFS. DSP startup
   can alter charge/PD/thermal policy or reset the phone.
