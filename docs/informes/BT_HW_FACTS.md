# BT hardware facts: WCN399x (Cherokee) over HS UART 0xa94000

BT DONE: native Windows BT works on G63 + miniPEP 0.2.6; recipe G65 (2026-12-07). Boot-by-boot evidence: full copy `docs/archive/informes/BT_HW_FACTS.full-20261207.md` + per-boot log `the per-boot image history`.

## Chip identity (OBSERVED via Android HAL)

- HAL `cherokee`, soc_type 3; Product ID `0x0a`, ROM `0x0302`, SOC `0x40010320`, patch `0x0de9`, board ID `0 0`. Loads `crbtfw32.tlv` (514 TLV segments) + NVM `crnv32.bin`/`crnv32u.bin`; TLV header bytes 0x12-0x15 = `0a 00 02 03`.
- Cherokee / WCN399x-class identity INFERRED; exact physical part UNKNOWN. Same chip serves Wi-Fi (shared WCN399x).

## The 4 LDO rails (DT `qcom,wcn3990` power node)

| DT supply | PMIC regulator | cmd-db name / addr | vote voltage |
|---|---|---|---|
| `qcom,bt-vdd-io-supply` | pm6450_l22 | `ldob22` / `0x41D00` | 1800 mV |
| `qcom,bt-vdd-core-supply` | pm6450_l14 | `ldob14` / `0x41400` | 1304 mV |
| `qcom,bt-vdd-pa-supply` | pm6150l_l10 | `ldoe10` / `0x42C00` | 3000 mV |
| `qcom,bt-vdd-xtal-supply` | pm6150l_l1 | `ldoe1` / `0x41F00` | 1800 mV |

- l14/l10/l1 are shared with icnss (2 users when WLAN up); l22 = BT only. No BT reset/enable GPIO in DT; SW_CTRL = TLMM GPIO61.

## UEFI power-on sequence (realized in KEP ReadyToBoot, before ExitBootServices)

1. LDO votes: RpmhDxe client `"pmic"`; cmd-db SMEM `0x80860000`, magic `0x0c0330db`; per rail ACTIVE `Issue` {Data = mV, mode 7, enable last}, order io -> core -> pa -> xtal, 2 ms after all four. G60c returns `0x41D00/0x41400/0x42C00/0x41F00`, all Issue success.
2. SE5 clocks (ClockDxe): enable `m_ahb` (0x5d), `s_ahb` (0x5e), `core_2x` (75), `core` (76), `s5` (0x58); set s5 rate before enable. For 115200: 7.3728 MHz (readback `0x1CCC` kHz observed). s5 has a RO divider: read back, never assume.
3. Pins GPIO14-17 = `qup1_se5_l0..l3`, function 1, pulls 0/1/3/0 (none/down/up/none), 2 mA. GPIO61 = SW_CTRL (chip output): input mode, no pull, read IN_OUT bit0. GPIO35 = unused stub.
4. UART `0xFC` pulse: GENI SE5, one byte, 115200 8N1, CTS masked, bounded 10 ms watermark/done waits.
5. SW_CTRL GPIO61 timing: G60d `tx=0/40000001 g61p=1 ms=A` = high after 10 x 1 ms polls; Android observed ~330 ms (13.656 -> 13.985 s). High GPIO61 = chip ready, not full BT function.

## DSDT nodes (essentials)

- `UAR9`: `QCOM0818`, `_UID 9`, `_CCA 0`, `_DEP PEP0`; `_CRS` memory `0xA94000/0x4000` + IRQ 390 (GSIV, level-high; GIC SPI 0x166 = 358). Wake IRQ = GPIO17, `qcom,wakeup-byte=0xfd`.
- `BTH0`: `QCOM0871`, `_SUB IDP07180`, `_UID 0`, `_STA 0x0F`, `_DEP PEP0 + UAR9`; `_CRS` `UartSerialBus` 115200 8N1, hardware flow `0xC0`, `0x20/0x20`, provider `"\\_SB.UAR9"`.
- QUP = SE5 of wrapper `qupv3_1_geni_se@ac0000`; SID `0x403` (SMMU-mapped by KEP).

## Baud limits

- 3 Mbaud WORKS: qcuart control idx 6 sets SE5 RCG 48 MHz (`LastIdx=6`, `LastStatus=0`). Registry `BaudRate=3000000`, `DefaultBaudRate=115200`.
- 3.2 Mbaud BLOCKED: qcuart supported table 7.3728...128 MHz lacks 51.2 MHz (branch `0x11bc8` -> `0x11c40` fails before PoFx request). 48 MHz is the working limit; a table change in qcuart/miniPEP would be needed.

## BDADDR `<GARNET_BT_MAC>`

- Windows: NVM tag 2 = `<NVM BT address LE>` (little-endian) in both `crnv32.bin` and `crnv32u.bin`, `RandomBTAddrEnabled=0`; adapter reports `<GARNET_BT_MAC>`.
- OBSERVED 2026-12-08 (read-only; `collect/2026-12-08-macs/`): Android `settings get secure bluetooth_address` and `bt_config.conf` equal the address Windows uses; factory Wi-Fi MAC = BDADDR + 1. No Windows change needed.
- Superseded: `<random-registry MAC>` came from the random-registry path, not NVM.

## Known failure modes

- Android garnet NVM (tag 2 patched) with the Windows 7180 driver -> QCA_SHB radio **Error** (HAL-specific tags/custom overwrite rejected); use CAB NVM. Failed files kept as `*.android-tag2-FAILED`.
- Radio **Error persists until a full chip reset**: BT disable/enable is not enough, needs phone reboot; Windows shutdown may hang with radio in Error.
- `UartSerialBus` resource must be **revision 1** (qcuart RVA `0x11754-0x1175c` checks it): use `UartSerialBus`, not V2; BTH0 AML resource begins `8e 1d 00 02`.
- Earlier Code 10 `0xC00000A3`/`0xC0000001` were UART descriptor/miniPEP stages; resolved by miniPEP 0.2.6 + correct descriptor.

## Wi-Fi reuse (same chip)

Rails/cmd-db addresses, SE5/WCN399x UART facts, TLMM and ClockDxe patterns are reusable; Wi-Fi adds WPSS PIL (separate, G66 full-WPSS).

---
Full detail: `docs/archive/informes/BT_HW_FACTS.full-20261207.md`. Boot-by-boot evidence and images: `the per-boot image history`.
