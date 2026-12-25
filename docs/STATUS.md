# Status (2026-12-25) — G107 + Windows 11 25H2 on a USB SSD, every project driver working

Goal: Windows 11 ARM64 fully usable on garnet, booted from USB without touching Android: stable and fast first, then every peripheral including the GPU, then publish.

Log: `the per-boot image history` (authoritative per-image hashes/commands). Owners: `docs/INDEX.md`.

## Images on disk (`sources/Mu-Silicium-v4.1/`; boot with `fastboot boot Mu-garnet-gNN.img`, does not persist)

| Image | SHA-256 | Role |
|---|---|---|
| `g107` | `cdaece77c10529562420a0c1c786fe3bb2ed011cc8594df76ce520d3c77319dd` | **public recipe**, PASS on 23H2 and 25H2 (`USB_HOST_UEFI.md`) |
| `g108` | `76d1f4ba38252a43a52e71f3973a29b341fbcbc02b4cbf1fd000611baa1f7ef9` | **GPU line** (DIAG): G102 + USB fixes of G107; Windows PASS; KMDF GPU driver, Vulkan and Direct3D 11 app PASS (2026-12-23) |
| `g109` | `6fcbb485ba133538dcffaae175ede93138cdb83db6795e72d0dc82ff1ebbe0c2` | **WDDM trial**: G108 + ACPI device `GRNT0710`; render-only driver PASS build 21; display driver full run PASS build 41, 90/120 Hz build 45 (2026-12-25) |
| `g48` | `d54d3751537fbcc07f9cfeaa69e9c225359cc6f5c805d188ef2eae9e884323fa` | rollback without ADSP, when Windows does not start because of the battery drivers (`WIN_BATTERY.md`) |

`Mu-garnet.img` = last build output; use numbered images. Trees: `sources/Mu-Silicium-v4.1` = G107 (= `uefi/`), `sources/g85-clean` = G109. Publishing with `uefi/export.sh` needs user approval.

## Working (OBSERVED 2026-12-22, G107)

- Windows 11 25H2 Pro `26200.6584` on the USB SSD is the main install; the 23H2 USB stick is the fallback, probably never the main one again (user, 2026-12-24). Never connect both.
- Touch, buttons, battery, Bluetooth and Wi-Fi: all 21 packages built from the public repo, removed and reinstalled in one run, 0 problem devices ([driver kit](DRIVER_KIT.md#verification-status)).
- SSH over Wi-Fi works on 25H2 (alias `garnet`).
- Owners: `WIN_BATTERY.md`, `ADSP_LOAD_PLAN.md`, `BT_HW_FACTS.md`, `WIFI_WCN399X_PLAN.md`, `MAC_AUTOSOURCE.md`.

## Next (one variable per boot; open work: Knowledge plans and todos)

1. **Now working on: making the display driver follow the Microsoft documentation, then loading it at boot.** 60, 90 and 120 Hz can be chosen in Windows and brightness works at each one (build 0.0.45.0, G109, 2026-12-25, checked by the user). Next build: a short list of corrections found by comparing the driver with the documentation and other ARM64 drivers; its full run makes it the stable one.
   Stable: display build 0.0.41.0 (2026-12-25, G109), full run PASS: accelerated desktop, night light, brightness. After a restart BasicDisplay shows the screen until a package is installed again. State and limits: `GPU_WDDM.md`.
2. Then, by phases (order approved by the user, 2026-12-25): driver loaded at boot, scaled resolutions, OpenGL and D3D12 for every program, picture without the copy, idle power, GPU clocks, finer preemption, x64/x86 programs, HDR.
3. Later (user): recover more hidden RAM (`HW_TUNING.md`).
4. Optional: remaining USB MINORs (`USB_HOST_UEFI.md` Open), performance tweaks (`collect/offtopic/README.md`).

Parked by the user (2026-12-23): tiny11, expected to work, not booted ([check](informes/WIN_VERSIONS.md#tiny11-offline-check)).

## Decisions

Stock-like UFS only for the audited UEFI PIL route (no Android partition/GPT/RPMB/NV writes; LOGFS checked once); Android read-only (no qfprom); Windows edits only from running Windows; test-signing ON; no restore points; hibernation and automatic sleep stay off for good on 25H2 (user, 2026-12-23; applied and kept after a restart, OBSERVED 2026-12-24); one variable per image; DIAG pauses only when approved; dumps private (0700). GPU (2026-12-09): future driver may program GPU-local RSCC 0x3d50000/PDC 0x0b270000; APPS RPMh TCS remains forbidden (`GPU.md`).

Before any public copy: `PUBLISH_PLAN.md`.
