# Docs index (2026-12-08)

Start: `docs/STATUS.md` (state + next step). Rules: `AGENTS.md`. Doc procedure: `docs/DOCS_PROCESS.md`. Per-boot log: `the per-boot image history` (append-only; read the tail). Minimal recipe: `the minimal recipe history`.

## Live docs
- `docs/STATUS.md` — current state, images, next step, user decisions.
- `docs/REPLICATION_GUIDE.md` — replication (G8b minimal, G48/G59/G65 recipes, peripherals, test-signing, BT PAN/SSH, safety).
- `docs/PUBLISH_PLAN.md` — release package and approval gate (publish last).
- `docs/DOCS_PROCESS.md` — write/curate/archive docs.
- `docs/DRIVER_KIT.md` — build and install reproducible Qualcomm driver packages without redistributing vendor binaries.
- Drivers: `drivers/*/README.md|INSTALL.md`. Tools: `tools/win/`, `tools/pc/`, `tools/android/README.md`, `tools/docs_ident_diff.py`.
- Driver dirs (`drivers/`):
  - `minipep` — PEP/miniPEP power-state driver (BT clocks).
  - `ft3683touch` — touch driver (done).
  - `qcbt7180_garnet` — native BT driver package.
  - `qcipcc-patch`, `qcpmic-patch` — patched Qualcomm IPCC / PMIC binaries (battery, buttons).
  - `qcglink7280-garnet` — GLINK 7280 (SMP2P_interrupts fix for WPSS).
  - `qcipcrouter7280-garnet` — IPC router 7280 (QRTR).
  - `qcpdsr-garnet` — PDSR (WPSS parent chain; `wpssr.jsn`). Active Wi-Fi parent.
  - `qcsubsys7280-garnet` — qcsubsys 7280 WPSS parent (active `.4408`, oem33).
  - `qcwlan7180-garnet-4406` — active WCN3990 WLAN .4406/oem40 package; garnet BDF installed and read. `qcwlan7180-garnet` holds the original binary source for the patch script.
  - `garnet-amssstats` — `GarnetAmssStats` shim (`\Device\AMSSStats`, used by qcwlan7180). START/shim v2 DISCARDED 2026-12-08; service stays on the phone. Note: `docs/archive/informes/WIFI_SHIM_START.md`.
  - Obsolete Wi-Fi experiments (not in use; qcwlan7280/qcpil/qctftp/wpss-firmware packages deleted 2026-12-08): `qcwlan7280-garnet` (QMI err 94, NOT_SUPPORTED), `qcpil-garnet` (PIL driver, needs PIL_TZ), `qctftp-garnet` (TFTP provider, Plan A), `wpss-firmware-garnet` (firmware ext, Code 43 source), `garnet-smemprobe` (read-only SMEM probe; caused WHEA BSOD on G76, image deleted 2026-12-08).
- Dumps: `dumps/ramdump_*` (private, 0700); closed dumps archived in `dumps/ARCHIVED-20261208-closed-dumps.tar.xz` (see `dumps/ARCHIVED.md`); capture `docs/informes/INFORME_RECOLECCION_LOGS.md`.
- `docs/refs/` — user-provided PDFs. Not agent-curated.
- Deleted 2026-12-08 (user-approved): UEFI images G42e/G43/G66–G78 (kept: G8b/G48/G59/G65; G79 deleted 2026-12-09, superseded by clean G80), plan A driver packages, old downloads, `artifacts/bootmgfw_from_ram.bin`; `.gNN` sources kept in `the private UEFI source history`.

### `docs/informes/` (active topics only)
| Doc | Owns |
|---|---|
| `WIFI_WCN399X_PLAN.md` | Wi-Fi works automatically on G80 (clean recipe image); startup gap fixed; recipe and remaining confirmations |
| `WIFI_QCWLAN_GAP.md` | Historical startup-gap investigation and RE evidence |
| `WIFI_BRINGUP_ORDER.md` | Historical static WLFW ordering and timing |
| `WIN_CLEANUP.md` | Windows cleanup inventory + 2026-12-09 applied result (21 packages, rollback) |
| `WIFI_SMP2P_PROBE.md` | SMP2P items 0x268/0x269 probe; qcGLINK SMP2P_interrupts host 13 fix (WLFW `0x45`) |
| `WIFI_BRINGUP_HISTORY.md` | QRTR, parent and deferred-start conclusions; G67–G78 evidence and RE anchors |
| `WIFI_ANDROID_SEQUENCE.md` | Android WPSS→WLFW timeline + icnss2 DT facts |
| `MAC_AUTOSOURCE.md` | Wi-Fi MAC/BDADDR origin, provisioning and next-boot confirmation |
| `WIN_BATTERY.md` | Windows battery stack (G57/G59): IPCC/GLINK/PMIC GLINK/miniclass, DSDT nodes, qcipcc patch, registry, install/rollback, boot race |
| `ADSP_LOAD_PLAN.md` | UEFI PIL (FULL_ADSP, base for FULL_WPSS): stock-like UFS route, cfg keys, IRQ masks, memory |
| `BT_HW_FACTS.md` | BT/WCN399x hardware: LDO rails, UART pulse power-up, SW_CTRL, BDADDR, UEFI power-on (G60a–G65) |
| `PEP_MINIPEP.md` | PEP/BSRC ABI, minipep design (SE5 clocks for BT), rails map |
| `GPU.md` | GPU static study; R4 acceleration and R2 display-only routes |
| `ANDROID_FACTS.md` | hardware facts from Android collections |
| `ESP32C3_SSH_TUNNEL.md` | ESP32-C3 fallback remote link |
| `INFORME_RECOLECCION_LOGS.md` | dump capture/validation, reset reason |
| `WHEA_DUMP_METHOD.md` | Windows forensics from dumps (bugcheck, WHEA, PDBs) |
| `KMDF_TOOLCHAIN.md` | driver build toolchain |
| `NOUFS_WRITE_RISK.md` | UFS write-risk rationale |

## Archived (read only when needed)
Closed topics, moved to `docs/archive/informes/` (plain .md, same content):
- Wi-Fi (2026-12-08): `WIFI_QRTR_SERVICES.md`, `WIFI_WPSS_PARENT.md`, `WIFI_WPSS_DEFERRED_START.md` (merged into `WIFI_BRINGUP_HISTORY.md`), `WIFI_QCTREE_AUDIT_SAFETY.md`, `WIFI_QCTREE_AUDIT_REQS.md` (route G discarded), `WIFI_WPSS_PROVIDERS.md` (TFTP/PIL_TZ RE, plan A), `WIFI_WPSS_PARENT_G68-G70.md`, `WIFI_WPSS_PARENT_G71-G77.md`, `WIFI_WCN399X_PLAN.pre-g78-20261208.md`, `WIFI_WCN399X_PLAN.full-20261207.md`, `WIFI_SHIM_START.md` (G78 deferred START + shim v2 discarded, short note).
- Earlier closed topics (2026-12-07): BT_WIN_DESIGN, BT_NATIVE_RE, BT_UBPORTS_REF, BT_HW_FACTS.full-20261207, WIFI_BT (old static Wi-Fi/BT study; superseded), TOUCH_FT3683 / TOUCH_SPI_BUS / TOUCH_POWER (touch done), PMIC_SPMI_BUTTONS, QCPMIC_PATCH, BSRC_FORMAT, BATTERY_POWER, PM8350B_REGMAP, ADSP_WINDOWS_RESEARCH, VBUS_OTG (VBUS works G59), UEFI_VBUS_STUDY, AUDIO (parked), PERIPHERALS_DRIVERS, P7_VERIFIER_HANG. Goal-phase history: `docs/archive/GOAL_HISTORY.md`.
Older merged/snapshot material: `docs/archive/INDEX.md`.
