# Garnet · 2026-12-28

Goal: Windows 11 ARM64 fully usable on garnet, booted from USB without touching Android: stable and fast first, then every peripheral including the GPU, then publish.

## Now working on: WDDM as a normal Windows display driver (G112)

**Stable 0.0.102.0** ([hardware VSync](informes/GPU_DISPLAY.md#display-hardware)), boot image G112. Next: performance under load (cpu case solved in 0.0.103.0, Testing; memory case open). See Knowledge → GPU → Continue. Parked: x64/x86 GPU, blank Remote Desktop (`dwm.exe` exits; cause UNKNOWN). Direct3D stays at 11_0. [APIs](informes/GPU_UMD.md) · [Recovery](informes/GPU_WDDM.md) · [Display](informes/GPU_DISPLAY.md) · [Map](INDEX.md).

| Display | Evidence (G109, from 0.0.100.0 G112; 2026-12-25 to 28) |
|---|---|
| Stable 0.0.102.0 | **Hardware VSync** with image G112: one interrupt per refresh (34,836 of 34,836), refreshes lost at rest from 166 to 301 per 100 s to 0 to 2 per 92 s. Display thread at high priority. On G109 the same driver uses the timer. Rates, sizes and three standbys PASS, full run ALL PASS, WHEA 0. Stable by decision of the user before a cold boot that loads it by itself; hours of use not covered. Next free build: 0.0.105.0. |
| Rollback 0.0.95.0 | dwm's pictures live in three buffers of the driver and go to the screen without a copy. Full run ALL PASS, cold boot PASS at 120 Hz, WHEA 0, crashes 0. Screen off and on with the button PASS (up to 36 s). Night light does nothing (parked). |
| Rollback 0.0.90.0 | Copies every picture. Full run ALL PASS, cold boot PASS at 120 Hz. Both previous-boot logs verified byte for byte. |
| Testing 0.0.91.0 | [IFPC A](informes/GPU_POWER.md) on 0.0.90.0. PC checks only; never installed. Deferred. |
| Rollback 0.0.87.0 | Full run ALL PASS live. Small dump diagnostics, border colours, fp16 fixes, GPU timestamps and OpenGL 4.6. Cold boot waived for this version only. |
| Rollback 0.0.83.0 | Turnip a7xx gen1 scalar predicates off (5/5 CTS failures → 0), D3D12 `ExecuteIndirect` and all view instancing, reset clears faults at any address (0x116 in 0.0.79.0), Vulkan hang notice at 2.5 s. Full ALL PASS, cold boot without reset. |
| Rollback 0.0.78.0 | 0.0.74.0 plus Mesa's Direct3D settings, the new Direct3D 12 driver and the fix of the GPU reset below. Full run ALL PASS, cold boot PASS. |
| Rollback 0.0.74.0 | 0.0.73.0 plus the Direct3D 12 driver. Full run ALL PASS live. Cold boot: loads by itself, WHEA 0, one GPU reset 77 s after the start ([hazard](informes/GPU_DISPLAY.md#contracts-with-windows)). |
| Rollback 0.0.73.0 | 0.0.71.0 plus one composition per refresh at 60/90/120 Hz (before: every second one). Full run ALL PASS, live stop/start PASS, cold boot PASS. Windows hears of a picture one refresh before it shows. |
| Rollback 0.0.71.0 | Boot and live stop/start PASS; full run ALL PASS. The GPU copies into alternating display buffers with the firmware picture as fallback. Accelerated desktop at 60/90/120 Hz and three sizes (1220x2712, 1080x2400, 720x1600), brightness, Direct3D 11_0, OpenGL, Vulkan, GPU temperature and shader cache. Transient drawing failures while hidden during mode changes. A brief monitor power cycle recovered; prolonged standby remains unqualified. |
| Rollback 0.0.70.0 | Previous stable build with a single display target. Same graphics APIs, temperature and shader cache. |
| Rollback 0.0.62.0 | No GPU temperature or shader cache; it can fail to start at a busy boot (code 43, basic display): restart ([hazards](informes/GPU_WDDM.md#hazards)) |
| Older rollback 0.0.52.0 | Native size only, no system OpenGL or Vulkan; read faults after a mode change, dwm can crash at a driver stop |

If a build stops Windows at boot: start G108 (no `GRNT0710`), set the service `garnetwddm` Start=4 or remove the package.

## Images on disk (`sources/Mu-Silicium-v4.1/`; boot with `fastboot boot Mu-garnet-gNN.img`, does not persist)

| Image | SHA-256 | Role |
|---|---|---|
| `g107` | `cdaece77c10529562420a0c1c786fe3bb2ed011cc8594df76ce520d3c77319dd` | **public recipe**, PASS on 23H2 and 25H2 (`USB_HOST_UEFI.md`) |
| `g108` | `76d1f4ba38252a43a52e71f3973a29b341fbcbc02b4cbf1fd000611baa1f7ef9` | **KMDF tests** (DIAG): G102 + USB fixes of G107; Windows PASS; KMDF GPU driver, Vulkan and Direct3D 11 app PASS (2026-12-23) |
| `g109` | `6fcbb485ba133538dcffaae175ede93138cdb83db6795e72d0dc82ff1ebbe0c2` | G108 + ACPI device `GRNT0710`; for rollback drivers and if G112 fails; render-only rollback 21 |
| `g112` | `1ef4ff2785f997f2662c45c37cac98092f0df0e0941b1f3dd11fbf276ee7162f` | **normal use**: G109 with the display interrupt (line 115) instead of the GPU line 332; needs 0.0.100.0 or later, older drivers: G109 |
| `g111` | `000c00eeb8332e9b1678052d7826ad24e46585b3c335c2f63c14f03a270c7a24` | diagnosis only: G109 + one read of the display SMMU, PASS 2026-12-25; not needed for normal use |
| `g48` | `d54d3751537fbcc07f9cfeaa69e9c225359cc6f5c805d188ef2eae9e884323fa` | rollback without ADSP, when Windows does not start because of the battery drivers (`WIN_BATTERY.md`) |

`Mu-garnet.img` = last build output; use numbered images. Trees: `sources/Mu-Silicium-v4.1` = G107 (= `uefi/`), `sources/g109-clean` = G109, never written: each image is built in its own copy with `patches/image.sh`. `sources/g85-clean` holds G111, not a base. Publishing with `uefi/export.sh` needs user approval.

## Working (OBSERVED 2026-12-22, G107)

- Windows 11 25H2 Pro `26200.6584` on the USB SSD is the main install; the 23H2 USB stick is the fallback, probably never the main one again (user, 2026-12-24). Never connect both.
- Touch, buttons, battery, Bluetooth and Wi-Fi: all 21 packages built from the public repo, removed and reinstalled in one run, 0 problem devices ([driver kit](DRIVER_KIT.md#verification-status)).
- SSH over Wi-Fi works on 25H2 (alias `garnet`).
- Owners: `WIN_BATTERY.md`, `ADSP_LOAD_PLAN.md`, `BT_HW_FACTS.md`, `WIFI_WCN399X_PLAN.md`, `MAC_AUTOSOURCE.md`.

Parked by user: tiny11, [offline check only](informes/WIN_VERSIONS.md#tiny11-offline-check). See [roadmap](ROADMAP.md) and [publication gates](PUBLISH_PLAN.md).
