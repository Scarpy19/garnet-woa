# Garnet Bluetooth upstream-reference investigation

Scope: static inspection only; downloaded repo is untrusted and was not executed or built.
Checkout: `downloads/ubports-garnet_2026-12-07/repo`, shallow clone of
`https://github.com/ximiyad123/ubports-garnet` (branch `ubports-garnet`).

> **Correction (2026-12-07):** the generic Parrot WCN6750 QRD DTS/nine-rail table below is reference-only, not garnet's BT identity. Garnet HAL reports Cherokee / WCN399x-class; garnet's `bt_wcn3990` node has no reset/BT_EN and its firmware is `crbtfw32.tlv`/`crnv32.bin`, not `msbtfw11`/`msnv11` (`BT_HW_FACTS.md` §§1,4,6; `collect/2026-12-07-bt-android/SUMMARY.md`). MiCode `btpower.c` contains no BT_EN on garnet.

## UBports port evidence

- **OBSERVED**: README describes Halium-based Ubuntu Touch for garnet and reports Bluetooth “Working”; known bug says “50% chance of loading or failing” (`downloads/ubports-garnet_2026-12-07/repo/README.md:1-3,18,28-33`; URL above). This is a project status claim, not proof of reliable native function.
- **OBSERVED**: port build metadata selects generic Android common kernel source `https://gitlab.com/ubports/porting/community-ports/android12/generic/kernel-android-common.git`, branch `common-android12-5.10-halium` (`deviceinfo:1-13`). No garnet device/vendor kernel source URL declared there.
- **OBSERVED**: shallow checkout contains no Bluetooth-named source, bt_power implementation, device DTS, vendor BT config/firmware, or init Bluetooth startup script (checkout inventory; README/deviceinfo). Installer images are present, but were not inspected or executed.
- **INFERRED**: working UT BT likely relies on the Android vendor image/HAL retained by the Halium environment, rather than a Bluetooth implementation in this port overlay. The intermittent failure could involve that inherited stack, but the README does not identify a cause.
- **UNKNOWN**: exact Android device/vendor/kernel repositories used to produce the bundled images; Bluetooth HAL path, service/init trigger, BlueZ/hciattach/btattach usage, power driver, UART device, firmware, BDADDR source, and runtime logs. `deviceinfo` alone does not point to these repositories.

## Requested hardware details

- **UNKNOWN**: BT_EN GPIO (including GPIO35), GPIO61 sw-control behavior, regulator identities/voltages/sequence/delays, XO/32-kHz clock, and `qcom,wcn3990` compatibility/ioctls/chip detection. No relevant source is in the cloned port.
- **UNKNOWN**: UART node/tty, baud transitions, RTS/CTS, IBS, QUP SE firmware/clock setup. No relevant source is in the cloned port.
- **UNKNOWN**: firmware paths (`msbtfw11`/`msnv11`), BDADDR source, ROM/chip/SoC logs, WPSS/Wi-Fi dependency, four-vs-nine-rail discrepancy, and QUP SE ownership.
- Existing project evidence remains the stronger baseline: garnet DTS facts and Android observations in `docs/informes/WIFI_BT.md:27-29,42,48,61-68`; Windows donor-package evidence in `docs/informes/BT_NATIVE_RE.md:82-113`. Those do not establish the UT implementation.

## Follow-up

## Kernel OSS and community device-tree findings

Sources are shallow public checkouts under `downloads/ubports-garnet_2026-12-07/sources/`:
MiCode `Xiaomi_Kernel_OpenSource` branch `garnet-t-oss`;
LineageOS `android_kernel_xiaomi_sm7435-devicetrees` and
`android_device_xiaomi_garnet` branch `lineage-23.0`.
No downloaded source was executed or built.

- **OBSERVED — generic Parrot WCN6750 QRD DTS, not garnet board DTS**:
  `devicetrees/qcom/parrot-wcn6750.dtsi:4-32` declares
  `compatible="qcom,wcn6750-bt"`, BT_EN GPIO35, sw-control GPIO61, WL_EN GPIO36.
  BT regulator supplies map to L22B (IO), S7B (AON/digital/RFACMN/RFA0p8),
  S8E (RFA1), S8B (RFA2), S9B (IPA2p2); ASD/L11C is commented out.
  DT voltage ranges: IO 1.8–2.0 V; AON/dig/RFACMN/RFA0p8 0.824–1.174 V;
  RFA1 1.872–2.040 V; RFA2 1.256–1.654 V; IPA 2.2–2.208 V.
  These are configurable ranges, not a measured operating point.
- **OBSERVED**: DTS supplies the node’s WCN6750 compatible, so this binding
  selects WCN6750-specific regulator table, not `"qcom,wcn3990"`:
  MiCode kernel `drivers/bluetooth/btpower.c:216-228,947-969`.
  The WCN6750 and QCA6390/6490 tables share the nine-entry list at `:129-150`:
  IO, AON, RFACMN, DIG, RFA0p8, RFA1, RFA2, ASD, IPA2p2, in that enable order.
  DTS comments out ASD, so its availability is board/config dependent.
- **OBSERVED**: regulator voltage requests and set-load/enable calls occur per
  table entry in order (`btpower.c:304-342,972-1013`). `bluetooth_power(1)`
  orders ICNSS2 BT pinctrl-on (when compiled), regulators, optional BT clock,
  then GPIO sequencing (`:705-745`). No deliberate inter-regulator delays in
  that loop. GPIO path holds BT_EN low 50 ms, raises it, waits 50 ms; if WLAN
  is off, it inserts 100 ms by default or 500 ms below 50°C before raising it
  (`:555-567,582-631,649`). This is source behavior, not proof the garnet
  board uses this exact DTS or build configuration.
- **OBSERVED**: GPIO35 is parsed as `qcom,bt-reset-gpio`; it is driven low/high
  by btpower (`btpower.c:538-568,582-649,685-700,1038-1055`), and logs call it
  BT_EN. GPIO61 is parsed as `qcom,bt-sw-ctrl-gpio`, set input, sampled/logged;
  if low, optional debug GPIO is asserted (`:653-684,1057-1061`). Driver does
  not drive GPIO61 as a power-enable output. “sw-ctrl” chip-selection purpose
  is not established by this code.
- **OBSERVED**: `"qcom,wcn3990"` selects a distinct five-rail table
  (SMPS 0.984 V, IO 1.7–1.9 V, core 1.304 V, PA 3.0–3.312 V, XTAL 1.7–1.9 V),
  not the WCN6750 table (`btpower.c:172-188,223-228`). No chip auto-detection
  between these compatibles is visible here: match data comes from DT
  (`:947-969`). The `BTPOWER_GET_CHIPSET` ioctl returns compatible text;
  `BTPOWER_SET_CHIPSET` stores an integer argument as `soc_id`, not detected
  silicon type (`:1319-1337`). SW_CTRL is only sampled (`:1345-1364`).
- **INFERRED**: four rails in garnet evidence may be distinct from Qualcomm
  QRD's nine logical regulator votes: several votes alias shared CX/MX supply
  S7B, while `icnss2` may manage additional WLAN/WPSS/pinctrl dependencies.
  Do not equate generic QRD rail labels/voltages with garnet PMIC rails.
- **UNKNOWN**: actual garnet board’s btpower compatible, complete supply map,
  regulator provider voltage constraints/sequence outside this driver, and
  whether ICNSS2 pinctrl calls affect BT on this build. The checked-in
  garnet DTSI itself has no BT/UART match (`garnet-sm7435.dtsi`; grep).

## Device/vendor userspace limits

- **OBSERVED**: Lineage garnet `lineage.dependencies:1-17` names kernel,
  device-tree and modules repos; its `device.mk:108-115` installs only the
  Bluetooth permissions/audio components. `proprietary-files.txt:129-145`
  lists Qualcomm BT service, init rc, implementation and audio/SAR libraries.
  It does not expose implementation source or transport settings. Device
  `rootdir/etc/init.garnet.rc` has no BT-specific startup command (grep).
- **UNKNOWN**: HAL UART path/node, ttyHS0 baud ramp, RTS/CTS, IBS enablement,
  firmware filenames/paths, BDADDR provisioning and ROM/chip logs. These
  reside in stock vendor image binaries/configs not present in the device
  source checkout. The generic Parrot WCN6750 DTS files inspected likewise
  do not bind BT to a UART. Existing garnet observations in
  `docs/informes/WIFI_BT.md:28,42,48` remain independent evidence, not proof
  of the Lineage/UT HAL configuration.

The kernel driver and generic DTS resolve the likely GPIO35 BT_EN behavior and
show GPIO61 is sampled input, plus an alternative WCN3990-compatible rail
table. They do not prove which compatible/DT overlay stock garnet uses or
recover proprietary HAL behavior. README’s UT “Working” claim remains qualified
by its 50% load/failure note (`downloads/ubports-garnet_2026-12-07/repo/README.md:18,28-33`).
