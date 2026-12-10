# Status (2026-12-10) — phase 2, Wi-Fi and driver kit DONE; next simplification or GPU 7c

Log: `the per-boot image history` (authoritative per-image hashes/commands, full image history). Owners: `docs/INDEX.md`.

## Images on disk (`sources/Mu-Silicium-v4.1/`; boot with `fastboot boot Mu-garnet-gNN.img`, does not persist)

| Image | SHA-256 | Role |
|---|---|---|
| `g80` | `bcd746f6fef8c2fd52873d12bcb408fb2c4625c0c9bcc5d078e483579c8b99b9` | original clean Wi-Fi recipe image (2026-12-09): G79 minus deferred-route leftovers (no GarnetWpssDeferDxe, no embedded WPSS, FD 3 MiB); booted OK: Wi-Fi, BT, battery, touch |
| `g82` | `37bb72c3d45a283a7e92cbe7c884efd97a72b85df41369091a2cf93864af1fb8` | **current verified image**: G80 rebuilt from published UEFI series; boot verified 2026-12-09, then kit changes verified across G82 boots 1–2 and subsequent item checks (per-boot log 200–206) |
| `g59` | `27f02bc57331aabd83831379ddcb7195c107ed80ac6ff40de7b761ca36f03d71` | clean phase-2 recipe (ADSP + battery; G57 minus DIAG); 3 boots + 10.9-min standby OK |
| `g65` | `67a1651d5eba5bd4cf06f077c62ea25ec3bd7122c0ff5741da8b024e091c6130` | BT recipe (G64 + BT summary after `KEP: adsp=`); boots OK |
| `g48` | `d54d3751537fbcc07f9cfeaa69e9c225359cc6f5c805d188ef2eae9e884323fa` | rollback: recipe without ADSP (detail `REPLICATION_GUIDE.md`) |
| `g8b` | `51b1854c2d4007f8765e849346281b86bd16a09174904b93e245e1f9136fff23` | minimal recipe (detail `REPLICATION_GUIDE.md`) |

`Mu-garnet.img` = last build output; use numbered images. Other/deleted images: recipe log. G79 `a145c1c2…` deleted 2026-12-09 (superseded by G80). G78 `adf8c0ee…` deleted 2026-12-08: deferred-START route + shim v2 DISCARDED (user); sources in `the private UEFI source history`.

## Working result

G82 is the latest verified image. Its 2026-12-09 boot and 2026-12-10 driver-kit boots are recorded in the per-boot log (entries 200–206).

**OBSERVED (G57; reconfirmed G59):** ADSP in UEFI; qcipcc oem15 (`0x0ED10000`), qcrpen oem13, qcGLINK oem14 (since replaced, `WIN_BATTERY.md` §7), QcPmicGlink8280 oem10, qcbattminiclass8280 oem16 → five devices OK; `Win32_Battery` `N16_5100mah`, 88 %, AC, DesignVoltage 4285; no interrupt storm. Owners: `WIN_BATTERY.md`, `ADSP_LOAD_PLAN.md`.

## BT (DONE; owner `BT_HW_FACTS.md`; evidence in recipe log)

- Cherokee / WCN399x-class (not WCN6750). Native BT works (G63 + miniPEP 0.2.6, 3 Mbaud): LE, PC-paired PAN/SSH; `ssh garnet` via `sudo python3 -I tools/pc/bt_nap.py --dial <GARNET_BT_MAC> --dial-minutes 0`; ESP32 fallback `ssh garnet-esp`.
- PAN/SSH delay was the Wi-Fi auto-start gap (coupling confirmed by its removal: BT PAN +11.7 s on the .4406 boot).
- BDADDR DONE (NVM tag 2; Android confirms 2026-12-08, `collect/2026-12-08-macs/`); idle/standby accepted; 3.2 Mbaud blocked (51.2 MHz absent); clean recipe image deferred to the very end per user.
- User 2026-12-07: battery = UEFI firmware + Qualcomm drivers; ath10k rejected; Wi-Fi via UEFI WPSS PIL + Qualcomm drivers.

## Wi-Fi (owner `WIFI_WCN399X_PLAN.md`)

- **Works automatically on G82**: Wi-Fi up/connected on qcwlan .4407/oem7; installed INF contains `enableSMMU=0`, `ClaimACForMSA0=0`, `enableFwVerValidation=0`. Kit installer wrote `ServiceState\qcwlan\Data\macaddress.txt`; MAC matches configured device MAC. Details: owner `WIFI_WCN399X_PLAN.md`, `MAC_AUTOSOURCE.md`; evidence: per-boot log entries 204–205.
- Shim START v2 (`b20eb806…`, never deployed) and the G78 deferred-START route DISCARDED (user 2026-12-08); `GarnetAmssStats` service stays on the phone (qcwlan7180 uses `\Device\AMSSStats`).
- **G82 OBSERVED:** qcwlan .4407/oem7 connected; INF carries its three adapter values. Kit wrote MAC file and adapter MAC matches. Details/evidence: `WIFI_WCN399X_PLAN.md`, `MAC_AUTOSOURCE.md`, per-boot log 204–205. Earlier .4406 timing, G79 MAC and cleanup details are historical; current package inventory: `WIN_CLEANUP.md`.
- Explorer 1002 hang on a previous boot: not Wi-Fi (user).
- Route G (QcTrEE) DISCARDED permanently (user 2026-12-08); audits archived.

## Next (one variable per boot; analyse each result before building)

1. DONE: qcGLINK boot-order race fix (`WIN_BATTERY.md`), clean recipe G59, VBUS via ADSP, BT.
2. DONE: v1 published (github.com/Scarpy19/garnet-woa, `f8c0db5`); driver kit published and its G82 install verified in the per-boot log. Fresh end-to-end kit install remains UNTESTED. Package sources: [driver provenance](informes/QC_DRIVER_PROVENANCE.md).
3. **Next: user decision** — simplify qcipcc + qcpmic into normal packages (Knowledge todo), or continue GPU 7c (`GPU.md` §§8,10–12; G81 DIAG built/reviewed, not booted). Wi-Fi and cleanup DONE; audio PARKED.

Optional performance tweaks (local, not recipe; detail `collect/offtopic/README.md`): Windows Update paused by policy (KB5032190 downloaded, not installed), Defender partly off, SysMain disabled.

Cleanup DONE 2026-12-09 (OBSERVED, owner `WIN_CLEANUP.md`): 21 packages; 184 phantoms; trace files deleted (copies in collect/); autologgers gone; detached WU-download deletion may be unfinished (user OK). Post-check OK: Wi-Fi/touch, no problem devices, qcwlan/qcsubsys/GarnetAmssStats Running.

Defender/SysMain/WU + UI lag (DEFERRED): moved to `collect/offtopic/` 2026-12-09 (user).

Pre-publish checklist (scrub before any public copy): BDADDR `<GARNET_BT_MAC>`, all MAC values, serials/adb ids (see `PUBLISH_PLAN.md`).

## Decisions

Stock-like UFS only for the audited UEFI PIL route (no Android partition/GPT/RPMB/NV writes; LOGFS checked once); Android read-only (no qfprom); Windows edits only from running Windows; test-signing ON; no restore points; one variable per image; DIAG pauses only when approved; dumps private (0700). GPU (2026-12-09): future driver may program GPU-local RSCC 0x3d50000/PDC 0x0b270000; APPS RPMh TCS remains forbidden (`GPU.md`).
