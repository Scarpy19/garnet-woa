# WCN399x Wi-Fi plan — static reassessment, 2026-12-07

Scope: no device access, image build, installation or binary execution. Public downloads are untrusted.
OBSERVED = inspected artifact/log; INFERRED = deduction; UNKNOWN = unverified behavior.
This plan supersedes the donor ranking/WCN6750 assumptions in `docs/archive/informes/WIFI_BT.md`, not its boot evidence.
Hardware identity owner: `BT_HW_FACTS.md`; resources: `collect/2026-11-30-wifibt-dts-facts.md`.

## Evidence and verdict

- OBSERVED: Android BT reports Cherokee product `0x0a`, ROM `0x0302`, loads `crbtfw32.tlv`; exact shared WLAN silicon remains UNKNOWN.
- OBSERVED: WLAN runs `adrastea/wpss.mdt`, HL.3.4.3, through icnss2 + WPSS, not garnet's unused qca6750/MSL files (`docs/archive/informes/WIFI_BT.md:28-29,52`).
- INFERRED: prioritize **7180 HL miniport**, then 850 HL; 8180 HL is a comparison/fallback. 7280 is a **WPSS infrastructure donor**, not the preferred HL datapath donor.
- UNKNOWN: no candidate is established compatible with garnet; Cherokee BT alone does not prove a WLAN CE/HTT ABI or precise WCN3990/3991/3998 part.
- INFERRED: battery-style separation remains sensible: UEFI authenticates/starts stock firmware; Windows Qualcomm drivers own host transport/data path. PIL success alone cannot establish Wi-Fi.

## Reproducible package evidence

New sparse set: `downloads/wifi_wcn399x_20261207/` (22 CABs); `SOURCES_SHA256.txt` pins URLs and hashes.
Repository: WOA-Project/Qualcomm-Reference-Drivers @ `ad6e472836d40d6ba81855e57bbd3c7c0522735f`.
Only CAB extraction, text/PE string inspection; no downloaded program executed; Python used `-I`.
GitHub recursive tree was truncated; candidates were found, but absence of a package is not proof of repository-wide absence.
Below, D = that directory; each package directory is `<platform>_<version>_<package>.extract/`.
INF citations mean its decoded `.inf.txt`; `FIRMWARE_VERSIONS.txt` records firmware strings and file offsets.

### 7180_CLS / 200.0.32.0 — preferred HL candidate

- OBSERVED: `qcwlan7180.inf:30-38` binds **`QCMS\VEN_QCOM&DEV_082B`**, with CLS/IDP/CQDS/CQSS and APQ variants; not PCIe or direct ACPI.
- OBSERVED: `qcsubsys7180.inf:54-62,133-165` owns parent **`ACPI\QCOM081E`** (AMSS/MPSS), creates `QCOM082B`, waits for D0; `:325` WLAN PD is **`msm/modem/wlan_pd`**.
- OBSERVED: WLAN package copies `WLANMDSP.MBN`, advertises its DriverStore path through an interface (`qcwlan7180.inf:89-99,158-160`); firmware is **`WLAN.HL.3.2.2.c10-00775.4-QCAHLSWMTPLZ-2`**.
- OBSERVED: parent maps WLAN remote path to **`\rfs\msm\mpss\readonly\firmware\image\wlanmdsp.mbn`** (`qcsubsys7180.inf:283-284`); extension supplies modem `qcmpss7180{,_nm}.mbn`.
- OBSERVED: `qcipcrouter7180.inf:41,115-173` binds **`ACPI\QCOM080E`**, configures SMEM `IPCRTR` edges mpss/lpass/dsps/cdsp, **no wpss**.
- OBSERVED: `qcwlan7180_strings_focus.txt` contains WLFW QMI/MSA-ready/calibration and IPCR-interface waits. These support HL/QMI architecture, not accepted QMI versions or remote node selection.
- OBSERVED: APQ/NMODEM install sets **`QMINASClient=0`, `DWSServerEnable=0`, `ForceNmModem=1`** (`qcwlan7180.inf:[modemconcern.reg]`).
- INFERRED: modem NAS dependence is configurable; APQ still hosts WLAN in modem firmware/PD, **not proof of WPSS support**.

### Lenovo/YogaC630 / 200.0.19.0 — 850 HL fallback

- OBSERVED: `qcwlan850.inf:27` binds **`QCMS\VEN_QCOM&DEV_02E5`**; `qcsubsys850.inf:[QCOM.NTARM64], [AMSS_Children_*]` attaches AMSS **`ACPI\VEN_QCOM&DEV_023E&SUBSYS_LNEP5801`**, creates `QCOM02E5`.
- OBSERVED: `qcsubsys850.inf:[WlanFWFiles], [HashMapping_WLAN]` supplies **`WLANMDSP.MBN`**, maps it to MPSS's `\rfs\msm\mpss\readonly\firmware\image\wlanmdsp.mbn`.
- OBSERVED: firmware is **`WLAN.HL.2.1-01288-QCAHLSWMTPLZ-1`**; `qcwlan850.inf:[fwImagePath.reg]` sets `fwImagePath=%13%`.
- OBSERVED: router binds **`ACPI\QCOM021C`**, four SMEM/IPCRTR edges mpss/lpass/dsps/cdsp; `qcwlan850_strings_focus.txt` contains WLFW QMI/MSA lifecycle.
- OBSERVED: `qcwlan_extdrv850.inf:66-69` disables NAS/DWS and sets `ForceNmModem=1`. Older HL branch increases ABI uncertainty versus 7180.

### 8180_CLS / 200.0.117.0 — HL comparison, not its PCIe package

- OBSERVED: **`qcwlan8180`** binds **`QCMS\VEN_QCOM&DEV_042B`**; parent **`ACPI\QCOM041E`**, WLAN PD `msm/modem/wlan_pd`, MPSS WLAN remote path (`qcsubsys8180.inf:69,213,231,478,523`).
- OBSERVED: package supplies **`WLANMDSP.MBN`**, **`WLAN.HL.3.2.0.c8-00441-QCAHLSWSC8180XMTPLZ-1`**; router **`ACPI\QCOM040E`**, same four SMEM/IPCRTR edges, no wpss.
- OBSERVED: separate **`qcwlan6800sc8180`** binds PCI **`17CB:1101`** and names `TARGET_TYPE_QCA6390`; exclude it from SNOC candidates.
- UNKNOWN: WCN3998 designation is a platform association, not numeric WLAN-chip proof extracted here; do not infer cross-chip compatibility from “HL”.

### 7280_WINDOWS_CLS / 200.0.15.0 — WPSS transport/lifecycle donor

- OBSERVED: existing `downloads/wifibt_infs_20261130/WIFI_ANALYSIS.md:8-35,40-73,91-96`:
  parent **`ACPI\QCOM0AE2`** creates **`WPSS\VEN_QCOM&DEV_0A28`**; PIL **`QCOM06E0`**, PDSR **`QCOM06DF`**, router **`QCOM0A0D`** includes wpss.
- OBSERVED: ships **`wpss.mbn`**, MSL.1.0.1, miniport names `TARGET_TYPE_QCA6750`; this does not establish support for adrastea HL.3.4.3.
- OBSERVED: `UefiLoadedSubsysDetectionStatus=1` skips the UEFI-loaded check; value 0 requests checking, **not demonstrated non-destructive attach**.
- INFERRED: reuse its WPSS *contract after verification*, never donor firmware, reservation base, CE map or power tables.

## Can an MPSS HL miniport use WPSS HL firmware?

- INFERRED: **possible in principle, not demonstrated with INF/ACPI only**. QRTR routes services by node/port; “MPSS” need not define WLFW's wire ABI.
- UNKNOWN: Windows miniport may constrain WLFW service instance/node, parent-bus interfaces, modem PD/service-registry names, restart GUIDs, MSA/CE resource ordering or target IDs in code.
- OBSERVED: registry-configurable `RemoteSS` in router and NAS-disable switches reduce two obstacles; neither proves miniport endpoint selection is configurable.
- Required static proof before loading miniport: follow QMI lookup/connect to distinguish service-only discovery from fixed MPSS node/instance; compare WLFW TLVs and HTT/WMI/CE ABI against garnet HL.3.4.3; trace `NdisMGetDeviceProperty`/parent-interface/resource handling.
- INF/registry/ACPI-only target: attach to **real WPSS**, enumerate the HL miniport's required child contract, route `IPCRTR` over wpss, remove modem-only NAS/DWS/PD dependencies, provide garnet MSA/CE/IRQ/DMA resources and correct BDF paths.
- Do not merely rename the WPSS edge to mpss: PID/SMEM, IPCC, SMP2P and restart ownership remain physically WPSS; do not start donor MPSS firmware.
- If remote endpoint/PD/target or parent ABI is fixed in `.sys`, stop this route pending another Qualcomm package; no speculative binary patch.
- UNKNOWN: exact candidate QMI service IDs/version/instance were not recovered from strings. Expected Linux WLFW service **0x45** is a lookup hypothesis, not measured garnet/Windows evidence.

## Companion contracts and blockers

- INFERRED required chain: existing SMEM/SCM/RPMh/miniPEP + **qcipcc → qcglink → qcipcrouter → WLFW miniport**, with SMP2P readiness/fatal/stop handling and compatible SMMU/DMA.
- OBSERVED: older `qcglink{7180,8180,850}.inf:[GLINK_Reg]` contains legacy APCS doorbell/SMP2P MMIO, **not garnet IPCC**. Do not install those configurations unchanged.
- INFERRED: retain proven battery-era IPCC/GLINK infrastructure, extend its WPSS edge only after decoding host 13/client 24 support; mixed-version interface GUID/IOCTL compatibility must be proven.
- `qcsubsys`/`qcpil` + subsystem extension supply enumeration/lifecycle; PDSR/service registry and TFTP/RFS may be needed if miniport waits for PD or firmware file services. **UEFI PIL replaces loading, not these contracts**.
- A standalone `qcsmp2p` CAB is not established; identify actual owner of SMP2P in chosen stack rather than inventing a dependency name.
- OBSERVED garnet resources: WPSS remote PID **13**, IPCC **24/sig0** GLINK, **24/sig2** SMP2P; CE MMIO **0x22800000/0x800000**, SID **0x4c0**, **12 CE IRQs**, MSA **0x82a00000/0x300000** (resource owner doc).
- UNKNOWN: attach-without-reset/free; firmware-ready timeout; Windows reservation of MSA as well as WPSS RAM; SMMU security/access, CE register compatibility, BDF/calibration/regulatory/MAC delivery. These dominate after PIL.

## Minimal ordered gates and first image

1. **Static safety gate:** verify FULL_WPSS split-ELF/PAS-6 path against signed stock `adrastea` segments, all segment bounds, carve-out **0x85300000/0x1900000**, final Windows memory reservations, WPSS watchdog/interrupt exposure and cx/mx power requirements. Owner: `collect/2026-11-30-wpss-pil-feasibility.md`.
2. **Static Windows gate (parallel, not a prerequisite for PIL-only acceptance test):** RE 7180 WLFW discovery/parent interfaces and MSA/CE resource parsing; verify newer GLINK/IPCC host-13 support; inventory subsystem/PDSR/TFTP contracts. No miniport activation until proven.
3. **Future Android read-only gate, user timing:** read existing remoteproc firmware/state, kernel logs, already-exposed QRTR service listings and icnss debugfs/sysfs; obtain WLFW numeric service/version/instance/node/port, chip/family/soc/board IDs and firmware capabilities. Do not enable tracing or mutate debugfs.
4. Confirm loaded **`bd_n16g.bin`**, **`regdb_xiaomi.bin`**, firmware full version/build, board ID/version; inspect existing Android logs/file hashes and BDF search order, calibration source and MAC provenance. Firmware presence alone is insufficient; do not read qfprom nvmem or publish calibration/private identifiers.
5. **First image = one feature, FULL_WPSS PIL only** — **DONE: G66 booted 2026-12-07, `wpss=0`, Windows stable** (recipe log): retain current known-good baseline; add FULL_WPSS to `[RETAIL]`, correct `ImagePath=\image\adrastea\wpss`, call `ProcessPilImage(L"FULL_WPSS")` once after ADSP in proven one-shot path. No `[AUTO]`, ACPI/Windows/rail/interrupt experiment bundled.
6. Emit separate start/return EFI status and continue; no new 3-s pauses. Deliver image SHA-256, exact `fastboot boot` command and short screen-prefix checklist when actually built. Acceptance = PIL/TZ return + Windows stability; **not firmware-ready or WLAN**.
7. Analyze that boot before any next image. Later changes separately: WPSS transport/readiness → disabled child/resource enumeration → safe attach → WLFW/MSA/BDF → CE/NDIS → scan → association → traffic/power. Driver start is never proof of radio function.

Risks: unhandled WPSS watchdog/fatal IRQ, missing host handshake, shared-rail disturbance to working BT/battery, bad DMA/MSA mapping, unauthorized subsystem reset/reload, thermal/battery drain. After three non-progress boots, return to static analysis.
No Android partition/NV writes, flashing, offline Windows servicing, protected MMIO probing, or device work in this study. UFS only existing stock-like loader behavior; RAM-loaded firmware and emulated variables retained.

## Gate 2 static RE result (2026-12-07, detail `collect/2026-12-07-wifi-gate2-re.md`)
- OBSERVED (artifacts): qcwlan7180 finds WLFW by QMI service **0x45 v1, instance ANY** (no fixed MPSS node). Needs fixed control device **`\Device\AMSSStats`** (qcsubsys7180; IOCTL 0x81290800, interface `{B2B9B65E-6EB9-4831-9454-C902142280B9}`) — MSA init fails without it. Resources: 1st translated memory = CE, 3rd raw memory = MSA, ≥12 IRQs in order; unknown types → `brk`.
- OBSERVED: installed qcglink8280 has no WPSS transport (fixed 4-entry table); qcglink7280 has wpss/PID13/IPCC client 24 (SMEM items 478–480). Patched qcipcc8280 caps client IDs at 0x17 (≤22) → **rejects client 24**; qcipcc8380 allows 0x19 but maps donor PA 0x400000 (unsafe). Router (qcipcrouter7280) WPSS edge is registry-only (`RemoteSS="wpss"`, PortName IPCRTR).
- VERDICT: NO-GO for registry/ACPI-only readiness test. Blockers: (1) IPCC client-24 limit, (2) GLINK WPSS edge, (3) AMSSStats/parent lifecycle (PD `msm/modem/wlan_pd`, TFTP), (4) CE/DMA/SMMU ABI unknown.
- Conditional order once IPCC resolved: IPCC only → GLINK 7280 bound to existing QCOM0684 (keep garnet params) → SMP2P `\1={Host=13,Processor=24,irq=2}` → router QCOM0A0D WPSS-only. One variable each.

## Gate 3/4 Android read-only facts (2026-12-07, `collect/2026-12-07-wifi-android/`, script `tools/android/wifi_wpss_readonly.sh`)
- OBSERVED: `vendor.wlan.firmware.version` = **`FW:3.4.3.0.32767.0 HW:WCN3990`**; host driver 2.0.9.24L; remoteproc3 `8a00000.remoteproc-wpss` running `adrastea/wpss.mdt`.
- OBSERVED boot order (dmesg): wpss up 9.93 s → `qcom_smd_qrtr` (GLINK/SMD QRTR) → icnss2 `QMI Server Connected` (WLFW) → **host sends** `adrastea/regdb_xiaomi.bin` then **`adrastea/bd_n16g.bin`** (bdf-download-support) → cal report → **QMI DMS service (modem) supplies MAC <GARNET_WLAN_MAC>** → `WLAN FW is ready: 0x200487` at 15.4 s → `wlan/qca_cld/adrastea/WCNSS_qcom_cfg.ini`.
- INFERRED: WLFW ready needs host BDF/regdb download and a MAC source; on Windows (no MPSS/DMS) MAC must come from miniport config. HW string WCN3990 matches 7180 HL miniport family.
- OBSERVED icnss DT: reg 0x22800000/0x800000, iommus SID 0x4c0, iommu-dma pool 0xa0000000/0x10000000, msa-fixed-region phandle 0x493, smem-state `wlan-smp2p-out`, flags `wpss-support-enable`, `bdf-download-support`; supplies vdd-cx-mx/1.8-xo/1.3-rfa/3.3-ch0/3.3-ch1 (live phandles 0x2a6/0x2b7/0x2a9/0x2be/0x2bf; ch0/ch1 config 3.0–3.31 V). Live regulators (Wi-Fi on): pm6150l_l11 3.0 V enabled, consumer `icnss-vdd-3.3-ch1`; pm6150l_l4 3.0 V enabled; pm6450_l12/l15 disabled (1.08 V). UNKNOWN: live phandle→regulator map differs from repo garnet.dts (dts maps 0x2be→l11 as ch0); resolve before any UEFI rail vote.
- BDF hashes: bd_n16g `f7042e30…`, regdb_xiaomi `74e92fec…` (full list in collect file). Private: do not publish.

## Gate results on device (2026-12-07; per-boot detail in recipe log)
- qcipcc client24 patch (`drivers/qcipcc-patch` `--client24`): 2 boots OK, battery live.
- qcGLINK 7280 (`drivers/qcglink7280-garnet`, ImagePath swap, rescue task + boot autologger via `tools/win/install_qcglink7280_boot.ps1`): boot OK, battery OK; carved WPP strings show **WPSS edge "Link up." + "SSR channel open succeed." + Cmd Rx; WPSS opens `IPCRTR`, `LOOPBACK_CTL_WPSS`, `glink_ssr`**. WPSS firmware alive and GLINK-negotiated (OBSERVED, trace strings; WPP args undecoded).
- Next: IPC router (qcipcrouter7280, `RemoteSS="wpss"`, PortName IPCRTR) → QRTR service listing (expect WLFW 0x45).
