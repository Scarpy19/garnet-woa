# WCN399x Wi-Fi plan

Route: UEFI FULL_WPSS PIL + 7180 HL miniport (`QCMS\VEN_QCOM&DEV_082B`), WCN3990 fw 3.4.3.0 (`adrastea/wpss.mdt`, HL.3.4.3). OBSERVED/INFERRED/UNKNOWN per `docs/DOCS_PROCESS.md` §2. HW identity: `BT_HW_FACTS.md`. WPSS carve-out 0x85300000/0x1900000 (wpss.mdt LOAD span exact, inside UEFI PIL Reserved 0x84B00000–0xA1400000); cfg `[FULL_WPSS] ImagePath=\image\adrastea\wpss`; WPSS wdog GSIV 619 masked in UEFI. Current base G74 `b3d6b609…` (PREPARE PASSED: own INIT/MEM, PAS 0, no AUTH); next G75 AUTH; state: `docs/STATUS.md`.

## Results

Per-boot detail: `the per-boot image history`.

| Boot / artifact | Result | Evidence |
|---|---|---|
| G66 `9819ac32…` FULL_WPSS PIL only | `KEP: adsp=0 wpss=0`; desktop, BT/battery/touch OK, no WHEA/BugCheck | recipe log G66; `collect/2026-11-30-wpss-pil-feasibility.md` |
| qcipcc `--client24` (`8f0967b1…`) | ACCEPTED, 2/2 boots: battery live, no WHEA/interrupt growth | `collect/2026-12-07-qcipcc-client24.md` |
| qcGLINK 7280 (G7, ImagePath swap via `tools/win/install_qcglink7280_boot.ps1`) | WPSS edge `Link up.`, `SSR channel open succeed.`, Cmd Rx; WPSS opens `IPCRTR`, `LOOPBACK_CTL_WPSS`, `glink_ssr` | `drivers/qcglink7280-garnet/README.md` |
| G7 crash ×2 | BSOD `0x1AA` EXCEPTION_ON_INVALID_STACK: qcrpen → ExNotifyCallback → `PopNotifyCallbacksPreSleep` on sleep/restart; G8 `6a52408f…` restored | `ANALYSIS.md` in both dump dirs, paths in recipe log |
| Mutex-scope patch `tools/pc/patch_qcglink7280.py` | signed `42d59dc4…`; 1 forced restart + 19.5-min standby clean, no `0x1AA` (stock G7 crashed twice) ⇒ lead supported; kept as qcGLINK ImagePath | `drivers/qcglink7280-garnet/MUTEX_PATCH.md`, recipe log |
| G67 `31fa5632…` + router oem25 | boot clean 2026-12-08: `ACPI\QCOM0A0D` OK, QCIPC_ROUTER Running; QRTR to WPSS works (node 13: `0x0f`/128, `0x33`/3, `0x42`/111); WLFW `0x45` absent | recipe log G67; `WIFI_QRTR_SERVICES.md`; `drivers/qcipcrouter7280-garnet/README.md` |
| G68–G72 parent chain | qcsubsys parent Code31 `0xc0000225` loop → G69 child `0A28` + qcwlan up (WLFW absent) → G70 PDSR/locator `0x40` → G71 PILC/TFTP/_DEP, UEFI WPSS PIL off: WPSS not loaded | `WIFI_WPSS_PARENT.md`, `WIFI_WPSS_PROVIDERS.md`; recipe log |
| G72 `9634fed7…` runtime defer hook | `-Status` EMPTY OK; `-Ping` Win32 error87 (attrs6; cfg accidentally remained G71) | `WIFI_WPSS_DEFERRED_START.md`; recipe log |
| G73 `56262a50…` | **PASSED**: no retail line, WPSS up (node 13 + locator `0x40`); Status EMPTY → Ping PONG 1 → PONG 2 (attrs7 accepted, RAM-only), no BSOD | recipe log G73 |
| G74 `b3d6b609…` | **PASSED (PREPARE)**: Status PREPARED v2, prep=0 init=0/PAS 0 mem=0/PAS 0 meta=0xFE1A4000; own UEFI INIT_IMAGE+MEM_SETUP+segments, no AUTH; no node 13 (expected), locator 0x40 up; no BSOD | recipe log G74 |
| `tools/win/qrtr_lookup.ps1` | QRTR service lookup ready (`-Service 0x45 -Version 1`, `-Scan`) | tool header |

## Contracts still needed

- WLFW: QMI service `0x45` v1, instance ANY (qcwlan7180 finds it; no fixed MPSS node).
- AMSSStats: fixed control device `\Device\AMSSStats` (qcsubsys7180), IOCTL `0x81290800`, interface `{B2B9B65E-6EB9-4831-9454-C902142280B9}`; MSA init fails without it.
- Parent chain: `ACPI\QCOM081E` (AMSS) creates `QCOM082B`; WLAN PD `msm/modem/wlan_pd`; TFTP/RFS may be needed.
- Resources: 1st translated memory = CE `0x22800000/0x800000` (SID `0x4c0`), 3rd raw memory = MSA `0x82a00000/0x300000`, 12 IRQs in order; unknown types → `brk`.
- IPCC: WPSS remote PID 13; client 24/sig0 = GLINK, 24/sig2 = SMP2P; SMEM items 478–480.
- Android (`collect/2026-12-07-wifi-android/`, script `tools/android/wifi_wpss_readonly.sh`): host sends `regdb_xiaomi.bin` then `bd_n16g.bin` over WLFW; MAC from QMI DMS modem service (no modem on Windows → miniport config); `WLAN FW is ready: 0x200487`. DT: iommu-dma pool `0xa0000000/0x10000000`, msa-fixed-region phandle `0x493`. Regulator/phandle map UNKNOWN: live phandles `0x2a6/0x2b7/0x2a9/0x2be/0x2bf` differ from repo garnet.dts (dts maps `0x2be`→l11 as ch0) → resolve before any UEFI rail vote.

## Blockers and next steps

Blockers: plan A (Windows parent chain) at PIL_TZ/QcTrEE dependency gate: qcsubsys waits TFTP+PIL_TZ+GLINK interfaces; PIL_TZ provider absent and TrEE safety UNKNOWN (`WIFI_WPSS_PARENT.md`). Route G (stock stack with QcTrEE) DISCARDED permanently by user 2026-12-08, not even as fallback: static audit NO-GO (B-interface publisher unknown; RPMB/provisioning/secure-write paths; Android safety not certifiable) → plan A blocked (`WIFI_QCTREE_AUDIT_SAFETY.md`, `WIFI_QCTREE_AUDIT_REQS.md`). WLFW publication/parent lifecycle open. Deferred-start route (`WIFI_WPSS_DEFERRED_START.md`) in progress: G73 runtime plumbing and G74 PREPARE PASSED.

Ordered: 1) G75 = one explicit AUTH after readiness; trace PAS/late node13/locator/WLFW45/watchdog. 2) Miniport. 3) CE/DMA/SMMU ABI. One variable per boot; no retry; three no-progress boots → static. Plan A parent work resumes only if deferred route fails.

## Detail

Full pre-rewrite plan: `docs/archive/informes/WIFI_WCN399X_PLAN.full-20261207.md`. Gate RE reports: `collect/2026-12-07-wifi-gate2-re.md`, `collect/2026-12-07-qcipcc-client24.md`, `drivers/qcglink7280-garnet/README.md` + `MUTEX_PATCH.md`, `drivers/qcipcrouter7280-garnet/README.md` + `OBSERVER.md`, `collect/2026-12-07-wifi-android/`, `WIFI_QRTR_SERVICES.md`.
Topic owners: `WIFI_WPSS_PARENT.md` (parent chain, plan A; G68–G70 history archived in `docs/archive/informes/WIFI_WPSS_PARENT_G68-G70.md`), `WIFI_WPSS_PROVIDERS.md` (TFTP/PIL_TZ), `WIFI_ANDROID_SEQUENCE.md` (Android WPSS→WLFW order), `WIFI_WPSS_DEFERRED_START.md` (deferred start, plan D).

## G73 first miniport init, qcwlan7280 (2026-12-08, `collect/2026-12-08-g73-wlfw/`)
- OBSERVED: WLFW cap OK (chip 0x320, family 0x4001, fw HL.3.4.3); `wlfw_device_info_send_msg: QMI request failed 1 94` (94 = NOT_SUPPORTED) → NIC init 0xC0000001.
- INFERRED: wrong miniport. 7280 expects QCA6750 (device_info returns BAR; only TARGET_TYPE_QCA6750/IPCI path logged); this WCN3990-class fw uses a fixed CE base (DT membase 0x22800000/0x800000). No `_CRS`/registry value fixes the QMI rejection. Return to the planned qcwlan7180.
- 7180 static (resolved): AMSSStats open is mandatory; its IOCTL 0x81290800 returns a buffer VA and NULL is tolerated → shim `drivers/garnet-amssstats`. `_CRS` mem1 is not read by either resource scanner (0x17210040 kept as positional filler; no DT counterpart; INFERRED). `Local` interface value removed from the INF. BDF: `bd_n16g.bin` (what Android loads) staged as bdwlan[u].bin/.bff (name choice for board_id 0xff INFERRED); regdb not referenced by the driver.
- UNKNOWN/risks: DMA through apps SMMU SID 0x4c0 with no Windows SMMU driver; MSA access permission; CE ABI.
- Image G77 + `tools/win/install_qcwlan7180.ps1` (-Prepare / install / -Rollback).
