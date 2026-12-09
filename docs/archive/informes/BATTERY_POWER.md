# Battery and charging power

Register research and unresolved FV/FCC/ICL encoding: [PM8350B_REGMAP.md](PM8350B_REGMAP.md).
Working Windows battery owner: [WIN_BATTERY.md](../../informes/WIN_BATTERY.md) (static gauge design superseded, archived in snapshot #7).

Scope: Android/UEFI evidence, Windows state, read-only PM8350B probe. USB source/VBUS: [VBUS_OTG.md](VBUS_OTG.md) (historical: `UEFI_VBUS_STUDY.md`). ADSP/BattMngr: [ADSP_WINDOWS_RESEARCH.md](ADSP_WINDOWS_RESEARCH.md), [ADSP_LOAD_PLAN.md](../../informes/ADSP_LOAD_PLAN.md).

**Charging on ADSP images (OBSERVED, G56f/G57):** once `ProcessPilImage(L"FULL_ADSP")` succeeds, the G51/G52 EBS float-voltage write `0x2658 = 0x4B` is skipped (`mKepAdspStarted`); ADSP/charger_pd manages charging and the Windows battery reports through GLINK (`WIN_BATTERY.md`). The 4.35 V UEFI write below applies only to pre-ADSP images (G51/G52) and is per-Windows-boot.

## Android charging architecture (OBSERVED)
- Charger/gauge control is ADSP `msm/adsp/charger_pd` through `qcom,pmic_glink` (`PMIC_RTR_ADSP_APPS`, `lpass`). Children include battery-charger, UCSI-glink, and altmode-glink.
- Charger PMIC is SID3 PM8350B; SMB1394 charge pumps are bus1 SIDs 9/0xB. Apps VADC exposes thermals, `ichg_fb`, `iin_fb`, and USB input, but no apps-side VBAT/IBAT/SOC channel.
- Pack: N16 5100 mAh design / 4968 mAh full, 4.5 V max. Android has ADSP firmware and `battmgr.jsn`; Android remoteproc0 was running.

## Windows/UEFI ADSP state (OBSERVED)
- In `dumps/ramdump_dsm32bsod_a8371317_20261126_001233`, ADSP carveout `0x9F500000+0x3100000` contains decayed Android residue, not a fresh load; it is Reserved and not reused by Windows.
- SMEM `0x80900000+0x200000` has no ADSP remote FIFO and zero GLINK indices. INFERRED: ADSP was not running at this Windows dump.
- UEFI has GLinkDxe/PILDxe/PmicGlinkDxe/QcomChargerDxeLA/ChargerExDxe. ChargerEx GUID `6edc8a6d-2663-43cd-90ff-4621ffd10df5` exposes presence and voltage, not SOC. UEFI configuration and actual ADSP load path are otherwise UNKNOWN.
- OBSERVED operational result: charging continues under Windows while ADSP is not running. The hardware/firmware supervision mechanism and full-charge behaviour remain UNKNOWN.

## PM8350B read-only map and G49 (OBSERVED)
- SID3 CHGR base `0x2600`, DCDC `0x2700`; BATIF `0x2800` and MISC `0x2C00` are INFERRED from related SMB parts. PM8350B REVID subtype is `0x32`.
- G49 user transcription (ext-powered hub, SOC rising, not hot): `t=02/80 s1=83 s2=19 s7=34 en=85 fcc=07 fv=83 je=99 | icl=0A pp=E2 bt=00 wd=00`.
- OBSERVED: `0x2600` is a charger-family peripheral; exact type/subtype naming is UNKNOWN. The prior SMB5 FV/FCC/status bitfield decode is invalid for this PM8350B generation: `fv=0x83` is outside the SMB5 range and `s7/en/je/pp` contradict those bitfields.
- INFERRED: FV likely encodes about 4.46–4.47 V using an SMB2-like 7.5 mV formula; FCC/ICL are low enough to fit slow charging. Exact float voltage, JEITA state, termination, and watchdog meanings are UNKNOWN. No PMIC writes were made.

- Stock UEFI log from the pre-Mu boot (dump `dumps/ramdump_dsm32bsod_a8371317_20261126_001233`): `Vbat=3955mV`, `Ocv=3955mV`, no charging error, SDP charger, battery ID ~100 kΩ; no SOC. ADSP carveout held decayed Android leftovers (strings `QURT`, `lpass_audio`, `ADSP:DOG`, `BattMngr`) but ADSP was NOT running under Windows (SMEM glink FIFO never created). BOOT-SEPARATED evidence.\n\n## Windows battery presentation options
- **D (now):** charge without a Windows gauge; lowest risk.
- **C (sketch):** KEP ReadyToBoot snapshot of ChargerEx voltage/presence, DSDT `PNP0C0A` `_BIX/_BST`; boot-time only and no SOC. Proposed `0xA7ED7000` is inside the FV and must not be used; see design.
- **B:** read-only battery miniclass over SPMI is risky: apps has no VBAT/SOC path and ownership is unknown.
- **A:** full ADSP/PIL/IPCC/GLINK/miniclass stack is phase-3 scale; required drivers/firmware and correct parrot addresses are absent.

## Safety (INFERRED)
Prefer the powered hub's low-current source; do not test high-power PD charging under Windows until full-charge supervision is evidenced. A read-only Android comparison of SID3 `0x2670` may constrain FV encoding, but must not read qfprom or write registers.

## Charge-voltage check 2026-11-29 (Android, boot after G48 Windows session)
- OBSERVED (Android, read ~1 min after adb up, 11:40:38Z, KernelSU su read-only; collect/2026-11-29-charge-check.txt): voltage_now 4.237 V, capacity 90 %, status Charging/Fast, current_now 0.902 A, temp 30.1 C, voltage_max 4.500 V, health Good; dumpsys max charging 1.02 A / 4.236 V. bootinfo pureason 0x80001, pdreason 0x2.
- INFERRED: no overcharge evidence (cell far below 4.5 V) after the Windows session; battery still in CC phase at 90 %, so the session never reached the float-voltage limit — test does NOT discriminate fv=0x83 4.47 V vs 4.91 V. Android/ADSP was already charging when read.
- Next to resolve FV: (a) read-only KEP probe of CHGR+0x58 (0x2658; garnet setter uses 3.6 V + 10 mV/code at +0x58, see PM8350B_REGMAP.md) or (b) Windows session until charging terminates (~100 %) then this same read. Keep monitoring.

## G50 FV probe (2026-11-29, separate boot from G49)
- OBSERVED (G50 b0ada511, PM8350B SID3): 0x2650=02 0x2651=07 0x2652=00 **0x2658=5A** 0x2659=64 0x265A=03 0x265B=00 0x2660=84 0x2661=07 0x2670=83 0x2671=00. Same boot: chg s1=87 s2=00 icl(0x2707?)=0B (G49 had s1=83 s2=19 icl=0A — different boot, not comparable state).
- INFERRED (medium-high): FV register is CHGR+0x58 (garnet QcomChargerDxeLA setter offset, 3.6 V + 10 mV/code): 0x5A = 90 → **4.50 V** = N16 pack max 4.5 V. So FV under Windows ≈4.50 V (safe). 0x2670=0x83 is NOT FV (SMB5-map assumption wrong). 0x2659=0x64 (→4.60 V if same scale: possible FV max/limit) UNKNOWN. Consistent with Android read 4.237 V @90 % CC.
- UNKNOWN: who wrote 0x2658 this boot (UEFI charger DXE vs PMIC default/Android leftover); FCC/ICL encodings.
- Option C (charge limit) candidate: single write CHGR+0x58 (e.g. 0x50 = 4.40 V), verify by read-back; PMIC state persists until PMIC reset / Android ADSP reprogram. NOT APPROVED.
- Baseline pre-G51 (Android, 2026-11-29 13:03:51Z, after G50 Windows; collect/2026-11-29-battery-pre-g51.txt): 4.253 V, 91 %, Charging/Fast 0.791 A, 28.5 C, charge_full 4.968 Ah, cycle_count 382. vs 11:40:38Z read 4.237 V/90 %: ~1 % gain over ~1.4 h of Windows sessions → under Windows net charge ≈ consumption (slow) — INFERRED; FCC/ICL limits unknown.

## G51 charge limit (2026-11-29, user-approved PMIC write) — DISCARDED 2026-11-29 (user): ADSP manages charging
- OBSERVED (G51 bb11e260): `KEP: fv old=5A new=4B rb=4B wrc=0` → SID3 0x2658 4.50 V → **4.35 V**, read-back matches. Same boot (pre-write lines): s7=24 (G50 34), icl=0D (G50 0B) — boot-separated, meaning UNKNOWN.
- PENDING verification: Android read (first action after boot, su) after a long G51 Windows session; expect voltage ≤~4.35 V (baseline 4.253 V/91 %). Android ADSP reprograms FV → limit is per-Windows-boot only.
- Post-G51 short session (Android 13:11:54Z, ~8 min after baseline incl. G51 Windows boot; collect/2026-11-29-battery-post-g51.txt): 4.208 V, 90 %, charge_counter 4.335 Ah (baseline 4.343 Ah → −8 mAh), Charging/Fast 1.603 A (Android ADSP), 29.1 C. INFERRED: short Windows session ≈ net zero/slight drain; voltage far below 4.35 V → limit NOT yet tested (inconclusive by design). Verify later when cell approaches 4.35 V under G51.
- OBSERVED (Android 13:23:38Z, end of G52 Windows session; `collect/2026-11-29-android-adsp-info/info.txt`): 4.208 V, 90 %, Charging/Fast 1.576 A, 28.9 C, charge_counter 4.327 Ah → vs 4.335 Ah at 13:11:54Z = −8 mAh across G52. INFERRED: no net charge under Windows; live ADSP facts now in `ADSP_WINDOWS_RESEARCH.md`.
