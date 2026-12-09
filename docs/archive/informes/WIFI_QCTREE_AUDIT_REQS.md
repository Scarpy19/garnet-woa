# Stock QcTrEE → WCN3990: requirements audit

Static, 2026-12-08. **NO-GO**: not an installation recipe. Safety audit is separate. Donor 7180/7280 binaries, settings and ACPI are not proven compatible with Garnet secure firmware or each other. G71 proved only two of three parent interfaces; a successful driver start is not functional Wi-Fi. Evidence owner: `WIFI_WPSS_PARENT.md` G70 onward; `WIFI_WPSS_PROVIDERS.md`; `WIFI_WCN399X_PLAN.md`; `WIFI_WPSS_DEFERRED_START.md`.

## Chain and package contract

OBSERVED unless marked. Paths under `downloads/`; INF names below refer to extracted packages. INF match is not proof of runtime dependency; arrows denote required or candidate runtime relationships, not Windows service dependencies.

1. **Secure entry, QcTrEE-specific**: `pil_secure_audit_20261208/QcTrEE/` has SYS/INF/CAT, binds `ACPI\QCOM04DE`; INF service `Dependencies=WindowsTrustedRT,WindowsTrustedRTProxy,fastfat`; pass-through `{AE865C08-4A07-404D-BE51-D9A0465E23E5}` enabled with RPMB OS dependency. Windows component presence/version on target UNKNOWN. OEM/Qcom 7280 extension INFs require `_SUB` matching `IDP07280`, `CRD07280` or `IDPS7280`; they enable additional app services, not proven necessary for PIL. Do not copy donor SUB merely to force binding. Master-interface arrival `{B726CD96-88C9-4562-AF45-45DD2B96E32E}` publisher UNKNOWN. Determine both publishers, Windows Trusted Runtime service registration and SMCCC/secure-app compatibility first.
2. **SCM and listener, QcTrEE-specific candidates**: `qcscm/` SYS/INF/CAT + `SCMF.bin`, `ACPI\QCOM04DD`; consumes AE interface. `qcsecapp/` SYS/INF/CAT binds `ACPI\QCOM0AE3`. Whether either publishes B726, is required for PIL or needs additional listener/app is UNKNOWN; trace actual interface registration and requests, not strings. `QCListenSM7280` is an audio sound-model extension, **not evidence of secure listener**. No separate secure-listener package identified in this audit.
3. **PIL**: `wifi_wcn399x_20261207/7180_CLS_200.0.32.0_qcpil.extract/` has `qcpil.inf` → `QCOM04DF`, service `qcPILC`; `qcpilEXT7180` matches 7180 `_SUB` only. Configure WPSS PAS6, `0x85300000+0x1900000`, alignment `0x100000`; exact registry/source in G71 staging. G71 `qcpil` Code 0 did **not** publish PIL_TZ `{E2EB84C1-4068-4994-A48F-F3AC0D38DC29}`: both AE and B726 arrival callbacks required. UNKNOWN whether stock donor TZ permits Garnet WPSS load.
4. **TFTP, parent, PDSR**: `pdsr_20261208/QcTftpKmdf.extract/` → `QCOM06DC`; G71 TFTP arrived. `wpss_parent_20261208/qcsubsys7280.inf` → `QCOM0AE2` WPSS; QSM `QCOM0A1E` is a distinct 7280 node. 7280 WPSS extension requires 7280 `_SUB`, supplies `RWPS.bin`; WLAN WPSS extension supplies `wpssr.jsn` and QDB mappings. `pdsr_20261208/qcpdsr.extract/` → `QCOM06DF`; donor `wpssr.jsn` declares root PD/locator instance 111. GLINK, TFTP, PIL_TZ are G71 configured interface waits, not guaranteed prerequisites of every configuration. Parent adoption, valid PD GUID and notifier are unproven. `qcsubsys7180` instead binds AMSS `QCOM081E` and supplies `\\Device\\AMSSStats`; 7180 MPSS extension matches 7180 `_SUB` and includes donor MPSS/WLAN paths. Both generations use service name `qcsubsys`: coexistence, service binary selection and correct AMSSStats/child ownership require design, **not** two independent installations assumed to coexist.
5. **WLAN**: `wifi_wcn399x_20261207/7180_CLS_200.0.32.0_qcwlan7180.extract/` matches parent-enumerated `QCMS\\VEN_QCOM&DEV_082B` plus 7180 SUB; INF uses `VWiFiBus.CopyFiles`, WLAN/board data and `qcwlan` service. Existing custom INF/parent adaptation required; donor modem/PD assumptions are not WCN3990 proof. Existing 7280 qcipcc/GLINK/IPCR/RPEN stack supplies transport; G67 QRTR node 13 worked, not WLFW.

## ACPI / firmware / UEFI

OBSERVED donor-only: TREE `QCOM04DE` has GPIO104 and dynamic `TCMA=0x808B2000`, `TCML=0x2000`; SCM0 `QCOM04DD` depends on PEP; TLOG `QCOM0AE3`. These addresses/GPIO and PEP dependency are **not Garnet resources**. UNKNOWN Garnet secure shared-memory bounds, alignment, cacheability, interrupt/GPIO need, `_CRS` ordering, `_DSM`, `_DEP`, security ownership; obtain from trustworthy Garnet firmware/device tree and trace driver resource parsing before any node. Do not invent a GPIO, reserve donor memory or publish overlapping SMEM.

Existing G71 proposal: PILC `QCOM04DF` no donor `_CRS`; TFTP `QCOM06DC` no donor `_CRS`, donor `_DEP` IPC0 adapted to Garnet IPCR; WPSS `_DEP` GLNK/IPCR/PILC/TFTP/PDSR; PDSR `QCOM06DF` `_DEP` GLNK/IPCR (donor also PEP0/IPC0). QSM donor `QCOM0A1E` no `_CRS`/`_DSM`, `_DEP` GLNK, IPC0, PILC, RPEN; Garnet mapping/necessity unproven. ACPI must match actually published interfaces without dependency cycles; mixed 7180/7280 and `_SUB` tailoring requires INF review, not blind cloning. AMSS parent/child memory and IRQ resource order: `WIFI_WCN399X_PLAN.md` contracts.

OBSERVED private `collect/2026-12-08-g71-wpss/manifest.json`: Garnet `wpss.mdt`, `.b00`–`.b08`, `.b10`, assembled signed-layout `wpss.mbn`; 12 Windows files verified by G71. Android sends `regdb_xiaomi.bin` and `bd_n16g.bin`; source/Windows filename and RFS mappings must be verified, not assume donor `wlanmdsp.mbn` works. UNKNOWN full WCN3990 host-served RFS request set, matching Windows board-data format, secure app version/signature compatibility. In `pil_secure_audit_20261208/QcTreeExtQcom7280/`, `pr_3_wp.mbn`, `hdcp2p2.mbn`, `hdcp1.mbn`, `hdcpsrm.mbn` are present; OEM INF references `fingerpr.mbn` and `dxhdcp2.mbn` absent from that package. Qcom INF also names disabled test apps absent from that package. These apps are not established Wi-Fi requirements. `qcfirmware7280_UFS` is a donor firmware-update capsule, **not** a required Wi-Fi payload; never install/flash it.

INFERRED: stock Windows PIL needs a single owner of WPSS: disable UEFI WPSS full PIL for cold load, preserve working UEFI ADSP PIL and all its memory/GLINK/SMEM, BT and battery. G66 early WPSS PIL gives node 13 but no WLFW; G70 parent did not adopt it. UEFI/Windows double load, reset, competing SMEM initialization and interrupt 619 ownership are unresolved. Keep emulated NV, never add persistent variable backend. `RWPS.bin`/`SCMF.bin` are donor PEP resource binaries: validate miniPEP ABI and each clock/rail vote; full donor PEP may conflict with current miniPEP. Android regulator phandles unresolved. `qcsmmu7280`/`QCOM0A09` + `SMMC.bin` could seize apps-SMMU; Windows IOSMMU support, IORT/SID and CE DMA mappings need proof before any owner change. `enableSMMU=0` is not proof DMA is safe.

Modified SYS/INF require local test signing and matching catalog; unmodified vendor-signed package catalog validity and platform compatibility must be verified. Test signing already on; never redistribute proprietary patched binaries. INF-only changes invalidate catalog. Preserve rollback and do not replace shared drivers without checking ADSP/BT.

## Gates and indicative effort

Estimates INFERRED, one engineer; boots are sequential experimental boots, **not guaranteed**, and depend on safety approval. No credible finite end-to-end guarantee; estimates exclude waiting and unknown hardware/security incompatibilities.

| Gate | Scope | Person-days / boots | Go / no-go |
|---|---|---:|---|
| Secure audit | QcTrEE-specific | 2–5 / 0 | Prove AE + B726 publisher, TZ and listener contracts; independent write-safety audit must pass. Otherwise stop. |
| ACPI/UEFI + coexistence | QcTrEE-specific | 3–7 / 1–3 | Prove Garnet resources, no overlapping ownership, ADSP preserved and safe WPSS cold-start policy. Otherwise stop. |
| Secure providers → PIL_TZ | QcTrEE-specific | 2–5 / 1–3 | Both actual arrival events and PIL_TZ publication; no unsafe callbacks. Code 0 alone fails. |
| Parent and cold PIL | Partly route-specific | 3–8 / 2–5 | TFTP/GLINK/PIL_TZ ready, PAS6 authenticated once, node13 and parent lifecycle observed; no blind SSR/retry; stop on ADSP/BT regression. |
| Locator, PD, WLFW | Common | 3–10 / 2–5 | Actual locator query, matching PD monitor/notifier as required, WLFW QMI `0x45` v1 and firmware-ready; node13/locator alone fails. PD GUID and RFS requirements unresolved. |
| AMSSStats/child | Common | 2–7 / 1–3 | Valid AMSSStats IOCTL/interface and correctly resourced `QCOM082B`, no shared-service collision. |
| CE/SMMU, miniport | Common | 5–15 / 3–8 | Translate CE/SID/12 IRQs and safe DMA, deliver valid board/regulatory data, associate + sustained traffic, BT/battery and standby regression pass. |

Total indicative 20–57 person-days, 10–27 boots, conditional on earlier gates; ranges overlap possible and are not a commitment. Three boots without progress → static analysis.

## Route comparison

- **Stock QcTrEE**: broad secure-stack integration and safety gate; preserves stock qcpil loader, but both provider identities/compatibility unresolved.
- **D deferred start**: WPSS-only loader + runtime PAS6 AUTH after providers ready, preserves UEFI ADSP; G73 runtime transport passed, INIT/MEM/AUTH and late discovery remain unproven. See deferred-start owner (4–7 days for that stage, not working Wi-Fi).
- **F own PAS adapter**: retain qcpil loader, replace secure interface with audited PAS6-only allowlist; ABI/provider and safe isolation unproven, estimated days–weeks before common gates. Neither alternative proves WLFW or DMA.
