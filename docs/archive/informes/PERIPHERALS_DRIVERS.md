# Peripheral feasibility and driver candidates

Current status is owned by [STATUS.md](../../STATUS.md); this is an offline reference, not an install plan.

## Hardware/donor reference (OBSERVED)
- lisa donor IDs: PEP0 `QCOM0A17`, GLINK `QCOM0A84`, PMIC GLINK `QCOM0A8E`, PMIC apps `QCOM0A2C`, PM01 `QCOM0A2D`, GIO0 `QCOM0A0C`, SPI SP14 `QCOM0A0E`. Donor touch is `GDGT9897`, `SpiSerialBusV2`, 6 MHz; it is not current garnet ACPI.
- Garnet source DTS touch child is `spi@a8c000`, IRQ `0x164`→GSIV388, 12 MHz, reset GPIO96, IRQ GPIO98 (`garnet.dts:16090`). Deployed TCH0 is V1 `SpiSerialBus` at 12 MHz (`DSDT.usb5.dsl:371-390`); active clock is 19.2 MHz per STATUS. **UNVERIFIED:** no public ARM64 Goodix/FocalTech driver was found; that was an offline inventory only (2026-11-28 verification (docs/archive/2026-11-28-topic-merge.tar.xz)).
- Audio: owner [AUDIO.md](AUDIO.md). Wi-Fi/BT: owner [WIFI_BT.md](WIFI_BT.md). GPU: owner [GPU.md](../../informes/GPU.md).
- Battery: DONE via UEFI ADSP + PMIC GLINK (`WIN_BATTERY.md`). Wi-Fi/BT (WPSS/icnss, BT UART), GPU: static studies done, owners above; do not infer function from a loaded driver.

## Qualcomm packages (OBSERVED)
- Best donor family is SC7280/SM7325, reference only: `Project-Aloha/windows_silicon_qcom_yupik@7fb2696f...`; `WOA-Project/Qualcomm-Reference-Drivers@ad6e4728...`, `7280_WINDOWS_CLS/200.0.15.0`. They are not SM7435 evidence.
- `downloads/qcom_drivers_2026-11-25/` (0700) selected CAB sizes: `QcXhciFilter7280.cab` 128745B, `qcpep.wd7280.cab` 561442B, `qciommu.cab` 144448B, `qcsmmu7280.cab` 154146B, `qcspmi7280.cab` 43055B, `qcglink7280.cab` 86712B, `QcPmicApps7280.cab` 101125B, `qcusbcucsi7280.cab` 48088B, `QcUsbFnSsFilter7280.cab` 114540B; full hashes: `SHA256SUMS.reference-selected-cabs.txt`.
- Relevant bindings: `qcglink7280` `QCOM0A84`, `QcPmicGlink7280` `QCOM0A8E`, `QcPmicApps7280` `QCOM0A2C`, `qciommu` `QCOM068F`, `qcsmmu7280` `QCOM0A09`, `qcpep.wd7280` `QCOM0A17`, `qcspmi7280` `QCOM0A0B`; `qcspi7180` CAB binds `ACPI\QCOM080F`. 7280 GLINK hardcodes platform addresses; 7280 SMMC/PEP must not be bound unchanged. See [PEP_MINIPEP.md](../../informes/PEP_MINIPEP.md).
- Extracted catalog certificates chain to `Microsoft Windows Hardware Compatibility Publisher` via `Microsoft Windows Third Party Component CA 2012`; member validation remains UNKNOWN.


## Archived identifier ledger
Retained donor/package identifiers: `0xf100000`, Generic Buttons UUID prefix `fa6bd625`, `qcfakepep.inf`, `build.ps1`, `qcglink7280.inf`, `qciommu.inf`, `qcpmicapps7280.inf`, `qcpmicglink7280.inf`, `qcsmmu7280.inf`, `qcspmi7280.inf`, `wd7280.inf`; IDs `QCOM0A57`, `QCOM0AD3`; `qciommu` has no INF dependency. Archived `QCPEP7280_RE.md` is a DEADREF; see [archive index](../INDEX.md#archive-index).

`22800000`, `qcom0a10`, `dsdt.dsl`.
Sources merged (archived 2026-11-28): `PERIPHERALS_FEASIBILITY.md`, `QCOM_DRIVER_PACK_CANDIDATES.md`; drafts: `collect/2026-11-28-workdirs.tar.xz`.
