# BT hardware facts: WCN399x (Cherokee) over HS UART 0xa94000 (2026-12-07)

> G63 native Windows BT stack, LE reception and PAN/SSH/SCP observed; garnet BDADDR INFERRED, Android confirmation pending (§9). Boot-scoped results: `the per-boot image history`; 3.2-Mbaud blocker: `docs/archive/informes/BT_WIN_DESIGN.md`.

> **Identity correction (2026-12-07):** WCN6750-class inference below is superseded for BT. Android identifies Cherokee / WCN399x-class; exact physical part remains unproven. See observations below. Firmware files present do not establish which chip runs them.

## Result (2026-12-07)

BT WORKS on G63 + miniPEP 0.2.6 at 3 Mbaud (SE5 RCG 48 MHz via qcuart control idx 6); native BT PAN is the primary SSH link, ESP32 fallback; adapter MAC `<GARNET_BT_MAC>` from patched NVM tag 2. Open: Android-side address confirmation, 3.2 Mbaud blocked (51.2 MHz absent from qcuart table), IBS/power soak. Boot evidence: `the per-boot image history`; design + result: `docs/archive/informes/BT_WIN_DESIGN.md`.

## Android HAL identity and power pulse (2026-12-07)

- **OBSERVED**, `collect/2026-12-07-bt-android/02b_full_logcat_dmesg.txt:23956-24066`: HAL `cherokee`, soc_type 3, Product ID `0x0a`, ROM `0x0302`, SOC `0x40010320`, patch `0x0de9`; opens `/vendor/bt_firmware/image/crbtfw32.tlv`, matching product/ROM, 514 TLV segments. Board ID `0 0` at line 24095. `.bt_nv.bin` absent; HAL reports `fetch_persist_bdaddr` (do not copy address).
- **OBSERVED**, same capture: rails `bluetooth_power: on: 1`; HAL opens ttyHS0 for wakeup at 38400, shutdown at 2400, power-on pulse at 115200, then reopens 115200 with hardware flow control; SW_CTRL reports 1 after pulse, then GetVersion, 3.2 Mbaud and TLV download. Captured logging sources have different timestamps; do not infer precise inter-source latency.
- **OBSERVED**, `03b_full_logcat_dmesg.txt` and `03_wifi_off_bt_on.txt`: same HAL sequence with Wi-Fi off in UI; icnss-associated rails remain enabled. **UNKNOWN:** WPSS state and whether it is required.
- **INFERRED:** Cherokee/WCN399x-class identity; user-visible Wi-Fi off does not exclude WPSS/shared-rail dependency. Linux `hci_qca.c` describes external TX-pin pulse decoding for WCN3990; Android log does not expose pulse byte.
- **OBSERVED G60d** (user transcript, Windows reached): `ldo=F st=0`, `g61on=0 ms=1F4`, then `tx=0/40000001 g61p=1 ms=A`. GENI reported M_CMD_DONE after software queued `0xFC`; GPIO61 was high after 10 1-ms poll intervals. Recipe does not explicitly load WPSS; its actual state, rail voltages and UART waveform were not measured. No HCI exchange or BT firmware download in this test.
- **INFERRED:** pulse is associated with SW_CTRL assertion and likely powers/enables Cherokee BT; controller may await HCI at 115200 and a firmware download, unverified until an HCI response. WPSS independence is not established by absence of an explicit WPSS load.

Scope: static reads only; no device access, no build. Tags: **OBS** direct evidence, **INF** deduction, **UNK** unresolved.
Legend: GDT=`sources/Mu-Silicium-v4.1/Resources/DTBs/garnet.dts`; DM=`collect/android_full_20261127T200050Z/dmesg_now.txt` (ANSI stripped);
REG=`collect/android_full_20261127T200050Z/regulators.txt`; BP=`downloads/ubports-garnet_2026-12-07/sources/kernel/drivers/bluetooth/btpower.c` (reference kernel, untrusted, may differ from garnet vendor kernel);
KEP=`sources/Mu-Silicium-v4.1/Silicon/Silicium/SiliciumPkg/Library/KernelErrataPatcherLib/KernelErrataPatcherLib.c`;
DSDT=`sources/Mu-Silicium-v4.1/Silicium-ACPI/Platforms/Xiaomi/garnet/DSDT.usb5.dsl`.
## 1. BT power node `bt_wcn3990` (GDT L27132-44) and resolved rails

| prop | value | PMIC regulator node (GDT L) | RPMh resource (GDT L) | DT range / init V |
|---|---|---|---|---|
| compatible | `qcom,wcn3990`; Android binds `bt_power` | - | - | - |
| `qcom,bt-sw-ctrl-gpio` | `<0x147 0x3d 0x00>` = TLMM GPIO **61** | - | - | - |
| `qcom,bt-vdd-io-supply` | `0x2af` | `regulator-pm6450-l22` (5650-58) | `ldob22` (5645) | 1.8-2.0 / 1.8 |
| `qcom,bt-vdd-core-supply` | `0x2a8` | `regulator-pm6450-l14` (5506-14) | `ldob14` (5501) | 1.15-1.304 / 1.15 |
| `qcom,bt-vdd-pa-supply` | `0x2bd` | `regulator-pm6150l-l10` (5953-60) | `ldoe10` (5948) | 3.0-3.4 / 3.0 |
| `qcom,bt-vdd-xtal-supply` | `0x2b6` | `regulator-pm6150l-l1` (5829-36) | `ldoe1` (5824) | 1.62-1.98 / 1.62 |

Config tuples = `<min_uV max_uV load_curr retention>` (BP L~1100 parser): io `1.7-1.9 V, load 1, ret 0`; core `1.304 V fixed, 1`; pa `3.0-3.312 V, 1`; xtal `1.7-1.9 V, 1` (GDT L27139-42).
OBS absent: BT enable/reset GPIO, debug GPIO, XO clock GPIO, clock, temperature sensor, `qcom,bt-vdd-smps` (GDT L27132-44; DM L1851-58). OBS `btpower_aop_mbox_init: failed to get mbox channel` (DM L1881).

## 2. BT UART `qcom,qup_uart@a94000` (GDT L16135-51)

| item | value |
|---|---|
| compatible / reg | `qcom,msm-geni-serial-hs`; `0xa94000/0x4000`, `reg-names="se_phys"` |
| IRQs | GIC SPI `0x166`=358 / **GSIV 390** level-high; TLMM `<0x147 0x11 0x04>` = **GPIO17** wake (RX pin), `qcom,wakeup-byte=0xfd` |
| clocks | `se-clk=<0x22 0x58>`, `m-ahb=<0x22 0x5d>`, `s-ahb=<0x22 0x5e>`; gcc = `clock-controller@100000` (GDT L6618-28) |
| QUP | `qcom,wrapper-core=<0x1c9>` = `qupv3_1_geni_se@ac0000` (GDT L15900-13); local **SE5**, alias `hsuart0` (L361), `qupv3_se11_4uart` (L28938) |
| wrapper | 3 ICC paths `qup-core/snoc-llcc/qup-ddr`; `iommus=<0x28 0x403 0x00>` (SID 0x403); no clocks |
| DMA / ICC on SE | **none**: no `dmas`/`dma-names`, no `interconnects` |
| SE FW | no `qcom,load-firmware` in whole GDT (OBS); no FW-load message in DM |

Pinctrl `qupv3_se11_4uart_pins` (GDT L12846-68): GPIO14 CTS (`qup1_se5_l0`), 15 RTS (`l1`), 16 TX (`l2`), 17 RX (`l3`). States: default = function gpio; active = qup functions; sleep = CTS/RTS/TX qup, RX gpio pull-down. UART node has pinctrl-names `default/active/sleep` plus an extra unnamed pinctrl-3 (GDT L16142-46).

## 3. QUP SE5 ownership, firmware, clocks (priority gap 3)

- **OBSERVED G60a** (user transcript, Windows reached): `g61=1/0 clk=7F hz=1CCC`; `qup=300A0000 rev=206 srev=206 hw=20102864 sts=0`. Clock enables, rate set and readback succeeded; readback 0x1CCC kHz. GPIO61 CFG=1 = GPIO input, pull-down; IN_OUT bit0=0. No BT rail votes in G60a; actual rail state was not measured. SE5 firmware revision protocol 2 = UART, version 6; secondary revision also 0x206.
- OBS Linux owns wrapper1 and the UART: `qupv3_geni_se ac0000... probe`, `a94000... Wakeup byte 0xfd`, `ttyHS0 at MMIO 0xa94000 (irq = 71)` at 0.59-0.60 s (DM L587-612).
- OBS garnet UEFI has **no QupDxe** (`Binaries/garnet/QcomPkg/Drivers/` listing; no QupDxe in `Platforms/Xiaomi/garnetPkg/Include/{DXE,APRIORI}.inc`); only `SimpleTextInOutSerial` for the console (DXE.inc:57). => no UEFI-side SE5 init in this tree. Whether XBL pre-initialized SE5 is UNK.
- OBS clock names: `gcc_qupv3_wrap_1_m_ahb_clk`, `gcc_qupv3_wrap_1_s_ahb_clk` (KEP L41-42); `gcc_qupv3_wrap1_s5_clk` + `..._s5_div_clk_src` exist in `ClockDxe.efi` strings. Mapping `0x58`=`s5` is INF by the same pattern as touch SE3 `0x54`=`s3` (KEP L45,48).
- UNK: SE5 clock Hz for 115200 and 3.2 Mbaud (driver-computed, not in DT; no clk_summary collected). SE firmware preloaded vs loaded: no `qcom,load-firmware`, no FW log; UART likely needs no SE FW (INF).
- SID 0x403 is already SMMU-mapped by KEP for touch (KEP L112-122); SE5 shares the wrapper SID (INF).

## 4. BT_EN: who enables BT (priority gap 1)

- **OBSERVED G60c** (user transcript, Windows reached): cmd-db returned ldob22 `0x41D00`, ldob14 `0x41400`, ldoe10 `0x42C00`, ldoe1 `0x41F00`; all four RPMh Issue calls returned success (`ldo=F st=0`). GPIO61 remained low for 500 ms (`g61on=0 ms=1F4`); after EBS-hook probe `g61=1/0`. Clocks `7F`, `1CCC` kHz; QUP `300A0000`, rev/srev `206`, hw `20102864`, sts `0`. Voltage and actual rail state were not measured.
- **INFERRED:** successful votes alone did not produce observed SW_CTRL high in this boot; no conclusion that rails were electrically on or that another specific enable is missing. Android's ~330 ms observation was a separate boot with WLAN up (§6), not a controlled comparison.
- OBS bt node has only SW_CTRL GPIO61; no reset/enable property. `bt_en_sleep` pinctrl = GPIO35, function gpio, output-low, pull-down, phandle `0x31b` (GDT L12229-43) and **no consumer** (`0x31b` appears only there).
- OBS DM: `bt-reset-gpio not provided in devicetree` (L1852). SW_CTRL is read as **input** by the HAL ioctl and returns 1: `BT_CMD_CHECK_SW_CTRL`, `bt-sw-ctrl-gpio(431) value(1)` (DM L4645-46); global 431 = GPIO61 + chip base 370 (INF arithmetic; base not collected).
- OBS reference driver only configures GPIOs when `bt_gpio_sys_rst > 0` (BP L735-746); no reset GPIO => rail-only power-on. SW_CTRL is read, never driven (BP ioctl path).
- INF: BT enable on garnet = 4 PMIC LDO votes; GPIO61 is chip->host readiness; GPIO35 is unused/stub. UNK: physical BT_EN strap, GPIO35 wiring, GPIO state dump (none in collect).

## 5. WCN6750 nine-supply map vs garnet four rails (priority gap 2)

Mainline supplies/loads from `collect/2026-11-30-wcn6750-linux-ref.md:31`. Garnet binds the wcn3990 table (BP L173-188): smps(absent)+io+core+pa+xtal.

| mainline supply (load uA) | garnet counterpart | evidence |
|---|---|---|
| vddio (5000) | pm6450_l22 = `bt-vdd-io` 1.8 V | OBS (same role/voltage) |
| vddbtcxmx (126000) | pm6450_l14 = `bt-vdd-core` 1.304 V? | INF (1.3 V core); no name-level evidence |
| vddaon (26000), vddrfacmn (12500), vddrfa0p8 (102000), vddrfa1p7 (302000), vddrfa1p2 (257000), vddrfa2p2 (1700000), vddasd (200) | UNKNOWN | no matching garnet property; likely folded into pa/xtal or on always-on PMIC rails |

Shared-rail state at Android capture (REG; BT and WLAN both up):

| rail | RPMh | state | uV | num_users | consumers |
|---|---|---|---|---|---|
| pm6450_l22 | ldob22 | enabled | 1800000 | 1 | BT vdd-io only (REG L1327-57) |
| pm6450_l14 | ldob14 | enabled | 1304000 | 2 | BT vdd-core + icnss vdd-1.3-rfa (GDT L27116; REG L998-1028) |
| pm6150l_l10 | ldoe10 | enabled | 3000000 | 2 | BT vdd-pa + icnss vdd-3.3-ch0 (GDT L27118; REG L2091-2121) |
| pm6150l_l1 | ldoe1 | enabled | 1800000 | 2 | BT vdd-xtal + icnss vdd-1.8-xo (GDT L27115; REG L1804-1834) |
| pm6450_l11 | ldob11 | enabled | 348000 | 1 | icnss vdd-cx-mx (GDT L27114; REG L875-905); not requested by BT |
| pm6150l_l11 | ldoe11 | enabled | 3000000 | 1 | icnss vdd-3.3-ch1 (GDT L27117; REG L2132-62) |
| pm6450_s1_level / pm6150l_s3_level / pm6150l_s1_level | - | en 128 / en 128 / dis 56 | - | - | WPSS cx/mx level rails, not BT (REG; GDT L7803-34) |

UNK: whether the chip PMU needs pm6450_l11 or the WPSS s-rails when WPSS is off. No captured log has BT on while WLAN is off: qca_cld3 loads at 2.4 s, BT powers at 13.6 s / 37.5 s (DM L2800, L4637; dmesg_full L5210).

## 6. Android power-on order, timing, firmware, BDADDR

| t (s) | event | ref |
|---|---|---|
| 2.035 | bt_power probe: smps/reset/wl-reset/debug/xo-gpio/clock/temp all absent; aop mbox fail | DM L1851-58, L1881 |
| 13.656 | `BT_CMD_PWR_CTRL 1` -> `bluetooth_power: on: 1` | DM L4637-40 |
| 13.985 | `BT_CMD_CHECK_SW_CTRL` -> GPIO61 = 1 | DM L4645-46 |
| 13.990 | `unified Current SOC Version : 40010320` (HAL -> ioctl; not a kernel read, BP L1324-33) | DM L4647 |
| 37.517/37.840/37.847 | repeat on other boot (~323 ms to SW_CTRL) | dmesg_full L5210-13 |

- Rail enable order: vreg table iteration io -> core -> pa -> xtal, smps skipped (INF: BP L972-1005 loop over L175-186); no explicit inter-rail delay in code. All four rails enabled at capture (REG). UART baud switch (115200 -> 3.2 M per reference `hci_qca`) is not logged in collect (UNK).
- Firmware files `/vendor/bt_firmware/image` (vendor_firmware.tar): `msbtfw11.tlv` 190496 B, `msbtfw11.mbn` 202024 B, `msbtfw11.ver` 38 B, `msnv11.bin` 6346 B. Strings: tlv/ver `BTFW.MOSELLE.1.1.1-00212-MSL_PATCHZ-1`, `PF=WCN6750 ROM=0101`; mbn/nvm suffix `-1.47494.2`. Which file the HAL loads is UNK (no download log).
- `persist.vendor.qcom.bluetooth.soc=cherokee` (getprop). No bdaddr file in persist.tar (only empty `/persist/qca6490/`), no bdaddr property; HAL log `fetch_persist_bdaddr` evidence and address inference in §9.

## 7. Mu-Silicium UEFI infrastructure available for BT rails/clocks/GPIO

| component | capability | evidence |
|---|---|---|
| ClockDxe + EFIClock | GetClockID / SetClockFreqHz / EnableClock | KEP L471-515; names as §3 |
| RpmhDxe + EFI RPMH protocol | client `"pmic"` type 2, IssueCommandSet ACTIVE votes (addr/data/flags) | KEP L394-467 (touch ldoe9: addr 0x42b00, 3224 mV, mode 7, enable) |
| PmicDxe / PmicGlinkDxe / SPMIDxe | SPMI long read/write (PM6150L GPIO example) | KEP L245-374 |
| TLMMDxe | direct TLMM GPIO CFG/IO MMIO | KEP L57-86 |

- OBS no tree source or binary string lists `ldob22/ldob14/ldoe10/ldoe1`; exact RPMh command addresses for the BT LDOs are UNK (must be reversed from RpmhDxe config or PMIC docs). Clock names confirmed from `ClockDxe.efi` strings.
- The touch precedent (KEP) sets SE3 clock 12 MHz, maps SID 0x403, toggles a PMIC GPIO via SPMI and votes one RPMh LDO; the same APIs cover BT but with different IDs/addresses.

## 8. Current DSDT nodes reusable for BT (DSDT.usb5.dsl)

| node | HID | resources | BT reuse |
|---|---|---|---|
| PEP0 | GRNT0001 | none | minipep stub, touch-only (L325-330) |
| QGP1 | QCOM0A88 | 0xA04000/0x50000; GSIV 311-316, 325-330 | GPI DMA controller (L436-457) |
| SP12 | QCOM0C0E | 0xA8C000/0x4000; GSIV 388; `_STR QUP_1_SE_3` | QUP SE device template (L461-473) |
| TCH0 | FTTS3683 | SPI + GPIO60/98 | not BT (L476-494) |
| GIO0 | QCOM0A0C | 0xF100000/0x300000; GSIV 240; 141 pins | GPIO61/17/35 map here (L497-512) |
| IPCC/RPEN/GLNK/PMGK/BAT0 | QCOM06C2/06E1/0684/068E/062A | - | present, no BT UART need (L346-434) |

No BT or UART device exists in the current DSDT (OBS); a BT UART would add a QCOM0A16-style controller plus a QCOM0A6B-style BT child.

## 9. BDADDR resolution (2026-12-07)

- **OBSERVED** (static RE, `qcbtfmuart7180.sys` sha `2610f59e…`, image base
  `0x140000000`): source order = (1) preallocated file
  `<partition>\QCOM\BT.PROVISION` — fn RVA `0x14118` queries driver path and
  partition; (2) if `RandomBTAddrEnabled` (Parameters, ctx+`0x198`, INF default
  1) → registry `BdAddr` DWORD supplies low 32 bits, upper bytes fixed; random
  via `RtlRandomEx`, persisted → produced `<random-registry MAC>`; (3) otherwise
  chip NVM tag 2.
- **OBSERVED** (static): `crnv32.bin`/`crnv32u.bin` are type-4 containers; inner
  TLV starts at `+4`, tags from `+8`; tag 2 = Qualcomm placeholder
  `ad5a00009839` in both CAB and Android NVM. Neither contains the earlier
  Windows address (§6).
- **OBSERVED:** Android HAL
  `collect/2026-12-07-bt-android/02b_full_logcat_dmesg.txt:24019` (also
  `03b_full_logcat_dmesg.txt:24966`) logs `fetch_persist_bdaddr: <masked BDADDR fragment>`,
  LSB-first bytes of `<GARNET_BT_MAC>`; Wi-Fi MAC `<GARNET_WLAN_MAC>` − 1
  gives the same address.
- **INFERRED:** garnet BDADDR `<GARNET_BT_MAC>`. **UNKNOWN:** Android-side
  persisted value; confirm next Android boot, read-only
  `settings get secure bluetooth_address`. Windows now sets this value via
  patched NVM tag 2 (`docs/archive/informes/BT_WIN_DESIGN.md` § "Garnet BT package").

## UEFI power-on design (realized G60a–G65)

Scope: DIAG-image design built and booted in G60a–G65 (`G66` built); hook KEP `ReadyToBootHandler` before EBS (RpmhDxe uninstalls its protocol at EBS). Facts of this file: `BT_HW_FACTS.md`; RPMh/SPMI/cmd-db ABI: `docs/archive/informes/TOUCH_POWER.md`.

### Rails: RpmhDxe votes + cmd-db lookup
- RpmhDxe `EFI_RPMH_PROTOCOL` GUID `E1D0B573-F29F-495D-9352-CA0DD42A0A74` (KEP `gKepRpmhProtocolGuid`); CmdDbDxe `EFI_CMD_DB_PROTOCOL` GUID `1C34F691-D33D-4E14-B8F8-32C6C029E95B`, rev `0x00010000`. Not PmicDxe (VREG path faults, `G40`) or PmicNpaTest.
- cmd-db: SMEM `0x80860000`, size `0x20000`, magic `0x0c0330db`, version 1 [OBS]; protocol `*(UINT64*)This == 0x10000`.
- Slot `+0x08` is not the 3-arg lookup: RVA `0x1440` takes five args and writes via x4 [OBS static, corrected after `G60b`]. Slot `+0x10`, RVA `0x1494`, implements `(This, Name, UINT32 *Addr)` via `0x2320`; zero address = no match even when EFI_STATUS is success.
- Names `ldob22`, `ldob14`, `ldoe10`, `ldoe1`; neighbours `ldoe9 0x42b00`, `ldoe10 0x42c00`, `ldoe1 0x41f00` [OBS]; sanity `(Addr >> 16) & 7 == 4` (VRM slave).
- Vote: `Client(2, "pmic", &H)` once [OBS G42e]; per rail `Issue(H, &Set, &Completion)`, `Set = {type 0 ACTIVE, count 3, result 0}`, `Cmd = {Addr, Data, Flags 2}`: `Addr+0 = mV`, `Addr+8 = 7` (NORMAL/HPM), `Addr+4 = 1` (enable last). Values l22 1800 mV, l14 1304, l10 3000, l1 1800; order io→core→pa→xtal = Android vreg-table order [INF]; 2 ms delay after all four.
- Already on? No garnet binary contains the four names; DALSYSDxe lists only ldob5/7/13/16/19/23/24/25, ldod1, ldoe4/6/9 [OBS]; DT `qcom,set=3`, no boot-on/always-on. XBL LDO state UNK → always vote (idempotent); no RPMh readback.

### Clocks (ClockDxe / EFI_CLOCK_PROTOCOL)
- `GetClockID(name,&id)`, `SetClockFreqHz(id, hz, EFI_CLOCK_FREQUENCY_HZ_CLOSEST, &out)`, `EnableClock(id)`; `GetClockFreqHz` for readback [OBS `EFIClock.h`].
- Names + DT ids [OBS ClockDxe strings]: `gcc_qupv3_wrap_1_m_ahb_clk` (0x5d/93), `gcc_qupv3_wrap_1_s_ahb_clk` (0x5e/94), `gcc_qupv3_wrap1_core_2x_clk` (75), `gcc_qupv3_wrap1_core_clk` (76), `gcc_qupv3_wrap1_s5_clk` (0x58/88; src 89, RO div 90).
- Enable all five (KEP order m_ahb, s_ahb, core_2x, core, s5); set s5 rate before enable.
- Rates [INF: vendor `gcc-parrot.c` freq table + `msm_geni_serial.c`]: sampling 32/2 = 16 for QUP ≥2.5. 115200 → 1.8432 MHz → exact 7372800/4 = 7,372,800 Hz. 3.2 M → 51.2 MHz → exact 102400000/2 = 102,400,000 Hz.
- s5 has a RO divider (reg `0x28744`): read back actual Hz and print; never assume.

### TLMM pins
- TLMMDxe exposes no EFI TLMM protocol in-tree (drives DTB via DTBExtnProtocol) [OBS strings]; use KEP direct MMIO: CFG `0xF100000 + n*0x1000`, IN_OUT `+0x4` (bit0 in, bit1 out), PULL[1:0] (3 up, 1 down), FUNC[5:2], DRV[8:6] mA=(v+1)*2, OE bit9.
- GPIO14-17 = qup1_se5_l0..l3: FUNC 1 (funcs[0]=gpio, funcs[1]=qup1_se5_lx, mux_bit=2) [OBS `pinctrl-parrot.h`]. Pull: 14 none, 15 down, 16 up, 17 none; DRV 2 mA (v=0) [INF from DT drive-strength 2].
- GPIO61 (BT SW_CTRL, chip output): FUNC 0 (gpio only), input (OE=0), no pull; read IN_OUT bit0. GPIO35 unused stub [OBS].

### GENI SE5 read-only probes
- Only after the five clocks are on: unclocked SE/wrapper MMIO can fault or hang [INF; platform lesson]. TLMM/PMIC reads are always safe.
- SE5 `0xA94000` (`0x4000`): `0x68` GENI_FW_REVISION_RO → protocol `(v>>8)&0xFF` (0 none, 1 SPI, 2 UART, 3 I2C, 4 I3C) [OBS `qcom-geni-se.h`]; `0x6C` GENI_FW_S_REVISION_RO; `0xE24`/`0xE28` SE_HW_PARAM_0/1; `0x40` GENI_STATUS (bit0 M active, bit12 S active). `MmioRead32` + DSB; no GENI writes.
- Wrapper1 `0xAC0000` (`0x2000`): `0x4` QUP_HW_VER_REG is the safe identity read [OBS `qcom-geni-se.c`].
- Interpretation: protocol 2 → UART FW preloaded by XBL; 0 → no FW → a later image must load it (garnet UEFI has no QupDxe [OBS]); other → different protocol.

### Screen print (KEP DEBUG macro)
```
KEP: bt ldo=%x clk=%x hz=%x gpio=%x
KEP: bt addr=%x/%x/%x/%x
KEP: bt geni rev=%x srev=%x hw=%x sts=%x
```
- ldo: bit0 l22, bit1 l14, bit2 l10, bit3 l1 (`0xF` = all issued). clk: bit0 m_ahb, bit1 s_ahb, bit2 core_2x, bit3 core, bit4 s5 (`0x1F` = all). hz = `GetClockFreqHz(s5)/1000`. gpio: bit0 GPIO61 input, bit4 read done.
- addr order l22/l14/l10/l1; `0` = lookup failed. geni: raw `0x68`/`0x6C`/`0xE24`/`0x40`; protocol is embedded in rev.
- No ADSP/PIL step: BT firmware is loaded over UART by the host; `KepAdspLoadFromUfs` is unaffected. No UART traffic in this DIAG step. **Correction (2026-12-07):** the earlier "executes on WCN6750" wording is superseded — HAL identifies Cherokee / WCN399x-class (capture `SUMMARY.md`; `BT_HW_FACTS.md`).

## 10. Open questions

- BT_EN physical strap and GPIO35 role; no consumer and no GPIO dump.
- Does the chip PMU need WPSS/icnss rails (pm6450_l11, s-rails) when WPSS is off? No BT-on/WLAN-off capture.
- SE5 GENI firmware preloaded by XBL or not; SE5 clock rate for 115200/3.2 Mbaud.
- Which patch file (.tlv vs .mbn) the HAL loads; decode of 0x40010320; Android-side BDADDR confirmation (§9).
- RPMh command addresses for ldob22/ldob14/ldoe10/ldoe1.
