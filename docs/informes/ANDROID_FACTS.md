# Android hardware facts — garnet

OBSERVED collections only. Current Windows state is owned by [STATUS.md](../STATUS.md). Do not cross-map Linux IRQ domains to ACPI pins.

## Full collection — `collect/android_full_20261127T200050Z/`
- PM6450 SID1 `pinctrl@8800` is gpiochip2 (`qcom-spmi-gpio`); volume-up is IRQ268, `spmi-gpio` hwirq0. PON IRQs **284/285/287/288** are `pmic_pwrkey`/`pmic_resin`/bark/resin-bark on `pmic_arb` 32-bit hwirqs. PMR735A `pinctrl@8800` fails `read 0x4, -5`.
- FT3683G: `focaltech_3683g.ko` V4.2 20240407, ID `0x5672`, module `008d`, 10 slots, X `0..19520`, Y `0..43392`; SPI `a8c000.spi`/`spi1.0`, IRQ TLMM98, reset TLMM96. TianMa firmware `focaltech_ts_fw_TianMa.bin` is 150208B; GVO file is unused. Supplies `vci`/`vddio` are dummy while `touch_vddio` 1.8V is enabled.
- Other retained identifiers: Adreno710v1 295–940MHz; panel N16 `1220x2712` 60/90/120Hz DSC; Wi-Fi `qca_cld3_adrastea v2.0.9.24L`, `bd_n16g.bin`, `regdb_xiaomi.bin`; BT `btfmslim_slave`; audio `wcd937x`, AW882xx at I2C `0x34/0x35`; IOMMU QUP=1/2, GPI=8/9, WLAN=13, USB=49.

## Live collection — `collect/collect_android_20261127T011645Z/`
- SPMI v7: spmi-0 `0xc42d000`, spmi-1 `0xc432000`, core `0xc400000`; bus0 SIDs 0/1/3/4/5/6 as above. PON IRQs **279/280/283/285** are the same named PON children for this separate collection/boot. Neither set supersedes the other.
- FT3683G: SPI1 `a8c000.spi` = Windows `\_SB.SP12`; live DT max frequency is `0x02faf080` = **50 MHz**. The source DTS child descriptor is 12 MHz (`garnet.dts:16090`); active Windows clock is 19.2 MHz, owned by STATUS. Linux IRQ277/driver-reported 468=TLMM98; reset reports 466=TLMM96. Firmware version 37.
- Android uses WFI/c3/c4, PSCI v1.1; Windows `_LPI` was withdrawn after watchdogs (see [replication guide](../REPLICATION_GUIDE.md#8-known-issues)). `gh-watchdog` is active; physical `qcom,wdt@17410000` disabled. CPU ranges 691.2–1958.4MHz (silver), 691.2–2400MHz (gold). USB `a600000.dwc3`, GIC165; UFS `1d84000.ufshc`, GIC297.

## Unknown
- PM6450 subtype/REVID, GPIO bank size and the Windows availability record; exact Wi-Fi and charger parts.


## Archived identifier ledger
Retained collection identifiers: `0x0137`, Wi-Fi FW state `0x200487`, BT SoC `40010320`, USB `0xa600000`, PMIC SIDs also expressed as `0xb`/`0xc`; brightness max `0xfff`; IOMMU/Wi-Fi base `0x22800000`; UFS `0x1d84000`.

`22800000`.
Sources merged (archived 2026-11-28): `ANDROID_FULL_FACTS.md`, `ANDROID_LIVE_FACTS.md`; drafts: `collect/archive/2026-11-28-workdirs.tar.xz`.
