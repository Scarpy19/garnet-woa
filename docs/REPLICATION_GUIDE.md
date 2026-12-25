# Technical reference — Windows 11 ARM64 on `garnet` from USB

**[Installation steps](INSTALL.md)** · [Driver kit](DRIVER_KIT.md) · [Current status](STATUS.md)

Goal reached 2026-11-26: Windows 11 23H2 ARM64 (22631.2715) desktop on a Xiaomi Redmi Note 13 Pro 5G (`garnet`, SM7435-AB), booted from an external USB drive via a Mu-Silicium v4.1 image loaded in RAM with `fastboot boot`. Phase 2 = peripherals + publication. Current state/next step: `docs/STATUS.md`; per-boot log is maintainer-only/private. Evidence tags: PROVEN (isolated), BUNDLED (with other changes), CARRIED (never isolated). 25H2 Pro on a USB SSD is the main version since 2026-12-22, with every project driver working ([first boot](#first-boot-of-the-ssd), [driver evidence](DRIVER_KIT.md#verification-status)).

## 0. Prerequisites and safety

| Item | Used |
|---|---|
| Phone | `garnet`, SM7435-AB, unlocked bootloader, `fastboot` |
| USB drive | SanDisk 3.2Gen1 Ultra Flair `0781:5591`, ~57.3 GiB |
| Dock | powered hub + PD; phone USB-C is USB 2.0 only (no DP Alt Mode/USB3); no VBUS from phone on non-ADSP images (G59+ADSP can use an unpowered hub) |
| Peripherals | USB mouse + on-screen keyboard for OOBE |
| PC | Linux with `fastboot`/`adb`, git, LLVM/clang 21, `aarch64-linux-gnu-objdump`, `llvm-objcopy`, Python; separate Windows PC only for the optional Rufus route |

Read the mandatory [safety rules](../AGENTS.md#safety) before proceeding; see also the [UFS risk analysis](informes/NOUFS_WRITE_RISK.md).

## 1. Build

Public setup and build: [UEFI instructions](../uefi/README.md). In the maintainer build tree, `Silicium-ACPI/Platforms/Xiaomi/garnet/` is untracked in its submodule, so a submodule checkout does not restore it. Do not pass `-c` or `-u` to the upstream build script. Recipe evidence: the private per-boot image history.

## 2. Images and boot

Current images, hashes and roles: [status](STATUS.md). Public image: `Mu-garnet.img`.

[Boot procedure](INSTALL.md#3-start-windows). Original 23H2 sequence: fastboot → UEFI DEBUG lines → Windows logo/spinner → "Getting ready" (several automatic restarts) → OOBE (mouse + on-screen keyboard) → desktop, 8 cores, 8 GB RAM (2 GB "hardware reserved").

For every compiled image report the SHA-256, the exact `fastboot boot` line and the DEBUG lines to transcribe (prefix, expected value, meaning) before any photo.

Unpowered hub (G59/ADSP only): boot G59 with the PC cable, swap to the unpowered hub at the boot menu, wait ~10 s → USB Storage; never unplug the hub while Windows runs (change PD chargers with Windows off; unplug can BSOD 0x7B).

## Windows USB

### Image source

- **Recommended: 25H2 Pro**, [image and hash](#windows-11-25h2-installer-usb).
- Earlier line: Windows 11 23H2 ARM64, build 22631.2715, CLIENT ESD, English (UK, `en-gb`), Professional edition installed. ESD SHA-1 `ba1791a1d488b2b53e8d8c7737399f6b1f82da86` (verify before converting).
- Source: official Microsoft ESD listed at [WoR Project ESD Image Downloader](https://worproject.com/esd). Converted to ISO with [abbodi1406's ESD>ISO converter](https://github.com/abbodi1406/BatUtil/tree/master/esd-decrypter-wimlib): place the ESD beside `decrypt.cmd` and run it.
- We do not host or redistribute Windows ISO/ESD files; Microsoft licensing applies.
- 24H2 was briefly tried but not fully tested. 23H2 was selected on community recommendation. **UNKNOWN:** whether 24H2 works; version and KEP evidence: [`WIN_VERSIONS.md`](informes/WIN_VERSIONS.md).

### Rufus

Rufus ran on a separate Windows PC. Settings used:

| Setting | Value |
|---|---|
| Rufus | 4.16 |
| Boot selection / image option | Windows To Go |
| Partition scheme / target filesystem | GPT / NTFS |
| USB | 64 GB SanDisk, USB ID `0781:5591` |
| Windows User Experience | Prevent Windows To Go from accessing internal disks; remove online Microsoft account requirement; create a local account; disable data collection; set regional options same as this PC |

BCD read back on the running Windows USB (2026-12-10): `{current}` winload.efi, `locale en-GB`, `testsigning Yes`, `recoveryenabled No`, `nx OptIn`, `bootmenupolicy Standard`, `isolatedcontext Yes`; `{bootmgr}` default `{current}`, `timeout 30`. Only `testsigning` was set by hand (section 4); the rest are Rufus/Windows defaults.

[First boot and restart procedure](INSTALL.md#3-start-windows).

After first desktop, optional settings used on 23H2: `tools/win/garnet_settings_20261128.md` (`AutoReboot=0`, `chkntfs /x C:`, hibernate off, WU pinned to 23H2, driver search off; rollback `tools/win/revert_garnet_settings.ps1`).

### Windows 11 25H2 installer USB

- Source: `26200.6584.250915-1905.25h2_ge_release_svc_refresh_CLIENT_CONSUMER_A64FRE_en-gb.iso`, 7,306,639,360 bytes, SHA-256 `f00ca08fd3b58024817b1ca2a91b8f299ce4f8be9b80bbf79de32c91e217d2bb`. Link source: [massgrave.dev Windows ARM links](https://massgrave.dev/windows_arm_links), which links to Microsoft. Hash matches a third-party listing; Microsoft has not confirmed it. Editions: Home, Home Single Language, Pro. `boot.wim` reports 26100.6584; `install.wim` reports 26200.6584.
- Make the USB from Linux with `tools/pc/make_win_installer_usb.sh [--sha256 HASH] ISO /dev/disk/by-id/usb-...`; without arguments it lists USB disks. **This erases the selected disk.**
- Layout, GPT, both partitions Microsoft basic data: 2 GiB FAT32 `WINBOOT` = all ISO files outside `sources/`, plus only `boot.wim` from `sources/`; NTFS `WINFILES` in the remaining space = all ISO files, `install.wim` included. ISO files are not modified; no SAN policy added. Used on a SanDisk 3.2Gen1 stick (~57.3 GiB).
- Why two partitions: the phone boots the FAT32 one; `install.wim` is 6,405,099,325 bytes, over FAT32's 4 GiB file limit.
- **Keep the rest of `sources/` out of `WINBOOT`.** Tried with everything except `install.*` there: Setup opened on “Install driver to show hardware” (OBSERVED, user, G107). INFERRED cause: `setupcore.dll` takes as media the drive holding the same `Sources\SetupHost.exe` it runs, here `C:` (`WINBOOT`), which had no `install.wim`; Setup log not read. No driver was missing.
- The stick that booted was made by hand with this layout; the script reproduces it. **OBSERVED (2026-12-22, loop disk, real ISO):** the script completes, reads both partitions back against the ISO and stops with an error on a corrupted copy. No script-made stick has been written or booted yet.
- **OBSERVED (user, G107 `cdaece77c10529562420a0c1c786fe3bb2ed011cc8594df76ce520d3c77319dd`, 2026-12-22):** with this layout Setup boots to the language screen. In the previous boot (first layout) the Shift+F10 console worked and `diskpart` listed only the stick's two volumes and an empty removable drive, no internal storage. Nothing installed.
- **Limits of this installer on garnet (user report, G107, 2026-12-22):** (1) Setup cannot install: it stops at the Windows 11 TPM and Secure Boot requirement, which this firmware does not meet. The check can be skipped (OBSERVED, user), but the way to do it changes between builds: look up the one for the version you downloaded. (2) Setup also refuses the USB SSD as target because it detects it as a USB disk, so **this installer cannot install Windows on garnet**; it is only useful as a WinPE console. (3) The phone's internal storage (UFS) is not detected for now, so only USB disks can be targets; G107 declares no UFS controller in its DSDT. Keep it that way: [UFS risk analysis](informes/NOUFS_WRITE_RISK.md).
- Not chosen: installing with Setup — refuses USB targets (above). Chosen instead: [write Windows to the SSD from Linux](#windows-on-a-usb-ssd-from-linux).
- Not chosen: raw write with `dd`/Etcher — not tried. Editing `boot.wim` — user wants unmodified ISO files.

### Windows on a USB SSD from Linux

[Linux commands and disk selection](INSTALL.md#2-write-windows-to-the-ssd). `tools/pc/make_wintogo_ssd.sh` applies Windows To Go style to a USB disk. Input: the ISO above or an ARM64 `.wim`/`.esd`. Defaults: `Windows 11 Pro`, `en-gb`. **`ERASE` destroys the selected disk.**

| Step | What it does |
|---|---|
| Partitions | GPT: ESP FAT32 300 MiB, MSR 16 MiB, NTFS for the rest |
| Windows | `wimlib-imagex apply` onto the unmounted NTFS partition (keeps ACLs and links) |
| Boot files | [BCD-SYS](https://github.com/jpz4085/BCD-SYS) 2.4 (`bcdboot` equivalent, pinned by SHA-256) copies them and makes the BCD |
| BCD values | `testsigning` on (project drivers), recovery off, hypervisor off ([why](informes/WIN_VERSIONS.md)) |
| Windows settings | `PortableOperatingSystem=1`; `SanPolicy=4` (meant to keep internal disks offline; effect on garnet UNKNOWN, no UFS is visible so far); no automatic BitLocker encryption; VBS off; local account at first start: `BypassNRO=1` (continue without network) and `HideOnlineAccountScreens` in `Windows/Panther/unattend.xml` (no Microsoft sign-in page) |

If you do it by hand:

- Always give BCD-SYS `-s <mounted ESP>`. Without it, it adds a boot entry to the firmware of the PC you run it on.
- BCD-SYS names the fallback loader `BOOTX64.efi`; copy `bootmgfw.efi` to `EFI/BOOT/bootaa64.efi` yourself. It does not turn `testsigning` on.
- Its AppImage bundles its own tools: `attr`, `fatattr`, `pev` and `libhivex-bin` are not needed.

**OBSERVED (2026-12-22, 25H2 Pro `26200.6584`):** the complete script ended with `OK` on the USB SSD (Kingston NV3 500 GB in a JMicron `152d:0581` enclosure) in under 2 minutes. Read back read-only afterwards: BCD device GUIDs equal to the GPT ones, `bootaa64.efi`, kernel and loader hashes as in the ISO, settings present. PC boot entries unchanged (checked in an earlier disk-image test). It boots on garnet through OOBE to the desktop, local account created ([first boot](#first-boot-of-the-ssd); OBSERVED, user). With no network connected, "I don't have internet" was offered and used (the `BypassNRO` route, INFERRED). **UNKNOWN:** first start with network (`HideOnlineAccountScreens`). Method suggested by a contributor.

- Not chosen: hand-made BCD — BCD-SYS already does it.
- Not chosen: shawcx/wintogo, langstsr-web/wintogo-creator, fstanis win2usb.sh — not tried; ARM64 support unverified or missing.
- Not chosen: Rufus or `bcdboot` for the SSD — need a Windows PC.

### First boot of the SSD

**OBSERVED (user, G107, 2026-12-22, 25H2 Pro `26200.6584`):** SSD plugged straight into the phone (USB-C to USB-C, no hub) at boot: detected by UEFI, "Getting ready" passed in 8-9 min, OOBE reached in 20-25 min, one automatic restart; OOBE done with keyboard and mouse on the powered hub, no network, "I don't have internet", local account created, desktop reached; no errors reported. Desktop checks, before any project driver: Disk Management shows only the SSD (no UFS), 8 processors, test mode on. Devices without a driver (Code 28): `QCOM06E1`, `QCOM0A0C`, `GRNT0001`, `QCOM0A2D`, `QCOM0A88`; the three `ACPI0011` button devices wait for another device (Code 51). **UNKNOWN:** the other BCD values.

The SSD can boot without a hub, but OOBE needs a keyboard or mouse, so the hub is needed by then. Swap only while Windows is off.

[First boot](INSTALL.md#3-start-windows) · [Read-only desktop checks](INSTALL.md#4-check-the-desktop) · [Optional settings](INSTALL.md#5-optional-windows-settings) · [Recovery](INSTALL.md#how-to-go-back). Project drivers and SSH over Wi-Fi work on 25H2; SSH over Bluetooth was validated only on 23H2.

### Windows settings

[Launcher steps](INSTALL.md#5-optional-windows-settings) · [Rollback](INSTALL.md#how-to-go-back). `GARNET.cmd` starts `first_run.ps1` elevated. `garnet_settings.ps1` targets Windows Update, driver downloads, Store and Edge updates, SysMain, hibernation and USB selective suspend. Optional `-Defender` leaves Windows without antivirus and requires disabling Tamper Protection manually. The launcher prompts for this only if requested. Automatic security updates are disabled even without `-Defender`.

Logs on the data stick: `results\before.txt`, `apply.txt`, `after.txt`, `problem_devices.csv` (devices without a working driver). First-run backup: `C:\garnet\settings_backup.xml`.

**OBSERVED (2026-12-22, 25H2 Pro `26200.6584`, G107, no network):** apply ended without errors and, after a restart, every row matched `Wanted`, Defender included. This run used the maintainer's earlier launcher with the same settings; the public `first_run.ps1` itself has only run against a simulated Windows. Once online, the pause values were found cleared; after reapplying them they stayed, but Windows reported pause status 2. `NoAutoUpdate` held and no update was installed. **UNKNOWN:** the cause, and `-Rollback` on a real Windows. The Windows clock read 2024-04-01 in that boot.

## 4. Test-signed driver install

Installation: [INSTALL.md, section 6](INSTALL.md#6-install-the-drivers).
Package generation and signing reference: [DRIVER_KIT.md](DRIVER_KIT.md).
After staging a driver by hand always run `Write-VolumeCache C`: a BSOD can lose unflushed USB writes.
Subsystem-specific hazards and design: [miniPEP](../drivers/minipep/INSTALL.md) ·
[touch](../drivers/ft3683touch/INSTALL.md).

## 5. Peripherals

Device IDs and dependencies by subsystem.

- **GPIO/SPMI/PMIC/PMIC GPIO/GPI:** ACPI `GIO0`/`QCOM0A0C`, `QCOM0C0B`, `QCOM0A2B`, `PM01`/`QCOM0A2D`, `QGP1`/`QCOM0A88` → Windows `qcgpio7280`, `qcspmi8380`, `qcpmic7280`, `qcpmicgpio7280`, `qcgpi7280`. Working.
- **SPI (touch bus):** `SP12`/`QCOM0C0E` → `qcspi8380`, needs `SpiSerialBus` V1 and `drivers/minipep` (KMDF PEP plugin `PEP0`/`GRNT0001`, BSRC QI, 19.2 MHz). Install: `drivers/minipep/INSTALL.md`.
- **Touch (FT3683G):** `TCH0`/`FTTS3683` (SpiSerialBus V1) + `drivers/ft3683touch` 1.0.16.2. Install/live swap: `drivers/ft3683touch/INSTALL.md`. Do not install over a running device; swap from a SYSTEM task.
- **Buttons/Vol+:** power/vol− via `PM01` PON pins. Vol+ (PM6450 GPIO1, pin `0xC1`) needs the patched `qcpmic7280`: `drivers/qcpmic-patch/README.md`.
- **Battery (ADSP path):** UEFI ADSP PIL (`FULL_ADSP` from `modem_a`) + IPCC/GLINK/PMIC GLINK. Firmware: `docs/informes/ADSP_LOAD_PLAN.md`; Windows chain/registry/rollback: `docs/informes/WIN_BATTERY.md`; patched qcipcc `drivers/qcipcc-patch/README.md`; PMIC `drivers/qcpmic-patch/README.md`. GLINK is the kit's `qcglink7280` package, installed by `tools/win/install-drivers.ps1` ([driver kit](DRIVER_KIT.md)). Do not enable qcsubsys/qcpil (restarts the UEFI-loaded ADSP; qcpil package deleted 2026-12-08).
- **BT:** package `drivers/qcbt7180_garnet/README.md`; hardware `docs/informes/BT_HW_FACTS.md`.
- **Wi-Fi:** use an image built from [`uefi/`](../uefi/README.md) (WPSS/SMMU/DSDT recipe), qcGLINK SMP2P configuration, qcsubsys .4408, PDSR and `GarnetAmssStats` as specified in `docs/informes/WIFI_WCN399X_PLAN.md`. Build and install `qcwlan7180` and `amssstats` with the [driver kit](DRIVER_KIT.md). Package includes the garnet `bdwlan.bin`; G79 ETL confirms DriverStore read, no separate BDF copy. Set `GARNET_WLAN_MAC` privately before building; the kit installer writes it where the driver reads it, effective next boot (`docs/informes/MAC_AUTOSOURCE.md`). Do not reuse another device's address.

## 6. PC ↔ Windows link

PC: `sudo python3 -I tools/pc/bt_nap.py --dial <GARNET_BT_MAC> --dial-minutes 0` (dials the phone PANU, NAP `<BT_BRIDGE_CIDR>` on `br-bt`, `--dial-minutes 0` = keep dialing; allow bridge traffic, e.g. `ufw allow in on br-bt`). Windows: pair the PC in Settings → Bluetooth; do not rely on "Connect using → Access point" (returns `hr=0x80070057`). Install OpenSSH Server ARM64, run `tools/win/ssh_setup.ps1` (key-only auth, `-PanSubnet` = Bluetooth network in CIDR notation, `-PubKeyFile` = your PC's SSH public key), then `ssh garnet` (`<WIN_BT_IP>`). The script permits SSH only from the Bluetooth subnet. Once Wi-Fi works and its subnet is allowed by the firewall, add a second `~/.ssh/config` host `garnet-wifi` (`<WIN_WIFI_IP>`, same user and key); scripts use either alias. Remote shell is PowerShell (quote `'{current}'`). ESP32 fallback: `ssh garnet-esp`, `docs/informes/ESP32C3_SSH_TUNNEL.md`.

## 7. Crashdump capture

Capture only to answer a specific question; follow the [capture procedure](informes/INFORME_RECOLECCION_LOGS.md).

## 8. Known issues

- `_LPI` (CPU C3 idle) withdrawn: watchdog after ~10–24 min idle (G13/G14).
- About 1 GB of RAM stays hidden from Windows (6953 MB visible since G107): regions and what can be returned in `docs/informes/HW_TUNING.md`.
- BT 3.2 Mbaud blocked (51.2 MHz clock absent); Wi-Fi works (MAC source confirmed 2026-12-09) (`docs/informes/WIFI_WCN399X_PLAN.md`); GPU works only with our own driver, not released yet; without it the desktop is not accelerated (`docs/informes/GPU.md`); audio parked.
- Phone USB-C is USB 2.0 only; non-ADSP images get no VBUS from the phone.
- Live touch driver replacement can crash the stack (0xCA / DRIVER_POWER_STATE_FAILURE): `drivers/ft3683touch/INSTALL.md`.
- Windows RTC lags real time: test certs need an old `NotBefore`.
- Optional performance tweaks (not required by garnet): pausing Windows Update by policy, partly disabling Defender (signature updates INFERRED to cause UI lag, sshd stalls and slow shutdowns) and disabling SysMain improved responsiveness on 23H2.

## 9. Sources

`docs/STATUS.md` · `the per-boot image history` · `the minimal recipe history` · `docs/INDEX.md` · `AGENTS.md`.
