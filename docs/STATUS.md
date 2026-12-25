# Garnet · 2026-12-25

Goal: Windows 11 ARM64 fully usable on garnet, booted from USB without touching Android: stable and fast first, then every peripheral including the GPU, then publish.

## Now working on: WDDM display corrections (G109)

**Next: 0.0.46.0, planned only.** Start with finding 1 (`StopAndRelease`, TargetId, black frame and 60 Hz) in `collect/gpu/wddm/2026-12-25-wddm-docs/REVIEW.md`. Write the host test first. See Knowledge → GPU → Continue for commands and acceptance gates. [Kernel and recovery](informes/GPU_WDDM.md) · [Display](informes/GPU_DISPLAY.md) · [Map](INDEX.md).

| Display | Evidence (G109, 2026-12-25) |
|---|---|
| Stable 0.0.41.0 | Full run PASS; accelerated desktop, night light and brightness |
| Testing 0.0.45.0 | User check PASS at 60/90/120 Hz with brightness; original `HZSET FAIL`, tolerated read faults, no full run |

Last recorded restart 04:46 to Android. On the next Windows boot expect BasicDisplay (Start=4 by design). No automatic load yet.

## Images on disk (`sources/Mu-Silicium-v4.1/`; boot with `fastboot boot Mu-garnet-gNN.img`, does not persist)

| Image | SHA-256 | Role |
|---|---|---|
| `g107` | `cdaece77c10529562420a0c1c786fe3bb2ed011cc8594df76ce520d3c77319dd` | **public recipe**, PASS on 23H2 and 25H2 (`USB_HOST_UEFI.md`) |
| `g108` | `76d1f4ba38252a43a52e71f3973a29b341fbcbc02b4cbf1fd000611baa1f7ef9` | **KMDF tests** (DIAG): G102 + USB fixes of G107; Windows PASS; KMDF GPU driver, Vulkan and Direct3D 11 app PASS (2026-12-23) |
| `g109` | `6fcbb485ba133538dcffaae175ede93138cdb83db6795e72d0dc82ff1ebbe0c2` | **WDDM development**: G108 + ACPI device `GRNT0710`; render-only rollback 21; display versions above |
| `g48` | `d54d3751537fbcc07f9cfeaa69e9c225359cc6f5c805d188ef2eae9e884323fa` | rollback without ADSP, when Windows does not start because of the battery drivers (`WIN_BATTERY.md`) |

`Mu-garnet.img` = last build output; use numbered images. Trees: `sources/Mu-Silicium-v4.1` = G107 (= `uefi/`), `sources/g85-clean` = G109. Publishing with `uefi/export.sh` needs user approval.

## Working (OBSERVED 2026-12-22, G107)

- Windows 11 25H2 Pro `26200.6584` on the USB SSD is the main install; the 23H2 USB stick is the fallback, probably never the main one again (user, 2026-12-24). Never connect both.
- Touch, buttons, battery, Bluetooth and Wi-Fi: all 21 packages built from the public repo, removed and reinstalled in one run, 0 problem devices ([driver kit](DRIVER_KIT.md#verification-status)).
- SSH over Wi-Fi works on 25H2 (alias `garnet`).
- Owners: `WIN_BATTERY.md`, `ADSP_LOAD_PLAN.md`, `BT_HW_FACTS.md`, `WIFI_WCN399X_PLAN.md`, `MAC_AUTOSOURCE.md`.

Parked by user: tiny11, [offline check only](informes/WIN_VERSIONS.md#tiny11-offline-check). See [roadmap](ROADMAP.md) and [publication gates](PUBLISH_PLAN.md).
