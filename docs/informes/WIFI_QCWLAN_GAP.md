# qcwlan7180 G79 startup gap: static analysis

Binary `drivers/qcwlan7180-garnet/qcwlan7180.sys`, SHA-256
`17aa64242ab11c69c0248f432a90b5ec1e6f8f0c32186c6160bf2e370a0357a5`;
all addresses below are RVAs, image base `0x140000000`.

## OBSERVED

- G79 timing reported for this investigation: qcwlan activity 06:00:10,
  next burst 06:02:10, Wi-Fi up 06:02:22, BT PAN/SSH 06:02:24.
  Raw evidence `collect/2026-12-08-g79-timing/qcsubsys-boot.etl`.
  This ETL was not decoded in this static pass; event boundaries and exact
  wait count remain unverified. BT timing does not establish a WLAN dependency.
- Registry descriptor at RVA `0x22b838` (name string RVA `0x1deee8`)
  describes `waitWlfwSvcTimeout`: 4-byte value, configuration offset
  `0x570`, default 6, range 0–600. Installed INF sets
  `HKR,Parameters,waitWlfwSvcTimeout,0x00010001,60`
  (`drivers/qcwlan7180-garnet/qcwlan7180-garnet.inf:82`), REG_DWORD.
  Effective value on G79 was not read.
- `wlan_service_request_cnss` begins RVA `0xf5ee8`, called at `0x33e80`.
  At `0xf5f14` its fallback is 6000 ms; `0xf5f28–0xf5f30`
  loads offset `0x570` and multiplies by 1000. Thus the override is in
  **seconds**. `0xf5fd8–0xf6008` converts milliseconds to negative 100 ns
  units and calls `KeWaitForSingleObject` (IAT RVA `0x1da508`);
  value zero supplies a null timeout, meaning an indefinite wait.
  This is an event wait, not a fixed polling sleep.
- Before the wait, `0xf5f84–0xf5fb0` creates the WLFW service object and
  registers a notifier. Afterward `0xf6010–0xf6018` records whether
  `STATUS_TIMEOUT` (`0x102`) occurred, and `0xf602c–0xf6038` attempts
  to obtain a service instance regardless of wait status. The failure
  string at RVA `0x1cd768` is “Failed to get service instance”; client
  initialization follows at `0xf6070–0xf608c`. This is a timed discovery
  wait followed by an instance lookup, not proof of an internal retry.
- `attachRetryCnt` descriptor RVA `0x22a258`, string RVA `0x1ddf78`:
  default/min/max 1/1/1, configuration offset `0x64`.
  `WaitTargetEventTime` descriptor RVA `0x22a290`, string RVA `0x1ddf98`:
  default/max 6500, min 0, offset `0x68`. Neither descriptor establishes
  the G79 gap's cause.

## INFERRED

The configured 60 s discovery wait is a strong *testable candidate*: two
separate executions could total 120 s, but static analysis found one wait
per invocation, not evidence that G79 invokes it twice or that it times out.
Published service 0x45 does not prove that the local notifier was signalled
or that the driver obtained an instance. A missed notifier, late QRTR
discovery, another Windows dependency, or a different wait remain possible.
Do not treat the timeout as the established fix.

## UNKNOWN / discriminator

On the next separately approved test, change **only**
`waitWlfwSvcTimeout` from 60 to 10 seconds in the INF, reinstall the
test-signed package, verify the effective device Parameters DWORD, and
record boot timestamps and decoded qcwlan/QMI events surrounding notifier
registration, `0xf6008` return, instance lookup, and each invocation of
`0xf5ee8`. Restore 60 if startup fails. If the gap decreases by about 50 s
per confirmed timed-out invocation, the wait contributes causally; if it
does not, reject it as the dominant gate. A successful instance lookup
after a timeout supports missed/late notification but does not by itself
prove which; distinguish using notifier and service-discovery timestamps.
An observed ~120 s gap alone cannot justify a code-order change.

## Static caller/count refinement

OBSERVED (RVAs): `MpWdiSetPowerResume` `0x3d950`
calls `0xe4d0` at `0x3daa8` with 1 if its second argument is zero.
This reaches `0x13b518` → `0x121d08` → indirect slot `+0x68`
(`0x121d30`). SNOC initialization `0x15e038–0x15e03c` installs
`hif_snoc_connect_device` `0x17ad00` in that slot. It calls
`0x33008` → `WlanStartCnssTarget` `0x33dc8` → `0xf5ee8`.
Leaf calls occur at most once per invocation; `0x33e10`
can bypass discovery. Resume conditionally calls
`MpWlanRestartWorkThread` `0x323e0` → `0x10010` → `0x13b518`
before normal resume: two dispatches possible, not proven to produce two
discovery waits. Failure `0x17ad58–0x17ad84` returns without local retry;
`attachRetryCnt=1` cannot bound framework calls.

UNKNOWN: initial WDF/WDI entry chain, dispatch frequency, reset/restart
behavior and other phase waits were not established. Therefore executions
per device start/boot are unbounded by this analysis; 2×60 s and 60 s +
another wait remain unproven, not established G79 causes.

## G79 baseline of this Windows boot (2026-12-08, host time)

OBSERVED, read-only over SSH (BT PAN), no reboot. Phone RTC runs ~10 days
behind host (`2026-11-28 06:1x` vs host `2026-12-08 20:0x`); all phone
timestamps below are from that skewed clock and only relative deltas matter.
G79 image a145c1c2…. Boot `LastBootUpTime 06:13:57.973`.

- System log this boot: `BthMini 18` 06:14:21.356, `WLAN-AutoConfig 4000`
  06:14:28.572, `Kernel-Power 521` 06:14:20. No NDIS or Kernel-PnP events.
- qcwlan provider: `5006 version number incorrect` ×2 + id 0 at
  06:13:51.006 (clock skew: timestamp precedes recorded boot).
- WiFi PnP device arrival 06:14:21 (+23.4 s); BT PAN #4 (<GARNET_BT_MAC>)
  arrival 06:14:21 (+23.4 s). `netsh wlan`: interface WiFi present,
  state disconnected, MAC <generic MAC> at ~06:16 (uptime ~165 s).
- qcwlan service Running, StartType Manual. WPSS device OK, problem 0,
  driver 1.0.4056.4404 (oem37.inf). Packages: oem32 .4403, oem37 .4404.
- `waitWlfwSvcTimeout`: absent in `Services\qcwlan\Parameters` and in
  `Enum\WPSS\...\Device Parameters` before install. The software-key
  location `Class\{4d36e972-...}\0014\Parameters` was not sampled before
  install (pre-install value UNKNOWN).
- amssstats: service `GarnetAmssStats` Running,
  `C:\Windows\system32\drivers\amssstats.sys`
  SHA-256 `9F82E075FE4F0A80A168203336BFEB446642FED20AC2D4032D4765859C0466D3`.
  `PendingFileRenameOperations`: none.
- BT PAN/SSH reachable after the dial; adapter Up, 3 Mbps.

INFERRED: the multi-minute gap is not interface creation (both stacks
arrive ~23 s after boot) but later driver/firmware readiness; consistent
with the earlier observation that G79 is slow, not failing. The baseline
wait value at the software key cannot be recovered after install.

## Gap discriminator install (.4405)

OBSERVED 2026-12-08: package INF `DriverVer 1.0.4056.4405`, SYS SHA-256
`17aa6424…`, `HKR,Parameters,waitWlfwSvcTimeout,0x00010001,10`. Installed via
`tools/win/prepare_gap_test.ps1` → published `oem38.inf`, device
`DEVPKEY_Device_DriverVersion 1.0.4056.4405`, `DriverInfPath oem38.inf`,
problem 0; `Class\{4d36e972-...}\0014\Parameters\waitWlfwSvcTimeout = 0xa`;
autologger `GarnetGapTest` armed (Start=1, Guid {6202d9d4-...}, file
`C:\drivers\gap-boot.etl`, qcwlan provider {bb6f5b93-...} Enabled=1,
EnableLevel=0xff, MatchAnyKeyword=0xFFFF…). Not rebooted; measurement needs
the next G79 boot.

## Gap discriminator result: .4405 boot (2026-12-08)

OBSERVED. G79 a145c1c2+oem38 boot, phone clock matched host this boot.
Boot `20:20:51.470`. ETL pulled after clean `logman stop GarnetGapTest -ets`
into `collect/2026-12-08-g79-gap405/` (`gap-boot.etl` SHA-256 `31c63cd9…`,
CSV `c7c4a2fe…`, XML `39cd9e4e…`); autologger `Start=0` afterwards.
`waitWlfwSvcTimeout=0xa` effective (class Parameters), device .4405/oem38.

- First qcwlan event `20:21:35.172` (MP DriverEntry, +43.7 s). WiFi PnP
  arrival `20:21:34` (+42.5 s); BT PAN #4 arrival `20:21:19` (+27.5 s);
  WLAN-AutoConfig 4000 `20:22:41.970` (+110.5 s).
- Silent gap exactly `120.000 s`: last event `20:21:35.488` (DPP/PMIC XO
  read fails) → `20:23:35.488 cnss_open_ac_target: wait fw ready fail`.
- `20:23:35.526 WlanStartCnssTarget: start`; `20:23:40.930 start waiting fw
  ready`; `20:23:46.759 wlfw_clnt_ind: wlan fw ready` → `wait fw ready pass`;
  `cnss_wlan_enable start/pass` `20:23:46.759/.812`; `HTCWaitCtrlMessageRecv`
  success `20:23:46.826`.

INFERRED: the wait governed by `waitWlfwSvcTimeout` lasted only 5.829 s and
ended by indication, not timeout. The dominant gate is the 120 s timeout in
`cnss_open_ac_target`, unchanged from the earlier G79 timeline
(`06:00:10 → 06:02:10 → Wi-Fi 06:02:22`, same 120 s). Discriminator negative:
the 60→10 override does not control the 120 s gate. The 120 s timeout's owner
is UNKNOWN (not registry offset 0x570).

## G79 .4405 result + 120 s owner

OBSERVED, static RE of SYS hash above, RVAs; `.text` file offset = RVA
minus `0xc00`. `cnss_open_ac_target` starts `0xdc820`. At `0xdc998`
it loads literal DWORD `120000` (`0x1d4c0`) from RVA `0xdca10`, file
offset `0xdbe10`, bytes `c0 d4 01 00`; `0xdc99c–0xdc9a0` passes
context+`0x238` and that millisecond timeout to imported `NdisWaitEvent`
(IAT `0x1da078`). Failure logs at `0xdc9ac–0xdc9c8`. No registry
load controls this argument. Zero would mean an indefinite NDIS wait,
not immediate timeout.

The event is initialized/reset at `0xdc840–0xdc84c`. The code registers
PnP notifications for Tree Pass Through and Tree SK Service interfaces
(`0xdc89c–0xdc944`, callbacks `0xdc390`, `0xdc510`).
Arrival sets context flags `+0x260` and `+0x264` respectively
(`0xdc46c`, `0xdc5c4`); common callback `0xdc2f0` calls `NdisSetEvent`
at `0xdc334` only when both equal 1. Removal clears the respective flag.
The string “wait fw ready” therefore labels a **Tree interface arrival**
gate, not the later WLFW firmware-ready indication. The literal is
hardcoded; `waitWlfwSvcTimeout` and INF-only changes cannot alter it.

INFERRED: one or both Tree interface arrivals were missing, late or not
observed by the callback in this boot; ETL alone does not distinguish
these possibilities. Later `WlanStartCnssTarget` follows a separate WLFW
path despite the first function returning failure. Its 5.829 s interval
is the firmware-ready wait, not proven to be the discovery wait controlled
by `waitWlfwSvcTimeout`; this supersedes the earlier inference above.
“AC” expansion and why the caller continues are UNKNOWN.

Fix ranking: (1) diagnose missing Tree interfaces / callback ordering;
no proven registry or INF-only fix. (2) Controlled test-signed SYS patch
of the literal to a nonzero shorter timeout, e.g. 10000 ms (`10 27 00 00`):
one variable, hash/byte guard, re-sign and rollback; shared literal use and
downstream consequences must be checked before deployment. This bypasses
waiting, not the missing interface or its dependent functionality.
(3) Shim/interface emulation only after identifying the missing provider
and its protocol; higher risk. No fix is validated.

OBSERVED 2026-12-08: Tree provider absent, not late: qcwlan waits for {ae865c08-4a07-404d-be51-d9a0465e23e5} (Pass Through) and {b726cd96-88c9-4562-af45-45dd2b96e32e} (SK Service); phone has neither DeviceClasses key, no QCOM04DE/QcTrEE device, no qctree*/qcsecure* services or driver files.

## G79 .4406 boot result: 120 s gate patched to 2 s (2026-12-08)

OBSERVED. G79 a145c1c2+oem40 boot; phone clock ~95 s behind host this
boot, so only boot-relative deltas are used. Boot `20:55:24.341` (phone).
Device `1.0.4056.4406`/`oem40.inf`, qcwlan Running, WPSS OK problem 0,
class Parameters `waitWlfwSvcTimeout=0x3c` (not the gate). Running
DriverStore `qcwlan7180.sys` SHA-256
`99B76BFF4B71BA2C0F0DD75ADC5AE43418E27B90B8E9720F246BB4CD826AD1B6`;
literal at file offset `0xdbe10` read as `D0 07 00 00` (LE32 2000 ms),
confirming the patch is in the loaded image.

- ETL pulled after `logman stop GarnetGapTest -ets` into
  `collect/2026-12-08-g79-4406/`: `gap-boot-4406.etl` SHA-256
  `685a0ba0…`, CSV `ba3dee59…`, XML `f98ae2f9…`, decoded messages
  `gap-boot-decoded.txt` `5b29cad0…` (Get-WinEvent returned empty
  messages this boot; XML `BinaryEventData` hex decoded instead).
  Autologger `Start=0` afterwards.
- Timeline, boot-relative: BT PAN #4 arrival +11.7 s; WPSS
  `QCOM0A28` node +24.7 s; first qcwlan event (DriverEntry) +25.1 s;
  DPP/PMIC XO read fail +25.4 s; `cnss_open_ac_target: wait fw ready
  fail` +27.4 s after a silent gap of `2.007 s` (baseline 120.000 s);
  `WlanStartCnssTarget: start` +27.4 s; `start waiting fw ready`
  +27.5 s; `wlan fw ready` / `wait fw ready pass` +32.5 s;
  `cnss_wlan_enable` start/pass +32.5 s; `HTCWaitCtrlMessageRecv
  success` +32.5 s. `WLAN-AutoConfig 4000` +32.2 s; WiFi radio node
  arrival +33.7 s; explorer (desktop) +45.4 s.
- at +126 s: `netsh wlan show interfaces` WiFi present, state
  disconnected, radio hardware/software On; `show networks` 10 SSIDs.
- System log this boot: only `volmgr 46` crash dump init failed
  (+5.0 s); no BugCheck/WHEA, no qcwlan provider events (baseline had
  qcwlan 5006 ×2 + id 0). ETL error/assert message set is identical to
  the .4405 boot (21 normalized entries, no additions).

INFERRED: the 120 s literal patch is effective; firmware ready at
+32.5 s vs +175.3 s baseline (142.8 s earlier) and Wi-Fi is up before
the desktop starts, matching the user's report. The wait still returns
failure (Tree interfaces still absent), so this bypasses the gate; the
interface, radio and scan work, but association/connect is not tested.
