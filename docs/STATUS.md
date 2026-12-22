# Status (2026-12-22) — G107 = verified public recipe; late-plugged USB hub fixed

Log: `the per-boot image history` (authoritative per-image hashes/commands). Owners: `docs/INDEX.md`.

## Images on disk (`sources/Mu-Silicium-v4.1/`; boot with `fastboot boot Mu-garnet-gNN.img`, does not persist)

| Image | SHA-256 | Role |
|---|---|---|
| `g107` | `cdaece77c10529562420a0c1c786fe3bb2ed011cc8594df76ce520d3c77319dd` | **public recipe**, booted 2026-12-22, **PASS**: G98 + memory-map, GIC, HS PHY release and no SuperSpeed retries (owner `USB_HOST_UEFI.md`) |
| `g108` | `76d1f4ba38252a43a52e71f3973a29b341fbcbc02b4cbf1fd000611baa1f7ef9` | **GPU line current** (DIAG, `sources/g85-clean`): G102 + both USB fixes of G107; booted 2026-12-22: Windows OK, 8 CPUs, 6953 MB, WHEA 0; GPU runner not run on it yet |
| `g98` | `92be019d2577469b90509e15481c9c4848e219988d1d4aa98fe44618c4328fda` | previous verified image (superseded by G107): G97 + 0019/0020 (pending PORTSC sentinel/PR reject, hub port 14/15 alias); 2026-12-14: Windows on maintainer hub OK |
| `g97` | `568d0961c5ab3b7d2f1221407be02bf4c7da27f8fae3fccabc8d34c7dd39f9aa` | previous verified image / USB rollback: G89 + PR #1 0007–0011 + follow-ups 0012–0018 (garnet HS PHY tune; owner `USB_HOST_UEFI.md`); 2026-12-14: Windows on maintainer hub + external Sitecom ACN-5003 OK |
| `g89` | `f9bacaf9bec50d0e06f55993492d092324798b030ddd3406c6ce871b316ceff7` | previous verified image / rollback: Mu XhciDxe from source + DMA bounce + xHCI MMIO window (owner `USB_HOST_UEFI.md`); booted 2026-12-11: Windows, kbd/mouse, Wi-Fi, 0 problem devices |
| `g82` | `37bb72c3d45a283a7e92cbe7c884efd97a72b85df41369091a2cf93864af1fb8` | older rollback: clean Wi-Fi recipe rebuilt from the published series; Qualcomm (stock binary) XhciDxe `708007cf…`, not Mu (Mu from G89); G82 boots 1–2 and kit checks (per-boot log 200–206) |
| `g80` | `bcd746f6fef8c2fd52873d12bcb408fb2c4625c0c9bcc5d078e483579c8b99b9` | original clean Wi-Fi recipe (2026-12-09): G79 minus deferred-route leftovers; Qualcomm (stock binary) XhciDxe `708007cf…` (Mu only from G89); booted OK |
| `g59` | `27f02bc57331aabd83831379ddcb7195c107ed80ac6ff40de7b761ca36f03d71` | clean phase-2 recipe (ADSP + battery; G57 minus DIAG); 3 boots + 10.9-min standby OK |
| `g65` | `67a1651d5eba5bd4cf06f077c62ea25ec3bd7122c0ff5741da8b024e091c6130` | BT recipe (G64 + BT summary); boots OK |
| `g48` | `d54d3751537fbcc07f9cfeaa69e9c225359cc6f5c805d188ef2eae9e884323fa` | rollback: recipe without ADSP (detail `REPLICATION_GUIDE.md`) |
| `g8b` | `51b1854c2d4007f8765e849346281b86bd16a09174904b93e245e1f9136fff23` | minimal recipe (detail `REPLICATION_GUIDE.md`) |
| `g99` | `d7bf91b8ff308e899bdf1b9c80d314568ce8cef8f683f5b2a4cdbbab538a8624` | previous GPU line (DIAG; the GPU evidence ran here): G98 recipe + G95 CX hold; booted 2026-12-14: Windows + USB OK, `GD:CXHOLD gdscr=f822f000` (owner `GPU.md` §10/§12) |
| `g100` | `a285d3203d8c35820cc65a4d3adcc27f58ea42e30d2298991b314afc27878d12` | booted 2026-12-22, **PASS**: G98 minus the `HYP Reserved` memory-map entry, +252 MiB (owner `HW_TUNING.md`) |
| `g101` | `9346da4e29d5211dcf22d366a8c8c4bf83d6dcf1407ca37603d6cfa5513d573e` | booted 2026-12-22, **PASS** on 23H2: G99 + GIC routine register fix for 26H2 (owner `WIN_VERSIONS.md`) |
| `g102` | `3acc9033f4321cbb861c0f765f6b357319c72a57a6bf3e6ba24012148ebe9f01` | booted 2026-12-22, **PASS** (RAM test + GPU compute): G101 + G100 memory-map change; last image with a GPU runner PASS |
| `g95` | `cdfa6b9fdb952803b54f1d3dd298f60604a5ff72d402d1969ea72b31688a2351` | GPU line (DIAG, from `sources/g85-clean`): CX GDSC kept on into Windows; booted 2026-12-11 (owner `GPU.md` §10/§12) |
| `g91` | `813f6a51a594cfe5e2b6a3ceef69481b08b9f1f1356ca4e61687c6f3c891843f` | GPU line read-only baseline (DIAG; owner `GPU.md` §12) |

Deleted 2026-12-22: `g103`–`g106` (late-plug intermediates, superseded by G107; hashes and results: per-boot log). Deleted 2026-12-14: `g96` (superseded by G97). Deleted 2026-12-11: `g81`, `g83/g84/g86–g88` (intermediates; results: per-boot log). `Mu-garnet.img` = last build output; use numbered images. G79 `a145c1c2…` deleted 2026-12-09 (superseded by G80); G78 `adf8c0ee…` deleted 2026-12-08 (discarded route; sources in `the private UEFI source history`).

Live tree `sources/Mu-Silicium-v4.1` = G107 since 2026-12-22 (G98 recipe + memory-map entry removed, GIC registers, HS PHY release, no SuperSpeed retries); do not run `uefi/export.sh` for publishing without user approval. `sources/g85-clean` = G108. G98 recipe (G97 integrated 2026-12-14 + 0019/0020; backup `patches/recipe-20261126/pre-g97-integrate.tar.xz`); G81 DIAG removed 2026-12-11 (backup `patches/recipe-20261126/g81-diag-live-backup-20261211.tar.xz`).

## Working result

- **G98, base of G107** (owner `USB_HOST_UEFI.md`): open-source xHCI host + garnet HS PHY tune (G97) + 0019/0020 hardening; fixes external Terminus FE1.1s hub; image chain and screen lines there.
- **OBSERVED (G57; reconfirmed G59):** ADSP in UEFI; qcipcc oem15 (`0x0ED10000`), qcrpen oem13, qcGLINK oem14 (replaced since, `WIN_BATTERY.md` §7), QcPmicGlink8280 oem10, qcbattminiclass8280 oem16 → five devices OK; `Win32_Battery` `N16_5100mah`, AC; no interrupt storm. Owners `WIN_BATTERY.md`, `ADSP_LOAD_PLAN.md`.

## BT (DONE; owner `BT_HW_FACTS.md`)

- Cherokee / WCN399x-class. Native BT works (G63 + miniPEP 0.2.6, 3 Mbaud): LE, PC-paired PAN/SSH via `tools/pc/bt_nap.py`; ESP32 fallback `ssh garnet-esp`.
- PAN/SSH delay was the Wi-Fi auto-start gap (its removal: BT PAN +11.7 s on the .4406 boot).
- BDADDR DONE (NVM tag 2; Android confirms 2026-12-08, `collect/2026-12-08-macs/`); 3.2 Mbaud blocked (51.2 MHz absent). User 2026-12-07: battery = UEFI firmware + Qualcomm drivers; ath10k rejected; Wi-Fi via UEFI WPSS PIL + Qualcomm drivers.

## Wi-Fi (owner `WIFI_WCN399X_PLAN.md`)

- Works automatically on G82/G89: qcwlan .4407/oem7 connected; INF carries `enableSMMU=0`, `ClaimACForMSA0=0`, `enableFwVerValidation=0`; kit wrote `macaddress.txt`, adapter MAC matches. Details/evidence: owner, `MAC_AUTOSOURCE.md`, per-boot log 204–205.
- Shim START v2 and the G78 deferred-START route DISCARDED (user 2026-12-08); `GarnetAmssStats` service stays on the phone. Explorer 1002 hang: not Wi-Fi (user). Route G (QcTrEE) DISCARDED permanently (user 2026-12-08).

## Next (one variable per boot; analyse each result before building)

Order set 2026-12-22 (user: stable base first). Each path has a Knowledge plan with a "Continue (agent)" section.

1. **System disk:** DONE 2026-12-22: the flash stick stalls, the SSD on the same hub does not (`WIN_DISK_STALLS.md`).
2. **Solid base image:** DONE 2026-12-22: G107, published in `uefi/` (owners `USB_HOST_UEFI.md`, `HW_TUNING.md`, `WIN_VERSIONS.md`).
3. **NEXT: new Windows 11 install on the USB SSD**: the 25H2 installer boots on G107 to the language screen and sees no internal storage (UFS); Setup cannot install: TPM/Secure Boot requirement and it refuses USB targets (user). 25H2 Pro written to the SSD from Linux with `tools/pc/make_wintogo_ssd.sh` and read back OK (2026-12-22). Next: first boot on G107 (`REPLICATION_GUIDE.md#first-boot-of-the-ssd`); plus tiny11 ARM64 test (user 2026-12-22): own session, on G107. Procedure and exact observation: `REPLICATION_GUIDE.md#windows-11-25h2-installer-usb`.
4. **GPU** (image G108; evidence on G99): first A710 compute writing memory from Windows (2026-12-15; `gmuboot` v10 A–E + `garnet-scm` zap PAS 13 + `CP_SET_SECURE_MODE(0)`; owner `GPU.md` §10/§12). Repeatable: one-shot runner PASS on 5 fresh boots (2026-12-15). 20 submissions + ring wrap in one boot PASS (2026-12-22). Clean KMDF design + core tests (M0) and Turnip offline capture (T1) done 2026-12-22 (`collect/2026-12-22-gpu-kmdf/DESIGN.md` §7). Next = driver shell M1, Turnip win32 backend T2 (user approval per GPU write). Offline work can run in parallel with 1–3.
5. Brightness: read-only probe stage A; it waited for a stable base (now G107), needs user approval (`HW_TUNING.md`).
6. Optional: remaining USB Astra MINORs (`USB_HOST_UEFI.md` Open).
7. Simplify qcipcc + qcpmic into normal packages; optional performance tweaks (`collect/offtopic/README.md`).

## Decisions

Stock-like UFS only for the audited UEFI PIL route (no Android partition/GPT/RPMB/NV writes; LOGFS checked once); Android read-only (no qfprom); Windows edits only from running Windows; test-signing ON; no restore points; one variable per image; DIAG pauses only when approved; dumps private (0700). GPU (2026-12-09): future driver may program GPU-local RSCC 0x3d50000/PDC 0x0b270000; APPS RPMh TCS remains forbidden (`GPU.md`).

Pre-publish checklist (scrub before any public copy): BDADDR `<GARNET_BT_MAC>`, all MAC values, serials/adb ids (see `PUBLISH_PLAN.md`).
