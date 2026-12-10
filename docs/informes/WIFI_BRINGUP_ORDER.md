# Wi-Fi bring-up ordering — G79

Static only. RVAs: original `qcwlan7180.sys` (pinned CAB, `tools/qc-drivers/sources.json`) (ARM64).

```text
UEFI                 WPSS/WLAN                    Windows qcwlan
  |-- FULL_WPSS PIL -->|                              |
  |                    |-- QRTR/WLFW service 0x45 -->|
  |                    |<-- client/connect -----------|
  |                    |<-- indication register -----| RVA f60fc -> f7a38
  |                    |--- response: fw status ----->| bit 2 set?
  |                    |                              | yes: ready path
  |                    |                              | no: MSA setup
  |                    |<-- MSA memory info ---------| f61a4 -> f7c00
  |                    |<-- MSA ready ---------------| f61b8 -> f7e30
  |                    |<-- capability --------------| f61cc -> f6688
  |                    |--- fw ready indication ----->| f6b94: mark ready,
  |                    |                              | signal host
  |                    |                              | wait -> HTC/NDIS
```

Code order, not G79 timeline; asynchronous indication. Registration uses
QMI ID `0x20`, timeout argument `3000` (`f7a9c`–`f7afc`).

**OBSERVED — late registration mitigation:** registration parses optional
64-bit status (`f7b6c`–`f7b8c`; `%s: status valid %d, fw status 0x%x`).
At `f614c`–`f6180`, bit 2 selects `fw already in ready status`, sets the
same ready flag as the indication handler and calls `f6bc8`. The driver
therefore need not receive a past indication if firmware returns that bit.
This is not proof of a separate query or re-sent indication. String anchors:
`wlfw_ind_register_send_sync_msg`
(`f7a58`), `wlfw_msa_mem_info_send_sync_msg` (`f7ca4`),
`wlfw_msa_ready_send_sync_msg` (`f7e7c`),
`wlfw_cap_send_sync_msg` (`f66a8`), `wlfw_clnt_ind: wlan fw ready`
(`f6b9c`). Code at `33ea8`–`33f1c` logs `start waiting fw ready` and
branches on a kernel wait result; retry after a missed indication is
**UNKNOWN**.

**UNKNOWN:** whether this firmware emits ready exactly once per WLAN PD start,
re-sends it, or sets status bit 2. Response handling weakens a simple lost
indication hypothesis, but does not prove firmware supplies valid status.

**OBSERVED:** `strings -a collect/2026-12-08-g71-wpss/wpss.mbn` contains
`msm/wpss/root_pd`, `wlfw_connect_cb`, `wlfw_process_req_cb`,
`wlfw_handle_remote_ddr_mem_req`, `wlfw_handle_wlan_cfg_req`, and
`QMI_WLFW_REJUVENATE_IND`; servreg notifier and ACK timeout strings also
occur. They do not establish WLAN PD ready timing, replay, or a host-presence
gate. G71 firmware bytes are not a G79 runtime trace.

**OBSERVED:** G79 timing boot 05:59:43: first BT PAN SSH 06:02:24
(+2m41s), Wi-Fi already present; user saw Wi-Fi appear at roughly the same
time. Settings Bluetooth/devices page was blank until Wi-Fi initialized
(`the per-boot image history`, G79 timing and 05:49 entries).
The ~120 s qcwlan gap: `docs/informes/WIFI_WCN399X_PLAN.md`. A 06:02:15 BT
stack arrival is **unverified**: ETL not decoded; SSH is not stack arrival.

**INFERRED:** shared PnP/driver initialization or a radio-enumeration
dependency could delay both; correlation does not prove WLAN blocks BT.
NDIS handles the Wi-Fi miniport; WlanSvc manages WLAN; RmSvc and Settings
can aggregate radio state. No blocking component is established. G78 child
restart disrupted BT PAN, consistent with an unidentified shared dependency.

**UNKNOWN / next discriminator:** trace WLFW register response status and
timestamps for discovery, indication, MSA, wait, NDIS/PnP, BT arrivals,
RmSvc and WlanSvc on the *same* boot. The 60 s `waitWlfwSvcTimeout` and
6500 ms `WaitTargetEventTime` are candidates, not an explanation.

**INFERRED — deterministic design target:** wait for WLFW service, register
indications, consume validated ready status, negotiate MSA/capabilities as
required, and signal ready from current state or future indication. Bound
failures and retry/reconnect. This is not a verified registry knob or UEFI
change; measure the blocking edge and firmware semantics first.
