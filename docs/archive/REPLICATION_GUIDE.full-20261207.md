# Replication guide — Windows 11 23H2 ARM64 on `garnet` from USB

**Goal (reached 2026-11-26):** Windows 11 23H2 ARM64 (build 22631.2715) desktop on a
Xiaomi Redmi Note 13 Pro 5G (`garnet`, SM7435-AB), booted from an external USB drive via
a Mu-Silicium v4.1 image loaded in RAM with `fastboot boot`. Source: user observation,
`docs/informes/INFORME_HANDOFF_ID24.md` §34 (archived, see `docs/archive/INDEX.md`).

Phase 2 (ongoing): peripherals (GPIO, SPMI/PMIC, buttons, touch) and recipe publication.
Current state and next step: `docs/STATUS.md`. Per-boot authoritative log:
`the per-boot image history`.

Evidence tags used below: **PROVEN** (isolated, single variable), **BUNDLED**
(introduced with other changes, not isolable), **CARRIED** (present, never isolated).

---

## 0. Safety rules (non-negotiable)

- **Never write internal UFS or the external USB.** No flashing, EDL/Firehose/QFIL,
  `rawprogram`, `erase*`, NV/persistent UEFI vars, Android/recovery/bootloader changes.
  Firmware runs from RAM only (`fastboot boot`). NOUFS kept in the recipe (stock
  `UFSDxe` would write `LOGFS` — `docs/informes/NOUFS_WRITE_RISK.md`).
- **Never reset the device while a dump is pending.** Use the audited `qdl` build
  (reset call removed from `src/sahara.c`, SHA-256
  `e0474abc2537f86347d7cd6369a57372368ae670a04b1c897bef39e3c39d24fe`). If Sahara waits
  for EDL or errors, physically re-enumerate the USB cable — don't reboot "to unblock it".
- **Dumps are private.** New `0700` dir per capture (`umask 077; mkdir -m 700 …`); never
  reused (files opened `O_TRUNC`); never uploaded or shared.
- **Windows USB is touched only from the running Windows** (drivers/registry/bcdedit),
  not offline DISM. No restore points — the user reinstalls if broken. Version fixed to
  23H2.
- **One variable per image.** Analyze the previous boot/dump before compiling the next.

---

## 1. Requirements

| Item | Value used |
|---|---|
| Phone | Xiaomi Redmi Note 13 Pro 5G `garnet`, SM7435-AB, unlocked bootloader, `fastboot` accessible |
| USB drive | SanDisk 3.2Gen1 Ultra Flair, VID/PID `0781:5591`, ~57.3 GiB (not an SSD) |
| Dock/hub | Powered hub with its own PSU + PD from the PC (phone's USB-C gives **no VBUS in UEFI** on non-ADSP images; G59 can use an unpowered hub — §4). Windows USB on a USB 3.0 Type-A port |
| Phone port | USB-C is **USB 2.0 only** (no DP Alt Mode, no USB3) — hardware limit |
| Peripherals | USB mouse + on-screen keyboard for OOBE (touch has no driver yet in the minimal recipe) |
| PC | Linux, `fastboot`/`adb`, `git`, LLVM/clang 21, `aarch64-linux-gnu-objdump`, `llvm-objcopy`, Python. Separate Windows PC + Rufus to write the USB |

### 1.1 Toolchain and firmware tree

Build tree: `sources/Mu-Silicium-v4.1` (Mu-Silicium v4.1, HEAD
`6b3d90b79e191e08171bfedd3980234a7e49d340`). Submodules per
`the per-boot image history` header.

- Isolated Python env: `.venv-build/bin/python` (Python 3.14, `python-registry`,
  GitPython, antlr4 runtime). Toolchain `CLANGPDB` with
  `CLANGPDB_AARCH64_PREFIX=aarch64-linux-gnu-` and LLVM 21 clang/lld.
- Clone submodules with `--recurse-submodules --shallow-submodules`. Do not pass `-c`
  (clean) or `-u` (update) to the build script.
- **Critical:** `Silicium-ACPI/Platforms/Xiaomi/garnet/` is **untracked** inside its
  submodule — copy the directory; `git checkout` of the submodule commit won't restore it.

### 1.2 Published repo (2026-11-26)

```sh
git clone --recursive -b garnet-windows https://github.com/Scarpy19/Mu-Silicium
```
Submodules point to their own `garnet-windows` branches (Silicium-ACPI, Device-Binaries,
mu_basecore, mu_plus). Details: the publication report.

### 1.3 Windows USB

ISO: Windows 11 23H2 ARM64 build 22631.2715. Written with Rufus, "Windows To Go" mode
("Windows To Go" describes the media only — Microsoft retired the WTG product in 10 2004),
GPT, NTFS. Verified read-only in
`docs/informes/INFORME_USB_SOLO_LECTURA_20261125.md` (archived, see `docs/archive/INDEX.md`). **Gap:** exact Rufus/BCD steps and
`install.wim` index were not recorded — a from-scratch USB needs a USB mouse/keyboard in
the dock and repeated `fastboot boot` through each "Getting ready" restart.

---

## 2. Minimal verified recipe

Authoritative: `the minimal recipe history`. Reference image:
`Mu-garnet-g8b.img`, SHA-256 `51b1854c2d4007f8765e849346281b86bd16a09174904b93e245e1f9136fff23`
(desktop, 8 cores, USB/Ethernet OK, RAM stress OK, shutdown/restart/standby OK, >30 min
idle screen-off with no watchdog). Verify with `sha256sum` against
`sources/Mu-Silicium-v4.1/Mu-garnet-g8b.img`.

Summary of changes (full diffs: the minimal-recipe main diff,
`Binaries.diff`, `acpi-garnet.tar`):

| Change | Why | Evidence |
|---|---|---|
| `MemoryMapLib.c`: remove fake `Conv` RAM `0x10000000–0x107FFFFF`; add HYP Region, XBL Log, WLAN FW, Global Sync, TZApps Front; MTE Reserved → Conv | Fake RAM had no backing DRAM; target page walk (`TTBR0`) aborted in bootmgfw | Removal **PROVEN**; new regions audited vs DTS |
| `DXE.inc`/`APRIORI.inc`: drop `UFSDxe`/`SdccDxe` (NOUFS) | Required by safety rule | kept by user decision |
| `garnet.dsc`/`garnet.fdf`: `AcpiTables.inf` + ACPI drivers, `PcdDebugPrintErrorLevel=0x80000002` | ACPI required for kernel; debug level cosmetic | **BUNDLED** |
| KEP re-enabled (`KernelErrataPatcherLib`, `ErrataPatchesLib`) | Without it `mrs actlr_el1` in winload/kernel is unpatched and the kernel doesn't boot | **BUNDLED**, required |
| `UsbConfigDxe.efi`: forced host mode at all decision points (hash `f6f50a35…`) | Port stayed UFP, no VBUS; blocks enumeration without a powered hub | **PROVEN** |
| ACPI `DSDT.usb5`: `USB0` generic `PNP0D10`, `_DSM` fn0→`0x41`/fn6→`1`, `_CCA=0`; **no `_LPI`**; `APIC` (efficiency 0/1), `FACP`, `GTDT`, `PPTT` (2 clusters, no caches) | `PNP0D10` needed for `usbxhci`; fn6=1 avoids 64-bit MMIO abort/watchdog; `_CCA=0` fixes DMA coherency BSOD 0x7B | each **PROVEN** individually (see recipe README) |

`_LPI` (CPU C3 idle state) was **withdrawn 2026-11-27**: crashed with a watchdog after
~10–24 min idle (G13/G14). G8b is the minimal-recipe image; the phase-2 recipe with
peripherals/touch + ADSP battery is G59 (§3; G48 = same without ADSP).

Dropped as unnecessary vs the original Goal image (G1–G5 isolation): NX bypass, `BmBoot`
path override, `SecurityStub` auth bypass, `MsBootPolicy` NVRAM-skip, `UsbConfigDxe` EBS
nop, `XhciPciEmulationDxe` `PciIo->Map` cave, DTS/DTB host-mode edits, `uefiplat.cfg` CPU
Vectors removal, `LargeAddressLoad`, `UsbMassBoot` prints.

---

## 3. Phase 2: peripherals (current state)

Full detail and per-boot evidence: `docs/STATUS.md`, `the per-boot image history`
(index at top maps image tags to results). Summary as of 2026-11-29:

- **GPIO (TLMM):** DSDT `GIO0` (`QCOM0A0C`, `Memory32Fixed(0x0F100000, 0x300000)`, IRQ 240,
  `Method OFNI` → buffer `{0x8D,0x00}`) + Windows driver `qcgpio7280`. Working.
- **SPMI:** DSDT `QCOM0C0B` → `qcspmi8380` with garnet CONF (APIDs `0x300`/`0x100`; bytes
  8–11 still X1E placeholders, unexercised). Working.
- **PMIC:** DSDT `QCOM0A2B` (PMCF SIDs 0,1,3,4,5,6) → `qcpmic7280`. Working.
- **PMIC GPIO:** DSDT `PM01`/`QCOM0A2D` (IRQ `0x201`) → `qcpmicgpio7280`. Working.
- **Vol+:** G48 carries BTN1 pin `0xC1`; it requires the signed qcpmic7280 PM6450 patch. Obtain/install/verify/recover only via `drivers/qcpmic-patch/README.md`; rationale is `docs/archive/informes/QCPMIC_PATCH.md`.
- **Battery:** **works in Windows on G57** via UEFI ADSP PIL + GLINK stack; owner `docs/informes/WIN_BATTERY.md` (charge history `docs/archive/informes/BATTERY_POWER.md`). See §3.2.
- **Buttons:** `ACPI0011` nodes via `PM01` pins 7 (power, PON `kpdpwr`) and 6 (vol−, PON
  `resin`) work. Vol+ (PM6450 GPIO1, pins `0xC0`/`0xC1`) rejected by `qcpmicgpio7280`
  (Code 10 `0xC000009E`): PM6450 REVID `51/4D` is not accepted by `qcpmic7280` (G46), so
  its slot is unregistered; correct pin is `0xC1` (`0x40` = PMK8350 RTC alarm, do not use).
  Fix done (G47+): see `drivers/qcpmic-patch/README.md` for obtain/patch/install/verify/recovery steps.
- **GPI:** DSDT `QGP1`/`QCOM0A88` (12 GPII IRQs) → `qcgpi7280`, publishes
  `{8574A19C-…}`. Working. Touch's QUPv3 SE (wrapper1 local SE3, global SE9,
  `0xA8C000`) is **GPI-DMA only** (`GENI_IF_DISABLE_RO=1`, FIFO present but blocked).
- **SPI:** DSDT `SP12`/`QCOM0C0E` (`_DEP {PEP0, QGP1}`, `_STR "QUP_1_SE_3"`, `_UID 0x0C`)
  → `qcspi8380`, working **thanks to `drivers/minipep`** (our own KMDF driver): publishes
  the `{55BECA03-…}` provider interface, serves BSRC QI `{A0E1DD36-…}`, and acts as a
  PoFx PEP plugin (ACPI `PEP0`, HID `GRNT0001`) with one perf state at 19.2 MHz (the UEFI
  `KepTouchClocks` rate). `qcspi8380` needs `SpiSerialBus` **V1** (`RevisionId=1`) in the
  ACPI node — V2 is rejected (`docs/archive/informes/TOUCH_SPI_BUS.md`).
- **Touch (FT3683G, working):** `drivers/ft3683touch` (port of MIT FT3658-Touch) with
  **G43 image**; current driver **1.0.16.2** (signed `147a3783…`, installed/verified on G48;
  history in `docs/archive/informes/TOUCH_FT3683.md`). User test OBSERVED 2026-11-28 on 1.0.10.1 `f1743233…c2d95`: taps at 4 corners + centre,
  drag, 2- and 5-finger gestures; 1.0.16.2 Started + HID OK. ACPI `TCH0`/`FTTS3683` needs
  `SpiSerialBus` V1; UEFI recipe = apps-SMMU SID `0x403`/`0x416` map, IOVDD SID4 GPIO3,
  RPMh AVDD 3.224 V vote at ReadyToBoot. Four driver faults fixed in 1.0.10.0/1.0.10.1
  (ISR storm self-deadlock, signed HID Y max + chip-pixel coords, missing finger-up,
  teardown); see `docs/archive/informes/TOUCH_FT3683.md` and `drivers/ft3683touch/INSTALL.md`.

### 3.2 ADSP battery path (pointer only; no detail duplicated)

Recipe image: `Mu-garnet-g59.img` `27f02bc5…` (G57 minus DIAG probes; screen
`KEP: adsp=0` = ADSP started). After installing the driver chain run
`tools/win/Set-GarnetGlinkBootFix.ps1 -Install` (boot-order safety net). Firmware route (stock-like UFS, PIL
`FULL_ADSP` from `modem_a`, partition-record install, IPCC IRQ mask):
`docs/informes/ADSP_LOAD_PLAN.md`. Windows driver chain, registry profile,
install/rollback and the qcGLINK boot-order race: `docs/informes/WIN_BATTERY.md`;
patched qcipcc bytes: `drivers/qcipcc-patch/README.md`. Do **not** enable
qcsubsys/qcpil (would restart the UEFI-loaded ADSP); no UFS writes beyond the
stock path, no offline DISM; full image hashes/roles in `docs/STATUS.md`.

Images: `Mu-garnet-g65.img` (`67a1651d…`, **current BT recipe**: G64 + BT summary after `adsp`), `Mu-garnet-g59.img` (`27f02bc5…`, phase-2 ADSP + battery recipe), `Mu-garnet-g48.img` (`d54d3751…`, recipe without ADSP: clean G43 KEP + G47 BTN1 `0xC1`), `Mu-garnet-g8b.img` (`51b1854c…`, minimal recipe, no touch),
`Mu-garnet-g42e.img` (`005be22a…`, DIAG reference). G46/G47, G49–G54*, G56–G56f, G57, G58, G60a–G63 deleted;
hashes and results in the per-boot log. Image state owner: `docs/STATUS.md`.

**Windows settings (after first desktop, optional but used on garnet):** `AutoReboot=0`,
`chkntfs /x C:`, hibernate off, WU pinned to 23H2 without drivers/auto-reboot, driver
search off — exact commands and rollback: `tools/win/garnet_settings_20261128.md`.

### 3.1 Test-signed driver install (minipep / ft3683touch)

Both drivers are KMDF, built with `drivers/<name>/build.sh` (clang-cl + lld-link + WDK
NuGet, `tools/kmdf_toolchain/`), embedded-signed with the test certificate
`CN=GARNET TEST SIGNING 2020` (`drivers/minipep/cert/testcert2.{cer,pfx}`, back-dated
2020–2040 — the device's RTC lags real time, so a cert with a recent `NotBefore` can be
rejected). Test-signing is **ON** on the device; Secure Boot is off.

Full step-by-step (certificate import, catalog build/sign, `pnputil` install, registry
diagnostics): `drivers/minipep/INSTALL.md` (first driver — imports the cert) and
`drivers/ft3683touch/INSTALL.md` (reuses the cert, do not re-import). Short version, run
elevated over SSH in the staging folder:

```powershell
# once per device (reboot required):
bcdedit /set testsigning on   # then reboot, reconnect SSH
Import-Certificate -FilePath .\testcert2.cer -CertStoreLocation Cert:\LocalMachine\Root
Import-Certificate -FilePath .\testcert2.cer -CertStoreLocation Cert:\LocalMachine\TrustedPublisher
Import-PfxCertificate -FilePath .\testcert2.pfx -CertStoreLocation Cert:\LocalMachine\My -Password (Read-Host -AsSecureString 'PFX password')

# per driver, staging folder with <name>.inf/.sys only:
$cert = Get-ChildItem Cert:\LocalMachine\My | ? Subject -eq 'CN=GARNET TEST SIGNING 2020' | select -First 1
New-FileCatalog -Path . -CatalogFilePath .\<name>.cat -CatalogVersion 2.0
Set-AuthenticodeSignature -FilePath .\<name>.cat -Certificate $cert -HashAlgorithm SHA256
pnputil /add-driver .\<name>.inf /install
```

`New-FileCatalog` makes a generic SHA-2 catalog, not an `Inf2Cat` driver package catalog;
it has worked for both drivers under test-signing so far. If `pnputil` ever rejects it,
stop and reassess rather than inventing a workaround.

**Live replacement of a running Ft3683Touch device:** do not install straight over it —
PnP query-remove crashes the running stack (`0xCA` ×3 + DRIVER_POWER_STATE_FAILURE in
1.0.7.0/1.0.9.0), and `ConfigFlags 0x20` reinstall-on-boot does not avoid it. Either boot
g8b (no touch ACPI node → phantom device), `pnputil /delete-driver oemNN /uninstall`, then
boot G43, or run `pnputil` from a SYSTEM scheduled task (OpenSSH kills `Start-Process`
children at session end). Always `Write-VolumeCache C` after staging: a BSOD loses
unflushed writes on USB (INF/oem files). First clean live swap was 1.0.10.0 → 1.0.10.1
(`EXIT=0`, no BSOD). Step-by-step live swap (catalog must cover INF+SYS, SYSTEM task,
`>>install.log echo EXIT=%ERRORLEVEL%`): `docs/archive/informes/TOUCH_FT3683.md` §Live swap procedure.

---

## 4. Build and boot

```sh
cd sources/Mu-Silicium-v4.1

# BootShim
(cd BootShim && clang --target=aarch64-linux-gnu -c BootShim.S -o BootShim.elf \
  -DREQUIRES_KERNEL_HEADER=1 -DFD_BASE=0xa7100000 -DFD_SIZE=0x300000)
(cd BootShim && llvm-objcopy -O binary BootShim.elf BootShim.bin)

# Firmware (stuart build, DEBUG/CLANGPDB, wrapped with mkbootimg)
export CLANGPDB_AARCH64_PREFIX=aarch64-linux-gnu-
.venv-build/bin/python build_uefi.py -d garnet -r DEBUG -m 0

sha256sum Mu-garnet.img
fastboot devices
fastboot boot sources/Mu-Silicium-v4.1/Mu-garnet-g59.img
```

`fastboot boot` does **not** persist: after every Windows reboot the phone returns to
Android and the command must be repeated. Connect the USB drive to the powered dock
**before** booting. `build_uefi.py` re-applies upstream `Mu_Basecore` patches
(`Resources/MuPatches/*`) — not part of this recipe's diff.

**Unpowered-hub option (G59 only):** the clean G59 recipe can run from a plain unpowered
hub — the phone sources VBUS via the UEFI-loaded ADSP charger FW. `fastboot boot` G59 with the
PC cable, swap to the unpowered hub at the boot menu, wait ~10 s → USB Storage; never unplug
the hub while Windows runs. PD hubs: change the charger with Windows off (unplug can BSOD 0x7B;
USB selective suspend OFF mitigates — `tools/win/garnet_settings_20261128.md`). Owner/procedure: `docs/archive/informes/VBUS_OTG.md` (Verdict).

**Every compiled image:** give the user the SHA-256, the exact `fastboot boot` command,
and the short list of DEBUG screen lines to transcribe for that build (prefix, expected
value, what it proves) before/with the hash — ask for the transcribed text before any
photo. See `the minimal recipe history` and `the per-boot image history`
for the lines used historically (`CALLING ENTRYPOINT`, `[KEP] …`, `DIAG: ExitBootServices
…`, `TCLK …`, `TPIN: …`, etc. depending on what the image diagnoses).

First boot / expected result: fastboot → UEFI DEBUG lines → Windows logo/spinner →
"Getting ready" (several automatic restarts — repeat `fastboot boot` each time) → OOBE
(mouse + on-screen keyboard; touch driver ships with the phase-2 recipe image G59 +
`drivers/ft3683touch`, not with the minimal g8b) → desktop,
8 cores, 8 GB RAM (2 GB "hardware reserved", cause not investigated).

---

## 5. PC↔Windows link (BT PAN + SSH)

- Phone: native BT PAN radio; BT MAC `<GARNET_BT_MAC>` (paired). ESP32 remains fallback.
- PC: `sudo python3 -I tools/pc/bt_nap.py --dial <GARNET_BT_MAC> --dial-minutes 0` —
  dials the phone's PANU (BNEP, L2CAP PSM 15), brings up NAP `<BT_BRIDGE_CIDR>`, and
  reattaches an orphan udev-renamed `<BT_DONGLE_IFACE>` to `br-bt`; allow bridge traffic,
  e.g. `ufw allow in on br-bt`. `--dial-minutes 0` = keep dialing.
- Windows: pair the PC in Settings → Bluetooth. **Do not rely on the Windows-side
  "Connect using → Access point" shell verb** (`Windows.BthpanConnect` invoke returns
  `hr=0x80070057`, child `verb=[]`); the scheduled task `GarnetBtPanAutoConnect` is
  obsolete. PC-initiated BNEP is the working path. Install OpenSSH Server ARM64, then run
  `tools/win/ssh_setup.ps1` (key-only auth, `-PubKeyFile` = your PC's SSH public key).
- PC: `ssh garnet` (device currently at `<WIN_BT_IP>`). PowerShell is the remote shell
  — quote tokens like `'{current}'` for `bcdedit`.

Other scripts in `tools/win/`: `garnet_collect.ps1` (read-only diagnostics, see
`tools/win/README_collect.md`), `gpio_check.ps1`, `cpu_topology.ps1`,
`cpu_freq_bench.ps1`, `ram_fill.ps1`.

---

## 6. Debugging and crashdump capture

Full procedure: `docs/informes/INFORME_RECOLECCION_LOGS.md`. Summary:

1. Capture only to answer a specific question.
2. Record date/time, VID:PID (`05c6:900e`), USB serial, `qdl` path + hash, exact command,
   target dir.
3. Verify `sha256sum sources/qdl/build/qdl` = `e0474abc…`; `git status --short` in
   `sources/qdl` shows the expected uncommitted reset-removal patch in `src/sahara.c`.
4. Confirm crashdump mode (`lsusb -d 05c6:900e`), `fastboot devices`/`adb devices` empty,
   no other capture tool running, ~8.1 GB free.
5. `umask 077; cd dumps; mkdir -m 700 ramdump_<tag>_<hash8>_<ts>; cd ramdump_<tag>_<hash8>_<ts>`
6. Filtered capture (default, ~6 GB less traffic; keep `filter.txt` beside the dump):

```sh
../../sources/qdl/build/qdl ramdump -o . \
  'DDRCS0_0*,load.cmm,RST_STAT*,PMIC_PON*,PMON_HIS*,DBG_EN*,FSM_*,DDR_DATA*,sbl_pmic_dump*,SMEMINFO*,OCIMEM*,CODERAM*,DATARAM*,MSGRAM*' \
  > capture.log 2>&1
```

7. Validate:
   `python3 ../../.opencode/skills/garnet-dump-extract/scripts/dump_scan.py validate --dir . --hash --out 20`
   — every announced region dumped or `skipped per filter`, no `.partial`, device still
   `05c6:900e` with the same serial (no reset sent). `RST_STAT=0x03` = watchdog bite,
   `0x42` = forced dump.
8. Analyze before any new build. Bound every scan (`--start/--end/--out`).

Readers: `tools/read_c1_ring.py`, `read_blocklog.py`, `read_protolog.py`,
`read_text_ring.py`. Instrumentation note: a hot sensor needs `dc civac` in the writer or
the dump reads stale data; trampoline order is `ldr x16,[pc,#8]; br x16; literal64`.

---

## 7. Live sources

- `docs/STATUS.md` — current state, next step.
- `the per-boot image history` — per-boot log, G1–G34b index at top, G35–G46 entries in body.
- `the minimal recipe history` — minimal recipe detail.
- `docs/informes/INFORME_HANDOFF_ID24.md` §§1–34 (archived, see `docs/archive/INDEX.md`) — Goal chronology, §34 = GOAL.
- `docs/informes/INFORME_RECOLECCION_LOGS.md` — capture procedure.
- `docs/informes/NOUFS_WRITE_RISK.md` — why NOUFS is kept.
- `drivers/minipep/INSTALL.md`, `drivers/ft3683touch/INSTALL.md` — driver install + diagnostics.
- `AGENTS.md` — operating rules.

