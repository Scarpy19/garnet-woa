# Status (2026-12-25) — G107 + Windows 11 25H2 on a USB SSD, every project driver working

Goal: Windows 11 ARM64 fully usable on garnet, booted from USB without touching Android: stable and fast first, then every peripheral including the GPU, then publish.

Log: `the per-boot image history` (authoritative per-image hashes/commands). Owners: `docs/INDEX.md`.

## Images on disk (`sources/Mu-Silicium-v4.1/`; boot with `fastboot boot Mu-garnet-gNN.img`, does not persist)

| Image | SHA-256 | Role |
|---|---|---|
| `g107` | `cdaece77c10529562420a0c1c786fe3bb2ed011cc8594df76ce520d3c77319dd` | **public recipe**, PASS on 23H2 and 25H2 (`USB_HOST_UEFI.md`) |
| `g108` | `76d1f4ba38252a43a52e71f3973a29b341fbcbc02b4cbf1fd000611baa1f7ef9` | **GPU line** (DIAG): G102 + USB fixes of G107; Windows PASS; KMDF GPU driver, Vulkan and Direct3D 11 app PASS (2026-12-23) |
| `g109` | `6fcbb485ba133538dcffaae175ede93138cdb83db6795e72d0dc82ff1ebbe0c2` | **WDDM trial**: G108 + ACPI device `GRNT0710`; render-only WDDM driver with the D3D11 driver installed PASS, build 21; display variant: full run PASS build 41, 90/120 Hz build 45 (2026-12-25) |
| `g102` | `3acc9033f4321cbb861c0f765f6b357319c72a57a6bf3e6ba24012148ebe9f01` | G101 + G100 change; last PASS of the old compute runner |
| `g99` | `d7bf91b8ff308e899bdf1b9c80d314568ce8cef8f683f5b2a4cdbbab538a8624` | G98 + G95 CX hold (DIAG); most GPU evidence ran here (`GPU.md`) |
| `g98` | `92be019d2577469b90509e15481c9c4848e219988d1d4aa98fe44618c4328fda` | rollback: G97 + 0019/0020 |
| `g97` | `568d0961c5ab3b7d2f1221407be02bf4c7da27f8fae3fccabc8d34c7dd39f9aa` | USB rollback; last one tested on the external ACN-5003 hub |
| `g89` | `f9bacaf9bec50d0e06f55993492d092324798b030ddd3406c6ce871b316ceff7` | rollback: first Mu XhciDxe |
| `g82` | `37bb72c3d45a283a7e92cbe7c884efd97a72b85df41369091a2cf93864af1fb8` | rollback: G80 rebuilt from the published series |
| `g80` | `bcd746f6fef8c2fd52873d12bcb408fb2c4625c0c9bcc5d078e483579c8b99b9` | first clean Wi-Fi recipe |
| `g65` | `67a1651d5eba5bd4cf06f077c62ea25ec3bd7122c0ff5741da8b024e091c6130` | BT recipe |
| `g59` | `27f02bc57331aabd83831379ddcb7195c107ed80ac6ff40de7b761ca36f03d71` | ADSP + battery recipe, no BT |
| `g48` | `d54d3751537fbcc07f9cfeaa69e9c225359cc6f5c805d188ef2eae9e884323fa` | rollback without ADSP |
| `g8b` | `51b1854c2d4007f8765e849346281b86bd16a09174904b93e245e1f9136fff23` | minimal recipe |

`Mu-garnet.img` = last build output; use numbered images. Trees: `sources/Mu-Silicium-v4.1` = G107 (= `uefi/`), `sources/g85-clean` = G109. Publishing with `uefi/export.sh` needs user approval.

## Working (OBSERVED 2026-12-22, G107)

- Windows 11 25H2 Pro `26200.6584` on the USB SSD is the main install; the 23H2 USB stick is the fallback, probably never the main one again (user, 2026-12-24). Never connect both.
- Touch, buttons, battery, Bluetooth and Wi-Fi: all 21 packages built from the public repo, removed and reinstalled in one run, 0 problem devices ([driver kit](DRIVER_KIT.md#verification-status)).
- SSH over Wi-Fi works on 25H2 (alias `garnet`).
- Owners: `WIN_BATTERY.md`, `ADSP_LOAD_PLAN.md`, `BT_HW_FACTS.md`, `WIFI_WCN399X_PLAN.md`, `MAC_AUTOSOURCE.md`.

## Next (one variable per boot; open work: Knowledge plans and todos)

1. **Now working on: making the display driver follow the Microsoft documentation, then loading it at boot.** 60, 90 and 120 Hz can be chosen in Windows and brightness works at each one (build 0.0.45.0, G109, 2026-12-25, checked by the user). Next build: a short list of corrections found by comparing the driver with the documentation and other ARM64 drivers; its full run makes it the stable one.
   Done: accelerated desktop. Display build 0.0.41.0 (2026-12-25, G109) is the stable one: full run PASS, monitor name (EDID), night light on the GPU, brightness from the Windows slider (`HW_TUNING.md`), panel off and on. After a restart BasicDisplay shows the screen until a package is installed again. State and limits: `GPU_WDDM.md`.
2. Display features (user order, 2026-12-24): colours and night light (done, build 38), brightness (done, build 41), 90/120 Hz (done, build 45, full run pending). Then, by phases: driver loaded at boot, scaled resolutions, OpenGL and D3D12 for every program, picture without the copy, idle power, GPU clocks, finer preemption, x64/x86 programs, HDR.
3. Later (user): recover more hidden RAM (`HW_TUNING.md`).
4. Optional: remaining USB MINORs (`USB_HOST_UEFI.md` Open), performance tweaks (`collect/offtopic/README.md`).

Parked by the user (2026-12-23): tiny11, expected to work, not booted ([check](informes/WIN_VERSIONS.md#tiny11-offline-check)).

## Decisions

Stock-like UFS only for the audited UEFI PIL route (no Android partition/GPT/RPMB/NV writes; LOGFS checked once); Android read-only (no qfprom); Windows edits only from running Windows; test-signing ON; no restore points; hibernation and automatic sleep stay off for good on 25H2 (user, 2026-12-23; applied and kept after a restart, OBSERVED 2026-12-24); one variable per image; DIAG pauses only when approved; dumps private (0700). GPU (2026-12-09): future driver may program GPU-local RSCC 0x3d50000/PDC 0x0b270000; APPS RPMh TCS remains forbidden (`GPU.md`).

Before any public copy: `PUBLISH_PLAN.md`.
