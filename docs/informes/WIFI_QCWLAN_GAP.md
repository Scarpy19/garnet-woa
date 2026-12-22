# qcwlan7180 startup gap (closed 2026-12-08)

Binary: original `qcwlan7180.sys` (pinned CAB, `tools/qc-drivers/sources.json`), SHA-256 `17aa64242ab11c69c0248f432a90b5ec1e6f8f0c32186c6160bf2e370a0357a5`. Addresses are RVAs, image base `0x140000000`.

## Symptom

Wi-Fi (and the BT PAN link) came up about 2 min after boot. OBSERVED (G79, .4405 boot): silent gap of exactly 120.000 s, ending in `cnss_open_ac_target: wait fw ready fail`.

## Cause

- OBSERVED (static): `cnss_open_ac_target` `0xdc820` passes a hardcoded 120000 ms (`0xdca10`, file offset `0xdbe10`, bytes `c0 d4 01 00`) to `NdisWaitEvent` at `0xdc998`. No registry value controls it.
- OBSERVED (static): the event is set (`0xdc334`) only when two device interfaces have arrived: Tree Pass Through `{ae865c08-4a07-404d-be51-d9a0465e23e5}` and SK Service `{b726cd96-88c9-4562-af45-45dd2b96e32e}`. Despite its log text, this is not the WLFW firmware-ready wait.
- OBSERVED (phone): the provider is absent, not late (no `DeviceClasses` key, no QCOM04DE/QcTrEE device, service or file).

## Fix

`tools/pc/patch_qcwlan7180_trwait.py` changes the literal to 2000 ms (hash and byte guarded); shipped by the driver kit. OBSERVED (G79, .4406): gap 2.007 s, firmware ready at +32.5 s instead of +175.3 s, Wi-Fi up before the desktop. Evidence `collect/2026-12-08-g79-4406/`.

It bypasses the wait; the Tree interfaces are still missing, so anything that needs them stays unavailable.

## Not chosen

- Not chosen: lowering `waitWlfwSvcTimeout` — tried 60→10 s (.4405), the 120 s gap did not change; it governs the separate WLFW discovery wait (`0xf5ee8`, seconds, default 6).
- Not chosen: emulating the Tree interfaces — provider and protocol unknown, higher risk.

## Hazard

Do not patch the literal to 0: zero means wait forever.

## Open

UNKNOWN: why the caller continues after the failed wait.
