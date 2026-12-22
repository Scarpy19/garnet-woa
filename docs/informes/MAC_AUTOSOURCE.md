# Wi-Fi MAC / BDADDR source (closed; no values here, private data in `collect/2026-12-08-macs/`)

## Status

- Wi-Fi: DONE. The driver reads `C:\Windows\ServiceState\qcwlan\Data\macaddress.txt`. OBSERVED on G79 (2026-12-08 and 2026-12-09 00:49:51, after the System32 copy was deleted: sole source) and G82 (2026-12-10, file written by the kit installer): adapter MAC = Android factory MAC.
- Bluetooth: DONE. NVM tag 2 (`BT_HW_FACTS.md`).
- Both are per-device constants on the USB Windows; repeat only for another phone or a new install.

## How to provision

[Driver kit, Phone data](../DRIVER_KIT.md#phone-data): `tools/pc/make_driver_folder.sh` reads both addresses without root. `tools/pc/provision_macs.py --from-android` does it with root. By hand: set `GARNET_WLAN_MAC` / `GARNET_BT_MAC` in `tools/local.env`, build, install.

- Wi-Fi: `tools/win/Install-GarnetWlanMac.ps1` writes the file (`-Rollback` restores). Format: ASCII `XX:XX:XX:XX:XX:XX`, 17 bytes, no newline.
- BT: the build writes tag 2 (offset 0x14, LSB first) of `crnv32.bin` / `crnv32u.bin`; the INF sets `RandomBTAddrEnabled=0`. A change means rebuild and reinstall. Without `GARNET_BT_MAC` the supplied NVM address stays.
- `C:\QCOM\BT.PROVISION` (location UNKNOWN) would override NVM.
- INFERRED: uninstalling the qcwlan service deletes its state folder; without the file the driver generates a generic address (`02:03:7f…`).

## Where Android gets them (OBSERVED, read-only)

- `/vendor/bin/nv_mac` reads both from modem NV over a Xiaomi QMI service and writes 6 raw bytes, MSB first, to `/data/vendor/mac_addr/{wlan,bt}.mac`. On this unit Wi-Fi = BT + 1; do not assume it elsewhere.
- No plaintext copy in persist, qmcs, devinfo, modemst*, fsg, DT or boot props. `/data` is encrypted. INFERRED: the NV lives in modem EFS in another format.

## Driver behaviour (static, `qcwlan7180.sys`, image base `0x140000000`, RVAs)

- Selector `0x133f08` (called at `0x128108`), in order: `NetworkAddress`; cached DPP address; an ASCII configuration value; an address already in context `+0x90`; then the file, a random address or the generic default.
- `NetworkAddress` is accepted only if locally administered (`0x133f50–0x133fc8`), so a real address is ignored there. OBSERVED on G78 and G79: ignored.
- `EnableRandomMacFile` (descriptor `0x22b574`, default 3): bit 1 enables the file parser `0x1366f0`, which takes 12–17 bytes with separators `:`, `-`, `.`.
- The file reader `0x137e08` opens the name relative to `IoGetDriverDirectory(DriverDirectoryData)`, INFERRED to be `ServiceState\qcwlan\Data`. `\SystemRoot\System32\drivers\macaddress.txt` is used only when that function does not exist, so a file placed there has no effect on this Windows. See [Microsoft IoGetDriverDirectory](https://learn.microsoft.com/en-us/windows-hardware/drivers/ddi/wdm/nf-wdm-iogetdriverdirectory).

## Not chosen

- Not chosen: UEFI reads the address at boot — no stable plaintext source.
- Not chosen: firmware reports it — INFERRED host-provided on this stack.
- Not chosen: registry `NetworkAddress` — tried, ignored (above).
- Not chosen: `MacLocation` registry override or a patched selector — not needed once the ServiceState file worked.
- Not chosen: random address — the real one is required (user).

Publish the scripts, never values.
