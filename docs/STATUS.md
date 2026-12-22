# Status (2026-12-22) — G107 + Windows 11 25H2 on a USB SSD, every project driver working

Log: `the per-boot image history` (authoritative per-image hashes/commands). Owners: `docs/INDEX.md`.

## Images on disk (`sources/Mu-Silicium-v4.1/`; boot with `fastboot boot Mu-garnet-gNN.img`, does not persist)

| Image | SHA-256 | Role |
|---|---|---|
| `g107` | `cdaece77c10529562420a0c1c786fe3bb2ed011cc8594df76ce520d3c77319dd` | **public recipe**, PASS on 23H2 and 25H2 (`USB_HOST_UEFI.md`) |
| `g108` | `76d1f4ba38252a43a52e71f3973a29b341fbcbc02b4cbf1fd000611baa1f7ef9` | **GPU line** (DIAG): G102 + USB fixes of G107; Windows PASS, GPU runner not run on it |
| `g102` | `3acc9033f4321cbb861c0f765f6b357319c72a57a6bf3e6ba24012148ebe9f01` | G101 + G100 change; last image with a GPU runner PASS |
| `g101` | `9346da4e29d5211dcf22d366a8c8c4bf83d6dcf1407ca37603d6cfa5513d573e` | G99 + GIC register fix; PASS (`WIN_VERSIONS.md`) |
| `g100` | `a285d3203d8c35820cc65a4d3adcc27f58ea42e30d2298991b314afc27878d12` | G98 minus `HYP Reserved`; PASS (`HW_TUNING.md`) |
| `g99` | `d7bf91b8ff308e899bdf1b9c80d314568ce8cef8f683f5b2a4cdbbab538a8624` | G98 + G95 CX hold (DIAG); most GPU evidence ran here (`GPU.md`) |
| `g98` | `92be019d2577469b90509e15481c9c4848e219988d1d4aa98fe44618c4328fda` | rollback: G97 + 0019/0020 |
| `g97` | `568d0961c5ab3b7d2f1221407be02bf4c7da27f8fae3fccabc8d34c7dd39f9aa` | USB rollback; last one tested on the external ACN-5003 hub |
| `g95` | `cdfa6b9fdb952803b54f1d3dd298f60604a5ff72d402d1969ea72b31688a2351` | GPU line (DIAG): CX GDSC kept on |
| `g91` | `813f6a51a594cfe5e2b6a3ceef69481b08b9f1f1356ca4e61687c6f3c891843f` | GPU read-only baseline (DIAG) |
| `g89` | `f9bacaf9bec50d0e06f55993492d092324798b030ddd3406c6ce871b316ceff7` | rollback: first Mu XhciDxe |
| `g82` | `37bb72c3d45a283a7e92cbe7c884efd97a72b85df41369091a2cf93864af1fb8` | rollback: G80 rebuilt from the published series |
| `g80` | `bcd746f6fef8c2fd52873d12bcb408fb2c4625c0c9bcc5d078e483579c8b99b9` | first clean Wi-Fi recipe |
| `g65` | `67a1651d5eba5bd4cf06f077c62ea25ec3bd7122c0ff5741da8b024e091c6130` | BT recipe |
| `g59` | `27f02bc57331aabd83831379ddcb7195c107ed80ac6ff40de7b761ca36f03d71` | ADSP + battery recipe, no BT |
| `g48` | `d54d3751537fbcc07f9cfeaa69e9c225359cc6f5c805d188ef2eae9e884323fa` | rollback without ADSP |
| `g8b` | `51b1854c2d4007f8765e849346281b86bd16a09174904b93e245e1f9136fff23` | minimal recipe |

`Mu-garnet.img` = last build output; use numbered images. Trees: `sources/Mu-Silicium-v4.1` = G107 (= `uefi/`), `sources/g85-clean` = G108. Publishing with `uefi/export.sh` needs user approval.

## Working (OBSERVED 2026-12-22, G107)

- Windows 11 25H2 Pro `26200.6584` on the USB SSD is the main install; the 23H2 USB stick is the untouched rollback. Never connect both.
- Touch, buttons, battery, Bluetooth and Wi-Fi: all 21 packages built from the public repo, removed and reinstalled in one run, 0 problem devices ([driver kit](DRIVER_KIT.md#verification-status)).
- SSH over Wi-Fi works on 25H2. The PC aliases `garnet*` still point to the 23H2 stick.
- Owners: `WIN_BATTERY.md`, `ADSP_LOAD_PLAN.md`, `BT_HW_FACTS.md`, `WIFI_WCN399X_PLAN.md`, `MAC_AUTOSOURCE.md`.

## Next (one variable per boot; each path has a Knowledge plan)

1. **NEXT: tiny11 ARM64** on G107, own session, as a separate test after stock 25H2.
2. **GPU:** offline work can start now: driver shell M1 and Turnip win32 backend T2. The first live run is on G108 and needs user approval per GPU write. State: `GPU.md` §12.
3. Brightness: read-only probe, stage A; needs user approval (`HW_TUNING.md`).
4. Optional: remaining USB MINORs (`USB_HOST_UEFI.md` Open), performance tweaks (`collect/offtopic/README.md`).

## Decisions

Stock-like UFS only for the audited UEFI PIL route (no Android partition/GPT/RPMB/NV writes; LOGFS checked once); Android read-only (no qfprom); Windows edits only from running Windows; test-signing ON; no restore points; one variable per image; DIAG pauses only when approved; dumps private (0700). GPU (2026-12-09): future driver may program GPU-local RSCC 0x3d50000/PDC 0x0b270000; APPS RPMh TCS remains forbidden (`GPU.md`).

Before any public copy: `PUBLISH_PLAN.md`.
