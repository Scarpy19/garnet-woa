# Wi-Fi bring-up: historical anchors

Current status and recipe: `WIFI_WCN399X_PLAN.md`. Evidence: `the per-boot image history` (log numbers below). G66–G78 proposals are history, not instructions.

## WLFW order (OBSERVED static, original `qcwlan7180.sys`)

Service `0x45`, registration QMI `0x20` (RVA `0xf7a38`), optional ready status bit 2, MSA info `0xf7c00`, MSA ready `0xf7e30`, capability `0xf6688`, fw-ready indication `0xf6b94`. Ready can come from the status or the indication. UNKNOWN: firmware replay and retry. Diagram: `WIFI_BRINGUP_ORDER.md`. Startup gap: `WIFI_QCWLAN_GAP.md`.

## QRTR and parent

- OBSERVED G67: node 13 cached `0x0f`/128, `0x33`/3, `0x42`/111; no WLFW `0x45` v0–255. Absence from the cache is not absence in the firmware. Log 42–43; `drivers/qcipcrouter7280-garnet/OBSERVER.md`.
- OBSERVED G69: qcsubsys `.4408` GLINK-only enabled child enumeration. G70 boot 2 had PDSR locator `0x40` and running parent/child, still no WLFW. Log 63, 70.
- OBSERVED G71: TFTP and GLINK arrived, PIL_TZ did not; no WPSS node 13. Log 81–82, 86. Static RE: qcpil `276cb170` needs both Tree interfaces (`WIFI_QCWLAN_GAP.md`).
- OBSERVED G73: removing the WLAN interface value `Local` restored the parent. Log 115–122; `WIFI_SMP2P_PROBE.md`. Detection 1 means NOTLOADED, not proven adoption.

## Deferred start and publication

- OBSERVED G72–G73: PING failed with error 87 until cfg and command attributes were corrected. Log 88–91.
- OBSERVED G74–G76: INIT_IMAGE(6), MEM_SETUP(6) and runtime AUTH_AND_RESET(6) succeeded; node 13 appeared, WLFW did not, even after 30 s. Log 95, 99, 103.
- OBSERVED G76: adding qcGLINK SMP2P host 13 / processor 24 / IRQ 2 published WLFW `0x45` about 15 s after START; G73 with the tuple and no `Local` published it at boot. Log 111, 121–122; `WIFI_SMP2P_PROBE.md`.
- Not chosen: deferred START from Windows — worked manually on G78 but its shim failed; UEFI PIL replaced it in G79. Log 133–134, 138, 146.
- **Hazard:** restarting the parent after a late START stopped WPSS (G76, log 112).

## Static RE anchors

- PILDxe `Binaries/garnet/QcomPkg/Drivers/PILDxe/PILDxe.efi`: ProcessPilImage `0x1828`, metadata `0x2ad4`, MEM_SETUP `0x24e4`, AUTH `0x329c`, cleanup `0x3738`. The post callback may UNLOCK: blind AUTH stubbing is unsafe.
- qcpil: publication waits `0x2d40`/`0x2e00`, readiness flags `0xa4`/`0xa8`, PIL_TZ creation `0x3dfc8`; its publication log is unconditional, not proof. TrEE interface query `{D10DD1FE-E9E1-431D-AA2E-EC5AAFEE269B}` at `0x10028`.
- `qcwlan7280.sys` `09dd99c2ec0bac3f544ce8a468c66f92815e4c2d0369c7c3e25a85caa9d87f99`: service `0x45` v1, setup `0x121964`, wait `0x12198c`, lookup `0x1219e8`, connect `0x121a18`.

## Slow shutdown and sleep (closed: symptom gone, user 2026-12-10)

- Symptom: some G79 restarts took 54–74 s between EventLog 6006 and Kernel-General 13; SSH banner timeouts and UI lag.
- Cause: INFERRED Defender (`collect/offtopic/UI_LAG.md`); fine after disabling it. No slow run was traced, so not proven.
- Evidence: forced restart traced at 11.495 s (`collect/2026-12-08-shutdown1/`), longest single phase the volume flush, 4.927 s; normal restart 10.824 s. Wi-Fi quiet and WPSS D3 took 0.47 s each, so Wi-Fi did not cause delay there.
- Modern standby (one test, 15m52s): BT PAN SSH answered first after wake, Wi-Fi stayed associated.
- Traps if it returns: a clock correction during the boot (+463.921 s seen) falsifies event 200 durations; the boot autologger overwrites the previous boot's trace, so rotate the file name first.

## Board data file (closed)

- OBSERVED (G79, `collect/2026-12-08-g79-4406/gap-boot-decoded.txt:162-176`): chip `0x320`, board `0xff`; the DPP read fails, then `bdwlan.bin` (26328 B) is read from the DriverStore folder of the package, result 0/0. `bdwlctl.bin` fails with `0xc0000034`, significance UNKNOWN.
- The packaged file is Android's `adrastea/bd_n16g.bin`, SHA-256 `f7042e30b30b83bba09e8a0be004ec45f99bd3e0998a6e2ec7b612c8a6bc8081`. Android's `adrastea/bdwlan.bin` is a different file (`086f7b47c53e13488fb3161f5f69b026d92c09ed52e4136d103a1e398fdfdc95`).
- Static, `0xf6e00–0xf7038`, `0xf8148`: board `0xff` uses `bdwlan.bin`, chip `0x4320` uses `bdwlanu.bin`.
- RF calibration and regulatory data: see `WIFI_WCN399X_PLAN.md`, Open.
