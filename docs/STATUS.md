# Garnet · 2026-12-29

Goal: Windows 11 ARM64 fully usable on garnet, booted from USB without touching Android: stable and fast first, then every peripheral including the GPU, then publish.

## Now working on: WDDM as a normal Windows display driver (G112)

**Stable 0.0.102.0** ([hardware VSync](informes/GPU_DISPLAY.md#display-hardware)), boot image G112. Next: performance under load (cpu case solved in 0.0.103.0, Testing; memory case open), then prove the GPU power cut of 0.0.108.0. See Knowledge → GPU → Continue. Parked: x64/x86 GPU, blank Remote Desktop (`dwm.exe` exits; cause UNKNOWN). Direct3D stays at 11_0. [APIs](informes/GPU_UMD.md) · [Recovery](informes/GPU_WDDM.md) · [Display](informes/GPU_DISPLAY.md) · [Map](INDEX.md).

| Display | Evidence (G109, from 0.0.100.0 G112; 2026-12-25 to 28) |
|---|---|
| Stable 0.0.102.0 | **Hardware VSync** with G112 (timer on G109): 34,836 interrupts in 34,836 refreshes, 0 to 2 refreshes lost at rest. Rates, sizes, standby and full run PASS, WHEA 0. Stable by decision of the user; loading by itself at a cold boot and hours of use not seen yet. |
| Testing 0.0.103.0 | GPU job thread at high priority: with busy processors as smooth as at rest. QUICK PASS, no full run. |
| Testing 0.0.104.0 | [GPU bus level 4](informes/GPU_POWER.md), one attended test: copies no faster. On the phone, stopped; do not start it. |
| Testing 0.0.108.0 | [GPU power cut without the GMU](informes/GPU_POWER.md), needed before a higher clock. PC and review PASS, never installed. Next free build: 0.0.109.0. |
| Rollback 0.0.95.0 | No copy at native size. Full run and cold boot at 120 Hz PASS. Night light does nothing (parked). |
| Rollback 0.0.90.0 | Copies every picture. Full run and cold boot at 120 Hz PASS. |
| Testing 0.0.91.0 | [IFPC A](informes/GPU_POWER.md) on 0.0.90.0; never installed, deferred. |
| Rollback 0.0.87.0 | OpenGL 4.6, GPU timestamps, small dump diagnostics. Full run PASS; cold boot waived for this version only. |
| Rollback 0.0.83.0 | Shader branch fix, D3D12 `ExecuteIndirect`, reset clears faults at any address. Full run and cold boot PASS. |
| Rollback 0.0.78.0 | New Direct3D 12 driver and the fix of the GPU reset below. Full run and cold boot PASS. |
| Rollback 0.0.74.0 | First Direct3D 12 driver. Full run PASS; cold boot with one GPU reset 77 s after the start ([hazard](informes/GPU_DISPLAY.md#contracts-with-windows)). |
| Rollback 0.0.73.0 | One composition per refresh. Full run and cold boot PASS. |
| Rollback 0.0.71.0 | Two display buffers. Full run and boot PASS. |
| Rollback 0.0.70.0 | Single display target; temperature and shader cache. |
| Rollback 0.0.62.0 | No temperature or shader cache; can fail to start at a busy boot (code 43): restart ([hazards](informes/GPU_WDDM.md#hazards)) |
| Older rollback 0.0.52.0 | Native size only, no system OpenGL or Vulkan; read faults after a mode change |

If a build stops Windows at boot: start G108 (no `GRNT0710`), set the service `garnetwddm` Start=4 or remove the package.

## Images on disk (`sources/Mu-Silicium-v4.1/`; boot with `fastboot boot Mu-garnet-gNN.img`, does not persist)

| Image | SHA-256 | Role |
|---|---|---|
| `g107` | `cdaece77c10529562420a0c1c786fe3bb2ed011cc8594df76ce520d3c77319dd` | **public recipe**, PASS on 23H2 and 25H2 (`USB_HOST_UEFI.md`) |
| `g108` | `76d1f4ba38252a43a52e71f3973a29b341fbcbc02b4cbf1fd000611baa1f7ef9` | **KMDF tests** (DIAG): G102 + USB fixes of G107; Windows PASS; KMDF GPU driver, Vulkan and Direct3D 11 app PASS (2026-12-23) |
| `g109` | `6fcbb485ba133538dcffaae175ede93138cdb83db6795e72d0dc82ff1ebbe0c2` | G108 + ACPI device `GRNT0710`; for rollback drivers and if G112 fails; render-only rollback 21 |
| `g112` | `1ef4ff2785f997f2662c45c37cac98092f0df0e0941b1f3dd11fbf276ee7162f` | **normal use**: G109 with the display interrupt (line 115) instead of the GPU line 332; needs 0.0.100.0 or later, older drivers: G109 |
| `g48` | `d54d3751537fbcc07f9cfeaa69e9c225359cc6f5c805d188ef2eae9e884323fa` | rollback without ADSP, when Windows does not start because of the battery drivers (`WIN_BATTERY.md`) |

`Mu-garnet.img` = last build output; use numbered images. Trees: `sources/Mu-Silicium-v4.1` = G107 (= `uefi/`), `sources/g109-clean` = G109, never written: each image is built in its own copy with `patches/image.sh`. `sources/g85-clean` is only the empty mount point of `image.sh`: keep it. Publishing with `uefi/export.sh` needs user approval.

## Working (OBSERVED 2026-12-22, G107)

- Windows 11 25H2 Pro `26200.6584` on the USB SSD is the main install; the 23H2 USB stick is the fallback, probably never the main one again (user, 2026-12-24). Never connect both.
- Touch, buttons, battery, Bluetooth, Wi-Fi and SSH (alias `garnet`): all 21 packages built from the public repo, removed and reinstalled in one run, 0 problem devices ([driver kit](DRIVER_KIT.md#verification-status)).
- Owners: `WIN_BATTERY.md`, `ADSP_LOAD_PLAN.md`, `BT_HW_FACTS.md`, `WIFI_WCN399X_PLAN.md`, `MAC_AUTOSOURCE.md`.

Parked by user: tiny11, [offline check only](informes/WIN_VERSIONS.md#tiny11-offline-check). See [roadmap](ROADMAP.md) and [publication gates](PUBLISH_PLAN.md).
