# Audio — owner (feasibility, 2026-11-30)

**Decision (user 2026-11-30): audio PARKED.** Internal speakers: route A (own driver building ADSP SPF/GPR graph + q6prm clocks) **DISCARDED**; route B (Windows drives LPASS LPAIF DMA/TDM + clocks directly, bypassing ADSP, like Linux `lpass-cpu` on SC7280 Chromebooks) **KEPT OPEN**, untested — first gate = offline check that LPAIF/TDM/clocks are apps-accessible on SM7435 (WHEA risk if protected). BT audio works; USB audio untested.
Status: **not started on Windows**. Offline feasibility only; no image/driver built.
Merged from root `AUDIO_DEEP_RESEARCH.md` (Brave Deep Research, archived in
`docs/archive/2026-11-30-docs-snapshot-pre-audio.tar.xz`) + local Android/DTS evidence.

## Hardware chain (OBSERVED, Android boot of 2026-11-27, `collect/android_full_20261127T200050Z/`)

- Sound card `parrot-qrd-snd-card` (`asound.txt`), machine driver `waipio-asoc-snd`
  (`soc:spf_core_platform:sound`); audio DSP = **ADSP** (SPF/GPR: `gprsvc:q6prm`, `audio-pkt`),
  the same ADSP G59 already loads in UEFI (`ADSP_LOAD_PLAN.md`).
- LPASS digital codec: `lpass-cdc`, `rx-macro`, `va-macro`, `rx_swr_ctrl`/`va_swr_ctrl`
  (`swr-wcd`, SoundWire), WSA/WSA2 core clocks present; `lpass_tbu` SMMU `151f5000`.
- Analog codec **WCD937x** (`wcd937x-codec`, two `wcd937x-slave` SoundWire devices;
  `garnet.dts:25346/25408/25534`); headset jack via extcon `wcd937x-codec`.
- Speaker amps **2× Awinic AW88261** (driver `aw882xx_smartpa`; dmesg `aw882xx 2113 detected`, `chip name:AW88261` for `2-0034`/`2-0035`, `dmesg_now.txt`) on I2C bus 2, addr `0x34`/`0x35`
  (`driver_bindings.txt`; DTS `garnet.dts:15707/15723`, parent INFERRED `i2c@988000`):
  #0 reset GPIO 43, IRQ GPIO 107, spksw GPIO 106; #1 reset GPIO 34, IRQ GPIO 48
  (GPIO controller phandle `0x147`, INFERRED TLMM). Data path: TDM (`qcom,msm-dai-tdm`,
  `garnet.dts:22456`, pri-rx clk `0x177000` = 1.536 MHz).
- Firmware/config in vendor: `vendor/firmware/aw882xx_acf.bin`, `vendor/dsp/adsp/*.so.1`
  modules, mixer paths `vendor/etc/audio/sku_parrot/foursemi/mixer_paths_parrot_qrd.xml`
  (`vendor_firmware.tar`, `vendor_etc_text.tar`). Android also exposes `USB_AUDIO-RX/TX`
  via ADSP (`uaudio-qmi`).
- PMIC haptics `pm8350b-swr-haptics` sits on SoundWire (not audio output).

DTS resource tables (LPASS macros, 4 SoundWire masters, WCD937x supplies/reset GPIO 102, AW88261 I2C
`i2c@988000` QUPv3 SE2 GSIV 635, LPI `0x3440000`, TDM pins, GPR `adsp_apps`, SMMU SIDs): `collect/2026-11-30-audio-dts-facts.md`.

## Windows status (user-OBSERVED 2026-11-30)

- **Bluetooth audio output works**: Windows sounds played on the PC speakers over the BT link
  (USB BT dongle + PC as A2DP sink). Boot/endpoint IDs not captured (SSH down at check).
  Independent of the internal chain below.

## From Brave research (UNVERIFIED, not Garnet evidence)

- Candidate Windows packages: Qualcomm Aqstic ARM64 INFs `qcasd8380.inf`, `qcasd8480.inf`
  (Snapdragon X/laptop); IDs `ADCM\QCOM0CE6`, `AUCD\QCOM0FCD`,
  `QCASD\VEN_QCOM&DEV_0FCD&SUBSYS_QCB08480` = inspection targets only. SM7435 support UNKNOWN.
- Brave: Garnet references with two AW88261 — now CONFIRMED by local dmesg (above). Brave found no SM7435/WCD937x/Garnet support in `qcasd8380`/`qcasd8480`; their IDs `QCB08480`, `CRD08480`, `MSHW0777` are other platforms → inspection candidates only, not installable.

## INFERRED

1. Internal audio on Windows needs the full Qualcomm stack: ADSP audio services (SPF/GPR over
   GLINK), LPASS codec/SoundWire drivers, WCD937x + AW882xx drivers, machine/endpoint
   topology, ACPI nodes and calibration. No public Windows driver for WCD937x/AW882xx on
   SM7435 is known → high effort; donor packages (SC7280/8280, `PERIPHERALS_DRIVERS.md`) are
   reference only.
2. **USB Audio Class is the cheapest first test** (inbox `usbaudio2.sys`, xHCI already works,
   no ADSP involvement). Bluetooth audio depends on the BT stack; it says nothing about speakers.

## UNKNOWN

- Windows-visible IDs for any audio block (none in current DSDT); WCD937x/AW88261 I2C/SWR
  details beyond DTS; ADSP audio firmware/ACDB needed by a Windows driver; whether any
  Aqstic package enumerates on SM7435.

## Windows driver packages (static, 2026-11-30)

OBSERVED — offline only; no binary executed, no device write. Full detail in the four reports below (pointers, not duplicated here).
- **Downloaded**: 40 CABs, 4 platforms, from public `WOA-Project/Qualcomm-Reference-Drivers` commit `ad6e472836d4…` (Windows Update/WHCP-signed): `7280_WINDOWS_CLS/200.0.15.0` (10), `8280_QRD/200.0.68.0` (10), `8380_CRD/200.0.57.0` (13), `1000_CLS/200.0.5.0` (8180/X1E, 7). Path `downloads/audio_infs_20261130/`; provenance `SOURCES.txt`, per-INF IDs `HARDWARE_IDS.txt`. Repo tree has no SoundWire/WCD/LPASS/Awinic/CS35L/WSA CAB names.
- **Enumeration chain** `ADSP→ADCM→AUCD→miniport` (method-enumerated `CHLD()` IDs, not flat HIDs): SC7280 `ADSP\QCOM0A22`(qcadcm) → `ADCM\QCOM0AC1`(qcaucd) → `AUCD\QCOM0A29`(QCAUD miniport); 8280 `QCOM0622`→`QCOM06C1`→`QCOM0629`; 8380 `QCOM0C22`→`QCOM0CC1`→`QCOM0C29`. SlimBus sibling `ADSP\QCOM0A0F`/`060F`/`0C0F`→`qcslimbus`; FastRPC `ACPI\QCOM0A5C/0A82` (8280 `065C/0682`, 8380 `0C5C/0C82`).
- **`_SUB` board matching** in extension INFs: `CRD07280`/`QRD08280`/`CRD08380`; donor DSDTs return `AUSS="IDEA4001"` (X1E ADSP) and `PSUB="CRD08380"` (ADCM/AUCD). G59 has no matching `_SUB` or audio nodes.
- **PEP `_DSM`**: UUID `8d5ca34c-ae83-4a2a-9dd1-a74ffead548b` exposes subsystem `{"adsp",1,2}` and tests `ADSP._STA` → donor audio depends on full Qualcomm PEP; Garnet `minipep` is touch-only.
- **ADSP contract**: `qcadcm` carries `adsp_apps`, GLINK/GPR/SPF/ACDB strings; `qcadsprpc` `fastrpcglink-apps-dsp` + PD `msm/adsp/audio_pd`; `qcadsprpcd` `lib%s_skel.so`, `ADSP_AVS_CFG_PATH`. Garnet DTS: GPR channel `adsp_apps`, packet `apr_audio_svc`, GLINK label `lpass`, remote PID 2, `adsp2.mdt` — naming-compatible only; ABI/ACDB match UNKNOWN.
- **No codec/amp support found**: no WCD937x/WCD938x/WSA/AW88261/Awinic/CS35L/SoundWire/MI2S/TFA driver or binding in any CAB or binary. `qcslimbus` is **SlimBus** (`SLM1.bin`, BAM `0x03A84000`), not SoundWire — mismatch with Garnet's four SoundWire masters.
- **Do-not-install**: `qcsubsys_ext_adsp8280` requests `ADSPRestartEnabled=1`, `SubsysUefiLoadedImageAction=2`, `FreeReservedMemory=1` → would restart/free UEFI-owned ADSP (`WIN_BATTERY.md:28-34`). No inspected audio INF installs PIL/subsystem. All binaries ARM64/PE, INFs NTARM64, catalogs DER PKCS#7; patching INFs breaks WHQL catalog validity (not verified offline).

INFERRED feasibility: DSP-only **low**, headset **implausible**, speakers **least plausible**. Blockers: ABI/ACDB, board-specific AUCD GPIO/IRQ/slave resources, full PEP, absent WCD937x/SoundWire/AW88261 Windows path. Do not fake donor IDs/MMIO/GSIV/`_SUB`/`CHLD`; trace each `MmMapIoSpaceEx` before any experiment (qcipcc precedent).

Cross-check vs `collect/2026-11-30-audio-dts-facts.md`/garnet.dts: all garnet literals cited by the reports agree — `va-macro 0x33f0000`, `va_swr_master 0x33b0000`, `rx_swr_master 0x3210000`, `wsa_swr_master 0x3250000`, `lpass_tbu 0x151f5000`, `i2c@988000` GSIV 635, GPIOs 43/107/106/34/48/102, `adsp_apps`. Raw 7280/8280 binary literals map on garnet to `0x03200000`=rx-macro, `0x00988000`=QUP SE2 I2C base, `0x031F0000`=disabled wsa2_swr_master, `0x009C0000`=QUPv3 geni SE wrapper `0x9c0000` (I2C parent): all **COINCIDENCE** (untraced constants, no MMIO call established); SC7280 mapping **UNKNOWN** (no 7280 DTS locally). No report claims them as garnet mappings. One contradiction: `X1E_ACPI_AUDIO_MAP.md:17` calls `QCOM0622/QCOM0C22` "ADCM child"; INF + `HARDWARE_IDS.txt` show they are the ADSP child that *is* qcadcm, while real ADCM children are `QCOM06C1/0CC1/0CE6`.

Reports: `downloads/audio_infs_20261130/{INF_ANALYSIS.md,SYS_RE.md,X1E_ACPI_AUDIO_MAP.md}` + `HARDWARE_IDS.txt`, `SOURCES.txt` (CABs/extracts deleted 2026-11-30, `TRIMMED.txt`; re-fetch via SOURCES).

Practical paths: USB Audio Class (inbox `usbaudio2.sys`, xHCI proven) and Bluetooth audio (inbox; **user-OBSERVED working**, above) are the only practical audio paths now.

## Next checks (no device writes)

1. USB audio dongle on running Windows (read-only: device enumerates, plays); inbox `usbaudio2.sys`, no ADSP involvement.
2. Capture BT audio endpoint/stack IDs when the SSH link is up (function already OBSERVED working).
3. Only if internal audio is pursued: static-trace `MmMapIoSpaceEx` call sites in `qcadcm`/`qcaucd`/`qcslimbus` and confirm ADSP SPF/GPR/ACDB ABI + full PEP/endpoint match before any INF or ACPI experiment. No install, no donor-ID faking.

## Sources

- Brave Deep Research transcript (conversation `09dce5c4d3a328c3c1b21dfd9ebbb71c4773`): https://search.brave.com/ask?enable_research=true&q=Research+audio+bring-up+for+Windows+11+23H2+ARM64+on+the+Xiaomi+Redmi+Note+13+Pro+5G+%28garnet%29%2C+Qualc...&conversation=09dce5c4d3a328c3c1b21dfd9ebbb71c4773
- Project-Silicium Mu-Silicium: https://github.com/Project-Silicium/Mu-Silicium
