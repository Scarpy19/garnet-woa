# qcbt7180_garnet — native Windows BT for garnet

## What
Patched Windows CAB package `qcbtfmuart7180` 1.0.1030.0 (7180 BT UART) for G63 +
miniPEP 0.2.6 on garnet. Contents: `qcbtfmuart7180.sys` (sha256
`2610f59eaff1cbe62d173d8099163d4429a62baaa31dfde645f867ec13e63a5f`, unmodified),
`qcbtfmuart7180.inf` (sha256 `01b25a0dae4faffd3d28398ba882bd05dd171e9d15bfec3fa0b30cbe2278898c`),
`crbtfw32.tlv`, `crnv32.bin` (`a2a76ad3…`), `crnv32u.bin` (`7b59d130…`).
The catalog is generated and test-signed on the device; none is stored here.

## Why
Stock `RandomBTAddrEnabled=1` generates and persists a shared/default address
(`00:03:1E:4D:E9:C1`). Garnet's own address, INFERRED `<GARNET_BT_MAC>`
(Wi-Fi MAC `<GARNET_WLAN_MAC>` − 1; Android HAL `fetch_persist_bdaddr: <low 3 bytes>`
LSB-first), is written as NVM tag 2 (`<GARNET_BT_MAC>` byte-reversed) in both NVMs; the Qualcomm
placeholder there was `ad5a00009839`. The INF sets `RandomBTAddrEnabled=0` and
`BaudRate=3000000` (48 MHz SE5; 51.2 MHz for stock 3.2 Mbaud is absent from the
qcuart table). DriverVer `12/07/2026,1.0.1030.0001`. Details:
`docs/informes/BT_HW_FACTS.md`, `docs/archive/informes/BT_WIN_DESIGN.md`.

## Install (from running Windows, elevated PowerShell)
Prereq: test-signing ON; cert `CN=GARNET TEST SIGNING 2020` in `LocalMachine\My`,
`Root`, `TrustedPublisher`. Stage files under `C:\drivers\qcbt7180_garnet`, then
run `New-FileCatalog` + `Set-AuthenticodeSignature` (verify `Signature verified`).
Record the published oem name first; then:
```powershell
pnputil /delete-driver oem19 /uninstall /force
pnputil /add-driver C:\drivers\qcbt7180_garnet\qcbtfmuart7180.inf /install
Write-VolumeCache C
```
Installed 2026-12-07 over garnet-esp SSH: `oem19.inf` published again. OBSERVED:
radio OK, adapter MAC `<GARNET_BT_MAC>`, 3 Mbaud, `RandomBTAddrEnabled 0`; PC
re-paired, `bt_nap.py --dial "$GARNET_BT_MAC"` link UP, `ssh garnet` OK.

Windows only; Android/UFS untouched. Android-side address confirmation pending:
read-only `settings get secure bluetooth_address` on the next Android boot.
