# PMIC, SPMI and buttons

Current state: `STATUS.md`; per-boot evidence: recipe log. Patch ownership: `QCPMIC_PATCH.md`; install/recovery: `drivers/qcpmic-patch/README.md`.

## SPMI configuration (OBSERVED)
- `qcspmi8380` 1.0.4458.2600 is required for v7. Its channel formula uses `0x1000*(APID+bus_base_apid)`; v5 qcspmi7280/8280 are unsuitable.
- Garnet bus0 PMIC SIDs: 0 PMK8350, 1 PM6450, 3 PM8350B, 4/5 PM6150L, 6 PMR735A. DSDT `PMCF` supplies these. `CONF[8..11]` remains X1E-derived and unexercised.
- UEFI SPMI protocol revision `0x10003`: ReadLong is `(This, BusId, SlaveId, Priority, Address, Data, Len, BytesRead)`. BusId must be 0; G35's error `0x12` came from passing SID as BusId. Touch IOVDD uses SID4 GPIO3 `0xC200` through this ABI.

## PM01 and deployed buttons (OBSERVED)
- `PM01`=`QCOM0A2D`, UID1, IRQ `0x201` (GSIV513/GIC SPI481/PDC1), GPIO `_DSM` UUID `4f248f40-d5e2-499f-834c-27758ea1cd3f`, deployed pins `{7, 0xC1, 6}`.
- BTN0 pin 7 is PMK8350 PON kpdpwr; BTN2 pin 6 is resin; both work. BTN1 is `ACPI0011`, Consumer Volume Increment (`0x0C/0xE9`), pull-up/Edge ActiveBoth.
- `qcpmicgpio7280` has 64 pins/bank and static pin rows. Correct PM6450 GPIO1 is `0xC1`; row `0x40` is PMK8350 RTC alarm, and `0x41` is empty. Do not use either.

## Boot-separated vol+ evidence
- **G44/G45 OBSERVED:** BTN1 `0x40` starts but produces System worker load. WPR showed GpioClx ActiveBoth emulation repeatedly calling qcpmicgpio ReconfigureInterrupt, then qcpmic/qcspmi transactions. This is RTC-alarm IRQ traffic, not PM6450 GPIO1.
- **G46 OBSERVED:** REVID `s0=51/2F s1=51/4D s3=51/32 s4=51/26 s5=51/26 s6=rc=5/rc=5`; SID1 subtype `0x4D` is rejected by qcpmic7280, explaining G20c's `0xC1` Code 10.
- **G47 OBSERVED:** patched qcpmic + DSDT BTN1 `0xC1` enumerated cleanly; no worker storm. User confirmed vol+ works. Patch rationale, bytes, verification, and recovery are in `QCPMIC_PATCH.md`.

## Limits (UNKNOWN)
PMCF pair semantics, non-button PMIC slot behaviour, and untraced indirect driver paths remain UNKNOWN. Do not alter PMCF ordering or probe arbitrary PMIC GPIO pins. PM8350B charger reads belong to `BATTERY_POWER.md`.
