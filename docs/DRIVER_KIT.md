# Qualcomm driver kit

The experimental kit stages drivers from pinned upstream sources and applies declarative INF edits. It does not ship Qualcomm binaries or firmware. **Do not deploy:** the active GLINK replacement and its recovery are not implemented by the installer; other package installation and rollback are not fully validated.

## Requirements

- Linux: Python 3, `cabextract`, `adb` (Android platform-tools); network access for pinned downloads.
- Windows: Windows 11 ARM64, elevated 64-bit PowerShell, test-signing enabled, and a certificate you control. Keep the private key private. The installer signs staged SYS/catalog files with your certificate.

Create and trust a local test certificate in elevated PowerShell (use your own name):

```powershell
$cert = New-SelfSignedCertificate -Type CodeSigningCert -Subject 'CN=Garnet Local Test' -CertStoreLocation Cert:\LocalMachine\My
Export-Certificate -Cert $cert -FilePath "$env:TEMP\garnet-test.cer"
Import-Certificate -FilePath "$env:TEMP\garnet-test.cer" -CertStoreLocation Cert:\LocalMachine\Root
Import-Certificate -FilePath "$env:TEMP\garnet-test.cer" -CertStoreLocation Cert:\LocalMachine\TrustedPublisher
$cert.Thumbprint
```

Enable test-signing separately, then reboot:

```powershell
bcdedit /set testsigning on
```

## Build and install

1. On Linux, optionally copy `tools/local.env.example` to `tools/local.env` and set `GARNET_WLAN_MAC` / `GARNET_BT_MAC`. Empty values leave the packages generic and use random-address behavior where supported.
2. Obtain firmware from your own phone using read-only ADB, for example:

   ```sh
   adb -s "$GARNET_ADB_SERIAL" pull /vendor/firmware/adrastea/bd_n16g.bin /tmp/bd_n16g.bin
   ```

   Adjust source paths to the files present on your phone; `adb pull` is read-only. Prepare a directory containing `bd_n16g.bin` (or `bdwlan.bin`) and Bluetooth `crnv32.bin` plus `crnv32u.bin`, then pass it with `--firmware-dir`. Do not use files from another device.
3. Build from the repository root:

   ```sh
   python3 tools/qc-drivers/build.py --firmware-dir /path/to/firmware --out-dir /path/to/qc-output
   ```

   Output is grouped under package directories. `--package NAME` builds one package; run `--help` for names and verification options.
4. Installation is blocked for the default package set until GLINK recovery and deployment are implemented and tested. The following commands are retained as a future preview, not deployment instructions. In elevated PowerShell:

   ```powershell
   .\install-drivers.ps1 -KitDir C:\path\to\qc-output -CertThumbprint YOUR_THUMBPRINT -WhatIf
   ```

   The installer requires exactly one of `-CertThumbprint` or `-PfxPath`; its rollback is incomplete for PnP packages and must not be relied on.

## Active GLINK caveat

OBSERVED: oem14 binds the original Microsoft-signed 8280 INF/CAT, but its service ImagePath SYS is **mutex-patched G7**, not the original 8280 SYS. The kit stages both the intact 8280 CAB files and unsigned patched G7 separately. The CAT does **not** authenticate the G7 replacement. Do not sign or alter the original 8280 INF/CAT/SYS, and do not install the intact CAB as a substitute for the active configuration.

Reproduction also needs the Garnet GLINK registry profile, WPSS SMP2P tuple, `GarnetGlinkBootFix` startup task, and the separate `GarnetGlink7280Rescue` rollback task with its verified original G8 backup. See [battery setup](informes/WIN_BATTERY.md), [WPSS SMP2P](informes/WIFI_SMP2P_PROBE.md), and `tools/win/install_qcglink7280_boot.ps1`. The latter is a maintainer-specific historical script, not a generic installer. Do not run `Set-GarnetGlinkStage1.ps1` unchanged on the active configuration: it resets the SMP2P count to one. Task installation and rollback are not yet integrated or validated.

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
- Missing WLAN/BT firmware: check the required filenames above and use files extracted read-only from this phone.
- MAC validation error: use a six-byte unicast MAC, or leave the variable blank.
- Signing/install errors: verify test-signing, certificate trust/private-key access, elevation, and ARM64 Windows. `-WhatIf` previews actions but cannot validate signatures or device behavior.

Status: IPC router reference confirmed against the active device. Active GLINK INF/CAT match the CAB, but the captured active signed SYS was not retained locally; full active-SYS content verification remains pending. File comparison is not operational validation.
