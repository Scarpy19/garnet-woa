# Driver kit

Technical reference. **To install the drivers, follow [INSTALL.md](INSTALL.md).**
The kit downloads pinned Qualcomm packages, applies declarative edits and builds the project's own drivers. It does not ship Qualcomm binaries or firmware.

| Script | What it does |
|---|---|
| `tools/pc/make_driver_folder.sh OUT` | Everything on Linux: reads the phone's data, prepares the toolchain, builds the kit, collects the Windows scripts |
| `tools/qc-drivers/build.py` | Builds the kit only (`--package NAME`, `--help`) |
| `tools/win/DRIVERS.cmd` | Everything on Windows: certificate, all drivers, check after the restart |
| `tools/win/REMOVE_DRIVERS.cmd` | Removes all of it: disables the drivers, and deletes them after a restart (`-List` on the `.ps1` only shows them) |
| `tools/win/install-drivers.ps1` | Signs and installs packages only |

## Signing

- Test-signing must be ON and Secure Boot off. Every SYS and catalog the project signs is test-signed; Windows trusts it only on a machine that has imported your certificate.
- Use your own certificate. `CN=GARNET TEST SIGNING 2020` in driver READMEs and `tools/win/` scripts is the maintainer's certificate; it is not distributed. Substitute your own thumbprint.
- `.cer` = public certificate only. Import it into `LocalMachine\Root` and `LocalMachine\TrustedPublisher`; it can be shared.
- `.pfx` (or `.key`/`.pem`) = private key. Never commit, publish or share it, and never put its password in scripts, docs, command lines or shell history. `.gitignore` excludes `*.cer`, `*.pfx`, `*.key`, `*.pem`. `-PfxPath` asks for the password interactively.
- `DRIVERS.cmd` creates the certificate on the phone and trusts it, so no private key leaves it. It is valid 2020–2040 because the phone clock can start in 2024.
- Catalogs: the installer builds them with `New-FileCatalog -CatalogVersion 2.0` (`Inf2Cat.exe` if present) and signs each SYS and the `.cat`. A `New-FileCatalog` catalog is a generic file catalog, not an `Inf2Cat` driver catalog: [catalog acceptance](../drivers/minipep/INSTALL.md#catalog-acceptance).
- Qualcomm packages: patched SYS/INF are rebuilt by each user and signed with that user's certificate on their own Windows; nothing patched is redistributed ([ADR 0003](adr/0003-reproducible-driver-kit.md)). Unmodified packages keep their Microsoft signature.

## Phone data

`make_driver_folder.sh` keeps these in `~/garnet-phone-data` and reuses them. No root: OBSERVED 2026-12-22 as the plain ADB shell user, same values as with root. Never use another phone's.

| File | Source | Used for |
|---|---|---|
| `bd_n16g.bin` | Xiaomi's official fastboot ROM (`NON-HLOS.bin`, `image/adrastea/bd_*.bin`), pinned by hash | Wi-Fi board data. Regional models use different files (`bd_n16g` = global, the only one tested in Windows); the Android log names the right one. Always saved as `bd_n16g.bin` |
| `wifi_mac.txt` | `dumpsys wifi`, factory address | Wi-Fi address |
| `bt_mac.txt` | `settings get secure bluetooth_address` | Bluetooth address |

**ROM dependent.** OBSERVED only on one phone with a custom ROM based on global HyperOS `OS3.0.304.0`, where root was available but not used. Another ROM, stock included, may hide the log or the addresses, or report another device name. Then create the files yourself in `~/garnet-phone-data` and run the script again; with all three present it does not touch the phone:

- `wifi_mac.txt`, `bt_mac.txt`: one line, `XX:XX:XX:XX:XX:XX`, from **Settings → About phone → Status**. Use the device's address, not the random one shown for a Wi-Fi network.
- `bd_n16g.bin`: the `image/adrastea/bd_*.bin` for your model, from `NON-HLOS.bin` in the official ROM (7-Zip opens it). Which letter belongs to which region is UNKNOWN beyond `g` = global.

On the phone the board file is `/vendor/firmware_mnt/image/adrastea/`, readable only with root. [`provision_macs.py`](informes/MAC_AUTOSOURCE.md) reads the addresses with root.

Bluetooth firmware and NVM come from the pinned CAB. Do not replace them with Android's `crnv32*.bin`: the radio goes to [Error](informes/BT_HW_FACTS.md#known-failure-modes).

Running `build.py` by hand: pass the addresses as `GARNET_WLAN_MAC` / `GARNET_BT_MAC` and the board file with `--firmware-dir`. Without addresses no Wi-Fi MAC file is written and Bluetooth keeps Qualcomm's placeholder, the same on every phone.

## Find a bad driver

On a freshly written SSD, in an administrator terminal in the stick's folder:

```powershell
.\DRIVERS.cmd -ByGroup
```

It installs one group per run: touch, buttons, battery, Bluetooth, Wi-Fi. Restart and run it again after each one; it checks the last group before installing the next.

## qcpmic and qcipcc

Each is a complete package: the stock INF with a higher version plus the patched SYS, signed and installed like the others. The unpatched SYS is never installed (never start the unpatched qcipcc: [patch notes](../drivers/qcipcc-patch/README.md)).

- Not chosen: stock package first, then replace its SYS — the stock boot driver can start unpatched.

## Unmodified packages

The kit also fetches these and the installer adds them as published (Microsoft-signed, no re-signing), in dependency order. Sources and evidence: [provenance](informes/QC_DRIVER_PROVENANCE.md#unmodified-packages-stock-in-sourcesjson).

| Use | Package |
|---|---|
| GPIO | `qcgpio7280` |
| SPMI | `qcspmi8380` |
| PMIC GPIO (buttons) | `qcpmicgpio7280` |
| GPI DMA | `qcgpi7280` |
| SPI (touch) | `qcspi8380` |
| UART (Bluetooth) | `qcuart7180` |
| Battery: reset/PDR | `qcrpen` |
| Battery: PMIC GLINK | `qcpmicglink8280` |
| Battery: miniclass | `qcbattminiclass8280` |
| Bluetooth registry | `qcbtaddvscregistry7180` |

SPI also needs the project's [miniPEP driver](../drivers/minipep/INSTALL.md); the kit builds it and the touch driver from `drivers/`, and installs miniPEP before `qcspi8380`. Battery checks: [battery setup](informes/WIN_BATTERY.md). Do not install the `qcsubsys8280` / ADSP packages.

## Wi-Fi extras

`qcwlan7180` carries the three required adapter values in its INF ([Wi-Fi recipe](informes/WIFI_WCN399X_PLAN.md)). `amssstats` installs the `GarnetAmssStats` driver. If `GARNET_WLAN_MAC` was set at build time, the installer writes the MAC file where the driver reads it. If the driver has not created that folder yet, `DRIVERS.cmd` writes it on its next run and asks for one more restart.

## GLINK

`qcglink7280` is the mutex-patched G7 SYS with an edited INF carrying the registry profile and WPSS SMP2P tuple ([battery setup](informes/WIN_BATTERY.md), [WPSS SMP2P](informes/WIFI_SMP2P_PROBE.md)). The installer force-binds it to `ACPI\QCOM0684`, because a Microsoft-signed `qcglink8280` would otherwise outrank it, and deletes the previously bound package only after confirming the new binding. Do not run `Set-GarnetGlinkStage1.ps1` afterwards: it resets the SMP2P count to one.

## Rollback

`install-drivers.ps1 -Rollback` is partial: it restores the previous AMSSStats driver and MAC file and, if one was saved, force-binds the previous GLINK package. It does not remove other PnP packages. Untested on-device.

## Manual source downloads

These are pinned upstream source links, not endorsements of alternate versions. Hashes and package provenance: [`tools/qc-drivers/sources.json`](../tools/qc-drivers/sources.json) and [`docs/informes/QC_DRIVER_PROVENANCE.md`](informes/QC_DRIVER_PROVENANCE.md).

| Package | Pinned download |
|---|---|
| qcpmic | [7280 qcpmic CAB](https://raw.githubusercontent.com/WOA-Project/Qualcomm-Reference-Drivers/ad6e472836d40d6ba81855e57bbd3c7c0522735f/7280_WINDOWS_CLS/200.0.15.0/qcpmic7280.cab) |
| qcipcc | [8280 QRD qcipcc CAB](https://raw.githubusercontent.com/WOA-Project/Qualcomm-Reference-Drivers/ad6e472836d40d6ba81855e57bbd3c7c0522735f/8280_QRD/200.0.68.0/qcipcc8280.cab); [Microsoft Surface Pro 9 5G MSI fallback](https://download.microsoft.com/download/9ba185b4-fd54-44da-9c54-adb8b2bc6c09/SurfacePro9-5G_Win11_22631_26.062.19189.0.msi) is a different, non-interchangeable version. |
| qcglink8280 | [8280 GLINK CAB](https://raw.githubusercontent.com/WOA-Project/Qualcomm-Reference-Drivers/ad6e472836d40d6ba81855e57bbd3c7c0522735f/8280_QRD/200.0.68.0/qcglink8280.cab); [G7 SYS for mutex patch](https://raw.githubusercontent.com/Project-Aloha/windows_silicon_qcom_yupik/7fb2696f2337d3fa49a6bfd1adc526aa4cc2ebd4/Drivers/SOC/Buses/GLINK/qcglink7280.sys) |
| qcsubsys7280 | [7280 qcsubsys CAB](https://raw.githubusercontent.com/WOA-Project/Qualcomm-Reference-Drivers/ad6e472836d40d6ba81855e57bbd3c7c0522735f/7280_WINDOWS_CLS/200.0.15.0/qcsubsys7280.cab) |
| qcpdsr | [7280 qcpdsr CAB](https://raw.githubusercontent.com/WOA-Project/Qualcomm-Reference-Drivers/ad6e472836d40d6ba81855e57bbd3c7c0522735f/7280_WINDOWS_CLS/200.0.15.0/qcpdsr.cab) |
| qcipcrouter7280 | [7280 IPC router CAB](https://raw.githubusercontent.com/WOA-Project/Qualcomm-Reference-Drivers/ad6e472836d40d6ba81855e57bbd3c7c0522735f/7280_WINDOWS_CLS/200.0.15.0/qcipcrouter7280.cab) |
| qcwlan7180 | [7180 WLAN CAB](https://raw.githubusercontent.com/WOA-Project/Qualcomm-Reference-Drivers/ad6e472836d40d6ba81855e57bbd3c7c0522735f/7180_CLS/200.0.32.0/qcwlan7180.cab) |
| qcbt7180 | [7180 Bluetooth UART CAB](https://raw.githubusercontent.com/WOA-Project/Qualcomm-Reference-Drivers/ad6e472836d40d6ba81855e57bbd3c7c0522735f/7180_CLS/200.0.32.0/qcbtfmuart7180.cab) |

The required WLAN extension/BDF and subsystem WPSS resource CABs are also listed in `sources.json`; the builder fetches and verifies them. Do not substitute files merely because they have the same package name.

## Troubleshooting

- `cabextract` missing: install it through your Linux distribution's package manager.
- Hash mismatch: remove the affected file under `tools/qc-drivers/cache/` and retry; do not bypass verification or use a modified source.
- Missing WLAN firmware: `--firmware-dir` must hold your phone's `bd_n16g.bin`.
- MAC validation error: use a six-byte unicast MAC, or leave the variable blank.
- Signing/install errors: verify test-signing, certificate trust/private-key access, elevation, and ARM64 Windows. `-WhatIf` previews actions but cannot validate signatures or device behavior.

## Verification status

- OBSERVED: kit outputs match the maintainer's reference files (GLINK: signed active SYS equals the generated one excluding signature/checksum; registry DWORDs match). The optional WLAN MAC file is not covered.
- OBSERVED (2026-12-10): the GLINK package works on-device over two boots (battery, Wi-Fi, Bluetooth, `qcipcc`; no bugchecks). It was installed with the same force-bind method, not through `install-drivers.ps1`.
- OBSERVED (2026-12-22, fresh 25H2 `26200.6584`, G107): all 21 packages installed with `DRIVERS.cmd`, one group per boot; every device Code 0, no crash; the user confirmed touch, buttons, battery, Bluetooth and Wi-Fi.
- OBSERVED (2026-12-22, same install): `REMOVE_DRIVERS.cmd` removed all of it in two runs, then `DRIVERS.cmd` installed all 21 packages in one run (62 s, one restart): no problem devices, no crash, user confirmed everything works.
- UNKNOWN: one run on a freshly written SSD, 23H2 with this installer, `install-drivers.ps1 -Rollback`.
