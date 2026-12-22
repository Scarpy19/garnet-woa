# Qualcomm driver kit

The kit stages drivers from pinned upstream sources and applies declarative INF edits. It does not ship Qualcomm binaries or firmware. See [verification status](#verification-status).

## Requirements

- Linux: Python 3, `cabextract`, `adb` (Android platform-tools); network access for pinned downloads. Set up the [KMDF toolchain](informes/KMDF_TOOLCHAIN.md) first (clang-cl, lld-link): the full build includes the own `amssstats` driver and fails without it.
- Windows: Windows 11 ARM64, elevated 64-bit PowerShell, test-signing enabled, and a certificate you control. Keep the private key private. The installer signs staged SYS/catalog files with your certificate.

Create and trust your test certificate and enable test-signing using the
[miniPEP signing setup](../drivers/minipep/INSTALL.md). The kit accepts the
certificate thumbprint (`$cert.Thumbprint`) or a PFX. Rules: [Signing](#signing).

## Signing

- Test-signing must be ON and Secure Boot off. Every SYS and catalog the project signs is test-signed; Windows trusts it only on a machine that has imported your certificate.
- Use your own certificate. `CN=GARNET TEST SIGNING 2020` in driver READMEs and `tools/win/` scripts is the maintainer's certificate; it is not distributed. Substitute your own thumbprint.
- `.cer` = public certificate only. Import it into `LocalMachine\Root` and `LocalMachine\TrustedPublisher`; it can be shared.
- `.pfx` (or `.key`/`.pem`) = private key. Never commit, publish or share it, and never put its password in scripts, docs, command lines or shell history. `.gitignore` excludes `*.cer`, `*.pfx`, `*.key`, `*.pem`. `-PfxPath` asks for the password interactively.
- Linux-side signing (`drivers/ft3683touch/build.sh`, via `SIGN_PFX`/`SIGN_CER`/`SIGN_PFX_PASS`) needs a PFX of the same certificate. Either export it once on Windows (`Export-PfxCertificate -Cert $cert -FilePath C:\staging\garnet-test.pfx -Password (Read-Host -AsSecureString)`, copy it to a private `0600` file outside the repository, delete the staging copy) or create it with `openssl` ([toolchain](informes/KMDF_TOOLCHAIN.md#signing-works-locally)) and import it on Windows with `Import-PfxCertificate` into `LocalMachine\My` plus the `.cer` into Root/TrustedPublisher.
- Catalogs: the installer builds them with `New-FileCatalog -CatalogVersion 2.0` (`Inf2Cat.exe` if present) and signs each SYS and the `.cat`. A `New-FileCatalog` catalog is a generic file catalog, not an `Inf2Cat` driver catalog: [catalog acceptance](../drivers/minipep/INSTALL.md#catalog-acceptance).
- Qualcomm packages: patched SYS/INF are rebuilt by each user and signed with that user's certificate on their own Windows; nothing patched is redistributed ([ADR 0003](adr/0003-reproducible-driver-kit.md)). Unmodified packages keep their Microsoft signature.

## Build and install

1. On Linux, copy `tools/local.env.example` to `tools/local.env` and set `GARNET_WLAN_MAC` / `GARNET_BT_MAC` to your phone's addresses ([MAC notes](informes/MAC_AUTOSOURCE.md)). Without them no Wi-Fi MAC file is written and Bluetooth keeps Qualcomm's placeholder address, the same on every phone (the build warns).
2. Copy the Wi-Fi board file from your own phone, in Android, with read-only ADB:

   ```sh
   adb -s "$GARNET_ADB_SERIAL" pull /vendor/firmware/adrastea/bd_n16g.bin /path/to/firmware/
   ```

   Do not use a file from another device. Bluetooth needs nothing from the phone: its firmware and NVM come from the pinned CAB. Do not replace them with Android's `crnv32*.bin`: the radio goes to [Error](informes/BT_HW_FACTS.md#known-failure-modes).
3. Build from the repository root:

   ```sh
   python3 tools/qc-drivers/build.py --firmware-dir /path/to/firmware --out-dir /path/to/qc-output
   ```

   Output is grouped under package directories. `--package NAME` builds one package; run `--help` for names and verification options.
4. Copy the output directory, `tools/win/install-drivers.ps1`, `tools/win/Install-GarnetAmssStats.ps1` and `tools/win/Install-GarnetWlanMac.ps1` (same folder) to Windows. `New-FileCatalog` or `Inf2Cat.exe` must be available ([catalog caveat](#signing)). In elevated PowerShell, preview, install, then reboot:

   ```powershell
   .\install-drivers.ps1 -KitDir C:\path\to\qc-output -CertThumbprint YOUR_THUMBPRINT -WhatIf
   .\install-drivers.ps1 -KitDir C:\path\to\qc-output -CertThumbprint YOUR_THUMBPRINT
   ```

   Pass exactly one of `-CertThumbprint` (LocalMachine\My) or `-PfxPath`. `-Package NAME` limits the run.

## qcpmic and qcipcc

These two outputs are only the patched SYS: the installer signs it and overwrites the file of the already installed service. If a service is missing, the installer warns and skips it. Install the stock `qcpmic7280` package from its CAB first; for qcipcc follow [the patch notes](../drivers/qcipcc-patch/README.md) (never start the unpatched qcipcc). Then rerun with `-Package`.

## Unmodified packages

The kit also fetches these and the installer adds them as published (Microsoft-signed, no re-signing), in dependency order. Sources and evidence: [provenance](informes/QC_DRIVER_PROVENANCE.md#unmodified-packages-stock-in-sourcesjson). A fresh install of them through the script is untested.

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

SPI also needs the own [miniPEP driver](../drivers/minipep/INSTALL.md); it and the touch driver are built from `drivers/`, outside this kit. Battery checks: [battery setup](informes/WIN_BATTERY.md). Do not install the `qcsubsys8280` / ADSP packages.

## Wi-Fi extras

`qcwlan7180` carries the three required adapter values in its INF ([Wi-Fi recipe](informes/WIFI_WCN399X_PLAN.md)). `amssstats` installs the `GarnetAmssStats` driver. If `GARNET_WLAN_MAC` was set at build time, the installer writes the MAC file where the driver reads it; on a fresh install it may ask for one reboot and a rerun of `Install-GarnetWlanMac.ps1`.

## GLINK

`qcglink7280` is the mutex-patched G7 SYS with an edited INF carrying the registry profile and WPSS SMP2P tuple ([battery setup](informes/WIN_BATTERY.md), [WPSS SMP2P](informes/WIFI_SMP2P_PROBE.md)). The installer force-binds it to `ACPI\QCOM0684`, because a Microsoft-signed `qcglink8280` would otherwise outrank it, and deletes the previously bound package only after confirming the new binding. Do not run `Set-GarnetGlinkStage1.ps1` afterwards: it resets the SMP2P count to one.

## Rollback

`-Rollback` is partial: it restores the `qcipcc` / `qcpmic` boot SYS files, the previous AMSSStats driver and MAC file and, if one was saved, force-binds the previous GLINK package. It does not remove other PnP packages. Untested on-device.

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
- UNKNOWN: a full fresh install through `install-drivers.ps1` has not been run end-to-end; nor has its rollback.
