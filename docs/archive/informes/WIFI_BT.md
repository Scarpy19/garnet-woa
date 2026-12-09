# Wi-Fi + Bluetooth — owner (feasibility, 2026-11-30)

> **Correction 2026-12-07:** Android HAL identifies BT as Cherokee/WCN399x-class (product `0x0a`, ROM `0x0302`), not the previously inferred WCN6750; `msbtfw11` existence does not prove use. `adrastea` is a WCN3990 platform name, not merely legacy naming. Wi-Fi physical identity and WPSS dependency require re-evaluation; evidence and limits: `BT_HW_FACTS.md`.

Status: **not started on Windows** (current BT link uses an external USB BT dongle, not the phone radio).
Offline feasibility only. Merged from root `WIFI_DEEP_RESEARCH.md` + `BLUETOOTH_DEEP_RESEARCH.md`
(Brave; originals in `docs/archive/2026-11-30-docs-snapshot-pre-wifibt.tar.xz`) + local evidence.
Static inputs: `downloads/wifibt_infs_20261130/*` + `collect/2026-11-30-*.md`.
Pre-edit snapshot: `docs/archive/2026-11-30-docs-snapshot-pre-wifibt-infs.tar.xz`. No device access; no image built.

## Windows packages (static, 2026-11-30)

OBSERVED (untrusted public CABs, extracted only; `INVENTORY.txt:1-8`, `SOURCES.txt:7-25`, `SHA256SUMS.txt`):
40 CABs from WOA-Project/Qualcomm-Reference-Drivers @ `ad6e472836d40d6ba81855e57bbd3c7c0522735f`
(7280_WINDOWS_CLS/200.0.15.0: 14; 8280_QRD/200.0.68.0: 12; 8380_CRD/200.0.57.0: 14). No binary executed.

| Chain | Evidence | Contract |
|---|---|---|
| Wi-Fi | `WIFI_ANALYSIS.md:8-38`, `HARDWARE_IDS.txt:11-15` | `qcsubsys_ext_wpss7280.inf` Extension for parent `ACPI\VEN_QCOM&DEV_0AE2&SUBSYS_{CRD,IDPS,IDP}07280` creates `WPSS\VEN_QCOM&DEV_0A28` child `QWLN` (UID 0, `WaitForD0Entry=1`); `qcwlan7280.inf` binds `qcwlan7280.sys` (SHA-256 `09dd99c2ec0bac3f544ce8a468c66f92815e4c2d0369c7c3e25a85caa9d87f99`, `:81-85`) to that WPSS child. `qcwlan_ext_wpss7280.inf` also attaches to PIL `DEV_06E0`/PDSR `DEV_06DF`; `qcipcrouter7280.inf` binds `ACPI\QCOM0A0D` with an IPCRTR **wpss** transport. |
| BT | `BT_ANALYSIS.md:9-28`, `HARDWARE_IDS.txt:8-9,12` | `qcuart7280.inf` binds `ACPI\QCOM0A16` (KMDF 1.33, 4 BSRC_UART configs) → `qcbtfmuart_hsp7280.inf` binds `ACPI\VEN_QCOM&DEV_0A6B&SUBSYS_{QRD,MTP,CDP,IDP,CRD}07280`, copies `msbtfw11.tlv`, `msnv11.bin`, `BSRC_BT.bin` (PEP config) → `qcbtaddvscregistry7280.inf` binds `QCA_SHB\UART_H4`, includes `bth.inf`/BthMini, `VsMsftOpCode=0xFD70`. Default/target 115200/3200000, `ExplicitRtsWakeup`, `RadioGPIOControled`. No SerCx2 import (`BT_ANALYSIS.md:74-89`). |

- Missing from the 40 CABs: generic `qcsubsys`/PIL, `qcsmp2p`, `qcglink`, `qcipcc`, `qcwpsspil`, `qcqrtr` packages (`INVENTORY.txt:7`, `WIFI_ANALYSIS.md:36-38`). A miniport/transport INF match cannot create the WPSS child or own the subsystem.
- Donor ACPI pattern, **not garnet values**: Galaxy Book2 Go (SC7280) DSDT `downloads/adsp_acpi_reqs_20261129/dsdt/misc_samsung-galaxybook2-go_DSDT.dsl`: `WPSS` HID `QCOM0AE2` (`:13413-13442`) + child `QWLN` (`:13445-13627`); `UAR8` HID `QCOM0A16` 4-wire (`:12899-12967`); `BTH0` HID `QCOM0A6B` with `UartSerialBusV2` 115200/8N1/hardware flow control + GpioIo (`:23122-23161`); PEP `_DSM` fn1 subsystem `{"wpss",1,7}` (`:3118`), fn7 returns `WPSS._STA` (`:3217-3222`). `ACPI_WIFIBT_MAP.md:22-39,57-73` adds WPSS `_DEP`/GSIVs and X1E contrast. Do not transplant IDs, MMIO, IRQs or memory.
- Contrast only: 8280 is PCIe `PCI\VEN_17CB&DEV_1103` (`HARDWARE_IDS.txt:26`); 8380 MSL is `WPSS\VEN_QCOM&DEV_0C28` under parent `DEV_0D14` (`HARDWARE_IDS.txt:40-42`, `WIFI_ANALYSIS.md:106-115`); Lenovo WCN7850 DSDT is PCIe-only (`ACPI_WIFIBT_MAP.md:41-55`).

## Firmware match (static)

OBSERVED (`FIRMWARE_MATCH.md:4-10`; sizes re-checked against `vendor_firmware.tar`):
garnet ships two WLAN WPSS sets — `adrastea/` (220 files; `wpss.mdt` 4684, `wpss.b06` 4,715,708; `WLAN.HL.3.4.3-00347.2-QCAHLSWMTPLZ-1.44046.4.47379.2`) and `qca6750/` (37 files; `wpss.mdt` 4364, `wpss.b06` 5,803,624; `WLAN.MSL.2.0-00923.1-QCAMSLSWPLZ-1`). The 7280 package ships monolithic `wpss.mbn` 7,242,544 (`WLAN.MSL.1.0.1-01350.3-QCAMSLSWPLZ_WP-1`, `QCAHNAWPMSLKODIAKQ`); 8380 MSL `wpss.mbn` 7,263,024. Zero same-name file hashes match. Windows INF copies its own `%13%` firmware, not garnet's.
BT: garnet `msbtfw11.tlv` 190,496 / `msnv11.bin` 6,346; 7280 162,300 / 5,867 (+ `.b01/.b09/.b0a`). Version strings `BTFW.MOSELLE.1.1.1-00212-MSL_PATCHZ-1` PF=WCN6750 ROM=0101 (garnet) vs `...1.1.0-00513...` (7280) vs HAMILTON/HSP for 8380. Reusing garnet firmware needs modular→monolithic repackaging plus NVM fragments, not a swap.

## WPSS UEFI PIL option (built in G66; boot pending)

> Supersedes the earlier "dormant / NOT built" claim: G66 adds `FULL_WPSS` to `[RETAIL]` and calls `ProcessPilImage(L"FULL_WPSS")` (recipe:413). Current owner: `WIFI_WCN399X_PLAN.md`.

- OBSERVED `uefipil.cfg:23-28`: `[RETAIL]` allows only `ImageFv` and `FULL_ADSP`; `[AUTO]` empty. Dormant `[FULL_WPSS]` (`:109-120`): `Type=elf_split`, `PartiLabel=modem_a`, `ImagePath=\image\wpss`, `SubsysID=6`, `ResvMemoryStart=0x85300000`, `ResvMemorySize=0x01900000`, `ImageLoadInfo=Yes`, `OverrideElfAddr=Yes`, proxy GUID `45654140-778e-4384-8eec-703fdace3172`. `CORE_WPSS` at `:187-198`. PILDxe uses SCM `0x02000201/202/205`; ADSP precedent in `ADSP_LOAD_PLAN.md:71-107,143-151` and `WIN_BATTERY.md:28-34`.
- INFERRED (`collect/2026-11-30-wpss-pil-feasibility.md:54-91`), **implemented in G66**: one-feature FULL_WPSS PIL after ADSP in the proven read-only one-shot path; no `[AUTO]`, no ACPI/Windows changes. A PIL return proves only TZ/PIL acceptance, **not** WPSS readiness or Wi-Fi. Current gate: `WIFI_WCN399X_PLAN.md` § "Minimal ordered gates and first image".
- UNKNOWN/risks: TZ acceptance with PAS ID 6, DSP-ready handshake absence (watchdog/battery cost), WPSS IPCC/interrupt masking (KEP masks only ADSP SPIs `0x105..0x107`), carve-out confinement in the final Windows memory map, later driver restart/free (`wpss-pil-feasibility.md:68-79`). The 7280 extension sets `UefiLoadedSubsysDetectionStatus=1` (skip UEFI-loaded check; `WIFI_ANALYSIS.md:62-73`) — no demonstration of attach-to-UEFI-loaded WPSS.

## Linux reference and effort ranking

Pointer: `collect/2026-11-30-wcn6750-linux-ref.md` (OBS/INF/UNK tags; upstream URLs at `:4-14`). ath11k AHB + WPSS remoteproc (`:16-27`), hci_qca/btqca UART flow (`:29-36`), ranked host work (`:38-41`). Wi-Fi: PIL/TZ `wpss.mdt` pas-id 6 → QMI/WLFW over QRTR/SMEM+IPCC/GLINK → AHB windows + 9 CE rings + MSA/CE DMA/IOMMU → BDF/regdb → SMP2P WoW → NDIS. BT: segmented rampatch/NVM VSC download → 115200→3.2 M UART with RTS/CTS + GPIO/rails → HCI IBS (can be disabled) → MSFT opcode/BDADDR → miniport. Items Wi-Fi 1-3 are far harder than all BT work. Garnet is a vendor split (icnss2 + WPSS), so mainline DT is not copyable (`:43-49`).

## Garnet DTS resources (pointer, not duplicated)

Full table: `collect/2026-11-30-wifibt-dts-facts.md`. Key OBSERVED values: icnss `0x22800000/0x800000`, SID `0x4c0`, MSA `0x82a00000/0x300000` (`:9-18`); WPSS MMIO `0x8a00000/0x10000`, carve-out `0x85300000/0x1900000`, wdog GSIV 619, GLINK/IPCC client 24 (`:41-54`); BT HS UART `0xa94000/0x4000`, GSIV 390, wake GPIO 17, sw-ctrl GPIO 61 (`0x3d`) + rails `0x2af/0x2a8/0x2bd/0x2b6` (`:56-69`). `DSDT.usb5.g59.src` has IPCC/GLINK/RPEN but no SMP2P, QUP UART, BT, WLAN or WPSS node (`:81-93`).

## Discrepancies resolved 2026-11-30 (OBSERVED unless marked)

| # | Verdict | Evidence and corrected value |
|---|---|---|
| a BT UART | **RESOLVED** (physical radio link UNKNOWN) | `98c000` is the console: `garnet.dts:16` `stdout-path`, `:360` `serial0`, `:15398` `qcom,msm-geni-console`, bootargs `:17` `console=ttyMSM0`; `a94000` is `qcom,msm-geni-serial-hs` (`:16136`), alias `hsuart0` (`:361`), `ttyHS0` in stripped dmesg `:612`, `msm_serial_geni0` hwirq 390 in `irq_map.txt:5980` (DTS `:16139` SPI `0x166`), wake GPIO 17 (`irq_map.txt:3648-3659`, DTS `:16139`). `bt_power` binds `soc:bt_wcn3990` (`driver_bindings.txt:356`; DTS `:27132-27143`). No DT phandle binds the BT node to either UART, so the radio↔HS-UART link stays INFERRED; the ACPI map's two-candidate list is unbound (`ACPI_WIFIBT_MAP.md:18-20`). |
| b Memory | **RESOLVED** | Garnet WPSS load/carve-out = `0x85300000/0x01900000` (`garnet.dts:125-129`, phandle `0x15c` used at `:7803`; `uefipil.cfg:116-117`). WLAN MSA = `0x82a00000/0x300000` (`garnet.dts:113-117`, phandle `0x492` used at `:27113`). `0x08a00000` is WPSS **MMIO** (`garnet.dts:7799-8002`), not a load address — `WIFI_ANALYSIS.md:28-31,122-123` compared it to donor PIL `0x84800000` (`qcwlan_ext_wpss7280.inf:66-69`). `FIRMWARE_MATCH.md:4` qca6750 ELF entry `0x85300000` is consistent with the carve-out; Linux ref `:46` already separates MSA from WPSS RAM. |
| c WLAN FW / chip | Firmware **RESOLVED**; chip identity **UNRESOLVED** | Android runs **adrastea**, not qca6750: `adrastea/wpss.mdt` boot (dmesg `:3380-3385`), `adrastea/regdb_xiaomi.bin` (`:3545`), `adrastea/bd_n16g.bin` (`:3563`), `qca_cld3_adrastea` (`:2800`), `WLAN FW is ready` (`:4514`), build `34367fff` (`:4534`), board id 0/version `1a` (`:4535`); tar has 220 adrastea vs 37 qca6750 files, no qca6750 path in dmesg. For WCN6750-class: `msbtfw11`/`msnv11` PF=WCN6750 ROM=0101 (`FIRMWARE_MATCH.md:9`), 7280 miniport string `TARGET_TYPE_QCA6750` (`WIFI_ANALYSIS.md:94`), WPSS/icnss2 topology. Against proof: adrastea is HL (not MSL) branch, kernel config `# CONFIG_CNSS_QCA6750 is not set`, and no chip_id/soc_id numeric read was captured. |
| d IRQ count | **RESOLVED: 12** | `garnet.dts:27104` has 12 interrupt triplets (SPI `0x185,0x19d,0x1a0,0x1a1,0x1b2,0x1b3,0x1b6,0x1b7,0x1b8,0x1c3,0x1c5,0x1c6`); `irq_map.txt:2754-2994` shows `WLAN_CE_0`…`WLAN_CE_11`; `wifibt-dts-facts.md:18-28` maps GSIV 421–486. Linux ref `:45` "11 IRQs" is WRONG (superseded). GSIV=SPI+32 is consistent, not a conflict. |
| e Segment counts | **RESOLVED** | `FIRMWARE_MATCH.md:4` "b00..b10" is a shorthand: adrastea has b00–b08 + b10 (no b09); qca6750 has b00–b10 + b12 (no b09/b11), verified from `vendor_firmware.tar`. No dropped files. |

## Feasibility and ranked blockers

| Target | Verdict | Why |
|---|---|---|
| BT over UART | **Most plausible** (medium; not ready to boot) | Matching `msbtfw11`/`msnv11` payload, complete local 7280 controller+transport chain, all host-visible over UART (`BT_ANALYSIS.md:105-118`). |
| Wi-Fi / WPSS | **Possible but long** (high risk) | Needs WPSS PIL/TZ + SMP2P/GLINK/QRTR + ICNSS QMI + BDF + NDIS; no generic PIL/GLINK/SMP2P CAB in set, incompatible FW packaging (`WIFI_ANALYSIS.md:117-137`). |

Ranked blockers: (1) PEP/power sequencing (BSRC binaries, GPIO 61 + four rails, WPSS cx/mx) — decode before any enable; (2) WPSS PIL/TZ acceptance and Windows ownership vs UEFI-loaded attach; (3) exact garnet ACPI contracts/HIDs, QUP UART routing, CE IRQs, SMP2P/IPCC/GLINK resources and SMMU SIDs; (4) firmware/NVM chip-ID, board selection and MAC/regdb; (5) closed miniport/SoC checks.

## Next checks (static first; no device writes)

1. Decode BSRC_BT.bin / BSRC_UART_* and PEP `_DSM` power resources against `pm6450_l22/l14`, `pm6150l_l10/l1`; keep the USB BT dongle as the sole active adapter.
2. Statically derive garnet WPSS/QWLN/BTH/UART ACPI descriptors from DTS + donor shape; leave radio children `_STA=0`.
3. Resolve PILDxe PAS ID 6 / split-ELF auth path and `UefiLoadedSubsysDetectionStatus`; no image build until then.
4. Finish binary-level RE of firmware chip-ID branches and NVM board selection; do not patch MMIO bases without evidence.
5. Only after 1-4, propose a single-variable diagnostic image with transcribed screen lines; never write Android partitions or UFS NV.

## Brave research (UNVERIFIED; superseded where local evidence contradicts)

- Wi-Fi report: WCN3990 (`adrastea`) over SNOC; no WCN3990 Windows ARM64 package found; PCIe WCN6856/685A packages not candidates. Superseded: WCN6750-class identity → `BT_HW_FACTS.md` (Cherokee/WCN399x); package candidates → `WIFI_WCN399X_PLAN.md` (7180/850/8180 HL); `qcabd.inf` applicability UNKNOWN.
- BT report: FastConnect 6700/WCN6750, **USB** transport, firmware `msnv11.bin`, rampatch, NVM, `BTFW.mbn`; no signed package found. Local evidence contradicts USB: transport is UART.

## Sources

- Brave Wi-Fi transcript (conversation `09dc2b69a5193104638bcca9f9a2d3753995`):
  https://search.brave.com/ask?enable_research=true&q=Research+Wi-Fi+driver+support+for+Windows+11+23H2+ARM64+on+the+Xiaomi+Redmi+Note+13+Pro+5G+%28garnet%29%2C...&conversation=09dc2b69a5193104638bcca9f9a2d3753995
- Brave BT transcript (conversation `09dcfceb4461a7816d863f3f16765c31cd89`):
  https://search.brave.com/ask?enable_research=true&q=Research+Bluetooth+driver+support+for+Windows+11+23H2+ARM64+on+the+Xiaomi+Redmi+Note+13+Pro+5G+%28garn...&conversation=09dcfceb4461a7816d863f3f16765c31cd89
- Reports: `downloads/wifibt_infs_20261130/*.md`, `collect/2026-11-30-*.md`, `collect/android_full_20261127T200050Z/`, garnet DTS + `uefipil.cfg`.
