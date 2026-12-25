# Qualcomm driver provenance

URLs, versions of CABs and every CAB/file SHA-256 live in [`sources.json`](../../tools/qc-drivers/sources.json); the kit downloads and verifies from there. This page holds only what that file does not say: how each source was identified and which alternates failed.
Redistribution of the binaries is not authorized. Base repository: WOA-Project/Qualcomm-Reference-Drivers at `ad6e4728`.

## Patched packages

| Package | Source match | Not interchangeable | Evidence |
|---|---|---|---|
| qcpdsr 200.0.15.0 | pinned CAB; an older note has SYS prefix `c0f4b70a…`, which does not match the CAB file | Surface Pro 11 / Laptop 7 MSI, 1.0.4160.6000, SYS `14d57616d7b1dee381f879e3ef366ceef96818993652a347d690ec2bc51510d8` | `downloads/pdsr_20261208/SOURCES.txt`, `downloads/gpu_oem_20261209/` |
| qcglink8280 1.0.4195.6500 | INF and CAT identical to the 23H2 capture. The SYS active there, `42d59dc4d1b118587bfcb4c0b1fa8ec593de7b6e04eb410f4de5571a50a030ee`, is our test-signed, mutex-patched G7 | — | `collect/windows/2026-12-10-active-infs/MANIFEST.md` |
| qcglink7280 (G7) 1.0.4056.4400 | loose SYS from Project-Aloha, Git blob `2de192bde3da9b5a9888e1f03950046532330a5e`, equal to the local original | the 7280 CAB `2ecaa17e7b6f2f1c6b84ab5d0d510d74b7ea79d7800fe6e8cf4457168396091d` holds another SYS | `downloads/qcom_drivers_2026-11-25/SHA256SUMS.yupik-selected.txt` |
| qcwlan7180 1.0.4056.4404 | donor CAB and SYS match; `.4406` and `.4407` are our patched builds | — | `downloads/wifi_wcn399x_20261207/SOURCES_SHA256.txt`, `WIFI_WCN399X_PLAN.md` |
| qcipcc8280 1.0.4195.6500 | CAB and SYS match the saved original | Surface Pro 9 5G MSI `f371bbe1c262ad4526b16e898b30958eeeb7df38e7e87026cc2ff781829c23eb`: 1.0.3600.9600, SYS `51cfc12e6344edde305be27d3d91ee51a6ecaa0ea91e0746944a02587730af12` | `downloads/adsp_acpi_reqs_20261129/SHA256SUMS.txt`, `drivers/qcipcc-patch/README.md` |
| qcbtfmuart7180 1.0.1030.0 | CAB and SYS match; the INF is revised to 1.0.1030.0001 | — | `downloads/wcn399x_bt_20261207/SOURCES.txt`, `drivers/qcbt7180_garnet/README.md` |

Not chosen: Microsoft Update Catalog — no confirmed item for `qcipcc8280` or `qcbtfmuart7180`. No verified source outside WOA-Project for the Bluetooth CAB.

## Unmodified packages (`stock` in `sources.json`)

Microsoft-signed (WHCP), installed as published. `oem` numbers: 23H2 stick, last captures before 2026-12-10. On 25H2 the same versions are bound under other numbers (OBSERVED 2026-12-22, `collect/windows/2026-12-22-25h2-drivers/run6/inventory.txt`).

| Package | 23H2 | Version | ACPI | File identity |
|---|---|---|---|---|
| qcgpio7280 | oem1 | 1.0.4056.4400 | QCOM0A0C | hashes recorded at install 2026-11-27 |
| qcspmi8380 | oem2 | 1.0.4458.2600 | QCOM0C0B | same; the CAB is also at `8380PA_CRD/200.0.33.0` |
| qcpmicgpio7280 | oem4 | 1.0.4056.4400 | QCOM0A2D | phone source folder 2026-12-10 |
| qcgpi7280 | oem5 | 1.0.4056.4400 | QCOM0A88 | phone source folder 2026-12-10 |
| qcspi8380 | oem8 | 1.0.4458.2600 | QCOM0C0E | phone source folder 2026-12-10 |
| qcuart7180 | oem18 | 1.0.1030.0 | QCOM0818 | version and signer only |
| qcrpen | oem13 | 1.0.4195.6500 | QCOM06E1 | SYS prefix read live ([battery](WIN_BATTERY.md)) |
| qcpmicglink8280 | oem10 | 1.0.4195.6500 | QCOM068E | SYS prefix read live |
| qcbattminiclass8280 | oem16 | 1.0.4195.6500 | QCOM062A | SYS prefix read live |
| qcbtaddvscregistry7180 | oem20 | 1.0.1030.0 | none | version and signer only |
