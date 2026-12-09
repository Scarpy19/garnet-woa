# WPSS parent feasibility (2026-12-08)

Parent-chain facts owner. History: `docs/archive/informes/WIFI_WPSS_PARENT_G71-G77.md` (G71 plan A, PIL_TZ gate, Test E) and `WIFI_WPSS_PARENT_G68-G70.md` (G67 signature/storage, G68–G70 traces).

## Verdict

A (Windows qcsubsys parent chain) NO-GO: blocked at the PIL_TZ/QcTrEE gate; no INF iteration can supply it. B (no-load/no-reset lifecycle) documented only. Working route: `.4408` parent + deferred start (`WIFI_WPSS_DEFERRED_START.md`).

## Final working parent (G78, OBSERVED)

qcsubsys7280 `.4408` (oem33): GLINK-only Interfaces, detection 1, Mappings fix, RWPS retained. Leftover firmware paths make qcsubsys attempt PIL without PIL_TZ and stop WPSS (Code 43): no `Device Parameters\WPSS\ImagePath`, no `Mappings\TFTP\Default` entries, no WLAN device-interface key `Local`. Per-path evidence `WIFI_SMP2P_PROBE.md`; recipe `WIFI_WCN399X_PLAN.md`.

## Donor configuration, not an installation recipe

`downloads/wifibt_infs_20261130/7280_WINDOWS_CLS_200.0.15.0/qcsubsys_ext_wpss7280.extract/qcsubsys_ext_wpss7280.inf`:

- Software key `WPSS\Interfaces`: TFTP `{107A41BF-EB76-4FB8-A567-E7EF56968BBE}`, PIL-TZ `{E2EB84C1-4068-4994-A48F-F3AC0D38DC29}`, GLINK `{F9D15453-8335-434c-AA72-FCD925F135F3}`.
- `WPSS\UefiLoadedSubsysDetectionStatus=1` skips checking per INF; `0` checks. `DynamicallyObtainedImageConfig=1` main FW, `0` none, `2` PD.
- `Desktop\0`: `_HID=QCOM0A28`, `_UID=0`, `DeviceObjectName=QWLN`, `DeviceType=0x12`, `SupriseRemoval=1` (donor spelling), `ChildRemoval=1`, `WaitForD0Entry=1`, `SkipDeviceResetConfig=1`. WLAN INF matches `WPSS\VEN_QCOM&DEV_0A28`. Trigger and resource handoff unverified.
- Companion `qcwlan_ext_wpss7280.inf` maps `wpssr.jsn` to PDSR QCOM06DF and root PD instance 111; TFTP `wpss.qdb` mapping: `WIFI_QRTR_SERVICES.md`. No TFTP provider or WLAN PD-start request established.

## B source hashes

Source: https://raw.githubusercontent.com/WOA-Project/Qualcomm-Reference-Drivers/master/7280_WINDOWS_CLS/200.0.15.0/qcsubsys7280.cab, downloaded to `downloads/wpss_parent_20261208/`.

- CAB SHA-256 `99a809daef2d39b39843c424197ab6e36f8aeb916e641dddc96c05d8fb8010be` (identical to already-present `downloads/adsp_research_20261129/qcsubsys7280.cab`).
- Extracted SYS `a53897d4aa0f95223dd5db253bfe054629144e20c81386ec545672b9fd6305e8`; INF `99896b4123dadaee1e77e846eeded40dfcc393145ff32c6dfc0c3740042af01d`; CAT `f60c54318ae95b15832e73feeadd5f9ba24089906e18e2e7bc50498beed9ef51`.

## Current state (2026-12-08)

- Safety: qcsubsys SYS can write raw disk partitions; OBSERVED G67 no internal UFS/storage driver, raw USB disk still at risk. WPSS reset/stop/standby lifecycle UNKNOWN; user accepts WPSS stability risk. CAT/Authenticode hashes match; Windows trust unverified.
- Route G (stock stack + QcTrEE) DISCARDED permanently by user; audits `docs/archive/informes/WIFI_QCTREE_AUDIT_SAFETY.md`, `docs/archive/informes/WIFI_QCTREE_AUDIT_REQS.md`.

## RE anchor: PIL_TZ dependency gate (qcpil276cb170)

+0x2d40/+0x2e00 register two arrival waits; callbacks set ctx+0xa4/+0xa8, BOTH required for +0xd048 publication (+0x3fb00/+0x3fe6c). +0x3dfc8 creates/enables PIL_TZ; later "published" log is unconditional, not success proof. TrEE standard-interface query GUID `{D10DD1FE-E9E1-431D-AA2E-EC5AAFEE269B}` at +0x10028, readiness +0x9248. Provider identity per arrival UNKNOWN (TrEE strong candidate, not established by GUID alone). Donor 7280 TREE=QCOM04DE (GPIO + dynamic TCMA/TCML), 7180 TREE=QCOM0876; neither blindly reusable. Boot evidence: archive file.

## TrEE audit (partial)

OBSERVED `downloads/pil_secure_audit_20261208/`: seven 7280 CLS CABs; URLs/hashes `SOURCES.txt`, verified `SHA256SUMS`. Nothing executed/installed; no phone.
- AE865C08 = QcTrEE PassThroughService (`QcTrEE/QcTrEE.inf`), via Windows Trusted Runtime; stock Enabled1, OSDependencies=RPMB27447C21. qcscm CONSUMES it: +0x95ec copies AE into DeviceInterfaceTarget config (+0x3c500/+0x565d0); GUID presence ≠ publication.
- B726CD96 publisher UNKNOWN. Separate qcpil arrival target is proven; WindowsTrustedRT master-interface hypothesis unverified.
- Donor DSDT: TREE QCOM04DE, GPIO104 + TCMA=808B2000/TCML=2000; SCM0 QCOM04DD depends PEP; TLOG/qcsecapp QCOM0AE3. Not Garnet facts.
- Stock QcTrEE enables EFI vars, TPM/MSSEC/WinSecApp, inline crypto, SSG, FSListener1; base apps LoadApp0, OEM/Qcom extensions enable LoadApp1 (fingerpr/HDCP/PlayReady). Binary has RPMB read/write and master-RPMB dependency. qcscm includes provisioning/SSD calls, not PAS-only.
- SAFETY UNKNOWN: absent Windows UFS blocks no proven complete path; neither secure-world persistence nor listener/USB routing is established fail-closed. FSListener0 gates only FS listener ID0xA (0x1b454–47c), NOT RPMB power dependency (0x5d5c0→0x2af58), post-open listener0x2000 or UFS write dispatch0x19740. Missing listener-ready returns0xC0000464, one callback condition only. Enabled0/LoadApp0 are unvalidated controls; no PAS-only mode.
- Alternative: PAS6-only adapter retaining qcpil ELF loader is plausible (AE query12 B, TR request48 B; D10DD1FE standard interface48 B/v2). Direct PIL_TZ replacement adds proprietary IOCTL/ELF/lifecycle work (13 dispatch codes; init9c41245c GUID+PAS20 B): days–weeks with safety validation, not GUID stubs. Recommend no stock-stack install; prefer audited PAS allowlist.
- [ ] Prove B publisher.
- [ ] Validate PAS-only callback/SMCCC ABI; deny non-PAS, non-WPSS and out-of-range memory.
